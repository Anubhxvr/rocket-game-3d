class_name CraftFleet
extends RefCounted
## Round 24 runtime craft fleet. Owns the v4 records, rails rules, switch
## reasons, debris rules, autosave triggers and the active craft/target.
## Docking and fuel transfer are intentionally not built here; Round 25 time
## skip delegates to TimeSkip and keeps its last summary/log on this fleet.

signal changed

const StoreScript = preload("res://scripts/craft_store.gd")
const PartScript = preload("res://scripts/craft_parts.gd")
const RailsScript = preload("res://scripts/craft_rails.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const TimeSkipScript = preload("res://scripts/time_skip.gd")
const DockingScript = preload("res://scripts/docking.gd")

const AUTOSAVE_REAL_S := 30.0
const REST_SPEED_MPS := 0.1
const REST_TIME_S := 1.0

var data: Dictionary = {}
var last_save_reason: String = ""
var last_save_path: String = ""
var save_events: Array = []
var pending_auto_land_id: String = ""
var last_skip: Dictionary = {}
var skip_log: Array = []
var last_dock: Dictionary = {}
var last_undock: Dictionary = {}
var docking_log: Array = []
var last_transfer: Dictionary = {}
var transfer_log: Array = []
var _last_tick_ms: int = 0
var _autosave_accum_s: float = 0.0
var _rest_accum_s: float = 0.0
var loaded_paused: bool = false
var loaded_warp: float = 1.0
var loaded_throttle: float = 0.0


func _init(load_existing: bool = true) -> void:
	_last_tick_ms = Time.get_ticks_msec()
	if load_existing:
		load_data()


func load_data() -> bool:
	var loaded: Dictionary = StoreScript.load_manual_or_latest()
	if loaded.is_empty():
		data = StoreScript.default_data()
		return false
	data = StoreScript.sanitize_data(loaded)
	return true


func default_new() -> void:
	data = StoreScript.default_data()


func craft_list() -> Array:
	return (data.get("craft", []) as Array) if data.get("craft", []) is Array else []


func count() -> int:
	return craft_list().size()


func active_id() -> String:
	return str(data.get("active", ""))


func target() -> Dictionary:
	return (data.get("target", {}) as Dictionary).duplicate(true) if data.get("target", {}) is Dictionary else StoreScript.default_target()


func get_craft(craft_id: String) -> Dictionary:
	for c in craft_list():
		if str((c as Dictionary).get("id", "")) == craft_id:
			return (c as Dictionary)
	return {}


func active_craft() -> Dictionary:
	return get_craft(active_id())


func fleet_full_reason() -> String:
	if count() >= StoreScript.MAX_CRAFT:
		return "Fleet full (8/8). Clean debris to launch."
	return ""


func can_launch_new() -> bool:
	return fleet_full_reason() == ""


func _emit() -> void:
	changed.emit()


func mark_changed() -> void:
	_emit()


func save_manual(reason: String = "manual") -> bool:
	var ok := StoreScript.save_data(data, "manual")
	if ok:
		last_save_reason = reason
		last_save_path = StoreScript.MANUAL_PATH
		save_events.append({"reason": reason, "slot": "manual", "ut": float(Time.get_unix_time_from_system())})
		_emit()
	return ok


func autosave(reason: String) -> String:
	var path := StoreScript.autosave(data, reason)
	if path != "":
		last_save_reason = reason
		last_save_path = path
		save_events.append({"reason": reason, "slot": path.get_file(), "ut": float(Time.get_unix_time_from_system())})
		_emit()
	return path


func tick(delta: float = 0.0) -> void:
	# Autosave every 30 s of real time, independent of game time scale.
	var now := Time.get_ticks_msec()
	if _last_tick_ms <= 0:
		_last_tick_ms = now
	var elapsed: float = delta if delta > 0.0 else float(now - _last_tick_ms) / 1000.0
	_autosave_accum_s += elapsed
	_last_tick_ms = now
	if _autosave_accum_s >= AUTOSAVE_REAL_S:
		_autosave_accum_s = 0.0
		if not craft_list().is_empty():
			autosave("timer_30s")
	if delta > 0.0:
		_rest_accum_s += delta


func begin_loaded(context: Dictionary = {}) -> Dictionary:
	# A loaded v4 session starts paused at 1x with throttle 0.
	loaded_paused = true
	loaded_warp = 1.0
	loaded_throttle = 0.0
	if context.has("throttle"):
		context["throttle"] = 0.0
	var out := {"paused": true, "warp": 1.0, "throttle": 0.0, "active": active_id(), "target": target()}
	if context is Dictionary and not context.is_empty():
		context["throttle"] = 0.0
	return out


func craft_display_name(craft_id: String) -> String:
	var c := get_craft(craft_id)
	return str(c.get("name", craft_id))


func fuel_percent(craft: Dictionary) -> float:
	var cur := 0.0
	var mx := 0.0
	var parts = craft.get("parts", [])
	if parts is Array:
		for p in (parts as Array):
			var fuel = (p as Dictionary).get("fuel", [])
			if fuel is Array:
				for item in (fuel as Array):
					if item is Array and (item as Array).size() >= 2:
						cur += float((item as Array)[0])
						mx += float((item as Array)[1])
	if mx <= 0.0:
		return 0.0
	return clampf(100.0 * cur / mx, 0.0, 100.0)


func status_text(craft: Dictionary) -> String:
	var mode := str(craft.get("mode", "pad"))
	if mode == "orbit":
		if bool(craft.get("docked", false)):
			return "DOCKED"
		return "ORBIT" if RailsScript.safe_orbit(craft) else "SUBORBIT"
	if mode == "landed":
		return "LANDED"
	if mode == "destroyed":
		return "DESTROYED"
	return "PAD"


func is_debris(craft: Dictionary) -> bool:
	return PartScript.is_debris_craft(craft)


func debris_list() -> Array:
	var out: Array = []
	for c in craft_list():
		if is_debris(c):
			out.append(c)
	return out


func debris_count() -> int:
	return debris_list().size()


func debris_confirm_text() -> String:
	var n := debris_count()
	return "Remove %d debris? Craft with a command part or docking port stay." % n


func create_craft_name(design) -> String:
	var n := "Ship"
	if design is Dictionary:
		n = str((design as Dictionary).get("design_name", "Ship"))
	elif design != null and design.has_method("to_dict"):
		n = str((design.to_dict() as Dictionary).get("design_name", "Ship"))
	elif design != null and "design_name" in design:
		n = str(design.design_name)
	if n.strip_edges() == "":
		n = "Ship"
	return "%s %d" % [n, count() + 1]


func make_craft_record(id: String, name: String, design, body: String, mode: String = "pad") -> Dictionary:
	var built := PartScript.parts_from_design(design)
	var body_id := body if body != "" else "earth"
	var landed := {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0 if mode == "landed" else 0.0}
	var craft := {
		"id": id,
		"name": name,
		"kind": "ship",
		"body": body_id,
		"mode": mode,
		"epoch": 0.0,
		"orbit": RailsScript.default_orbit(),
		"landed": landed,
		"sections": built.get("sections", []),
		"parts": built.get("parts", []),
		"docked": false,
	}
	craft["kind"] = "debris" if PartScript.is_debris_craft(craft) else "ship"
	var dmeta := _design_meta(design)
	if not dmeta.is_empty():
		craft["design"] = dmeta
	return craft


func _design_meta(design) -> Dictionary:
	if design == null:
		return {}
	var d: Dictionary = {}
	if design is Dictionary:
		d = design
	elif design.has_method("to_dict"):
		d = design.to_dict()
	if d.is_empty():
		return {}
	var out := {}
	for key in ["design_name", "booster_engine_id", "booster_tank_id", "ship_engine_id", "ship_tank_id", "nose_id", "fins_id", "livery_id", "booster_finish", "ship_finish"]:
		if d.has(key):
			out[key] = str(d.get(key, "")).left(64)
	return out


func record_launch(design, mission: Dictionary, state: Dictionary = {}, planet_id: String = "") -> String:
	# Direct programmatic starts never block when full; the player-facing menu
	# launch gate blocks. If full here, keep flying without adding a record.
	var active := active_craft()
	if not active.is_empty() and str(active.get("mode", "")) == "pad":
		# Reuse the pad record for a fresh launch/restart of the same mission.
		active["body"] = planet_id if planet_id != "" else str(mission.get("planet_id", active.get("body", "earth")))
		var built := PartScript.parts_from_design(design)
		active["sections"] = built.get("sections", [])
		active["parts"] = built.get("parts", [])
		var dmeta := _design_meta(design)
		if not dmeta.is_empty():
			active["design"] = dmeta
		active["name"] = create_craft_name(design) if str(active.get("name", "")) == "" else str(active.get("name", ""))
		active["kind"] = "debris" if PartScript.is_debris_craft(active) else "ship"
		_emit()
		autosave("launch")
		return str(active.get("id", ""))
	if count() >= StoreScript.MAX_CRAFT:
		return ""
	var id := StoreScript.new_id(data)
	var craft := make_craft_record(id, create_craft_name(design), design, str(mission.get("planet_id", planet_id)), "pad")
	craft["epoch"] = float(mission.get("mission_time", 0.0))
	if not state.is_empty():
		var mu: float = RailsScript.body_mu(str(craft.get("body", "earth")))
		var built_orbit: Dictionary = RailsScript.elements_from_state(state, mu)
		if bool(built_orbit.get("valid", false)):
			craft["mode"] = "orbit"
			craft["orbit"] = built_orbit.get("orbit", RailsScript.default_orbit())
	var added := StoreScript.add_craft(data, craft)
	if added != "" and active_id() == "":
		data["active"] = added
	autosave("launch")
	return added


func split_for_separation(booster_state: Dictionary = {}, ship_state: Dictionary = {}, ship_design = null) -> Dictionary:
	# The existing active record becomes the ship. Add a separate booster/debris
	# record when fleet space remains. Returns the auto-land offer when the
	# booster has a landing system and controller.
	var active := active_craft()
	if active.is_empty():
		var id0 := StoreScript.new_id(data)
		active = make_craft_record(id0, "Ship", ship_design, "earth", "orbit")
		StoreScript.add_craft(data, active)
	else:
		active["mode"] = "orbit"
	active["body"] = str(active.get("body", "earth"))
	var mu: float = RailsScript.body_mu(str(active.get("body", "earth")))
	if not ship_state.is_empty():
		var so: Dictionary = RailsScript.elements_from_state(ship_state, mu)
		if bool(so.get("valid", false)):
			active["orbit"] = so.get("orbit", active.get("orbit", RailsScript.default_orbit()))
	data["active"] = str(active.get("id", ""))
	var offer := {"offer": false, "booster_id": "", "text": ""}
	if count() < StoreScript.MAX_CRAFT:
		var bid := StoreScript.new_id(data)
		var booster := active.duplicate(true)
		booster["id"] = bid
		booster["name"] = "Booster " + bid
		# Remove the ship command part and keep the booster section parts.
		var bparts: Array = []
		for p in (booster.get("parts", []) as Array):
			if int((p as Dictionary).get("section", 0)) == 0:
				bparts.append((p as Dictionary).duplicate(true))
		booster["sections"] = [{"name": "Booster", "fuel_owner": true}]
		booster["parts"] = bparts
		if not booster_state.is_empty():
			var bo: Dictionary = RailsScript.elements_from_state(booster_state, mu)
			if bool(bo.get("valid", false)):
				booster["orbit"] = bo.get("orbit", booster.get("orbit", RailsScript.default_orbit()))
		booster["kind"] = "debris"
		booster["docked"] = false
		# Adopt the shared booster orbit as a separate orbital record.
		booster["epoch"] = float(active.get("epoch", 0.0))
		# Round 43: the active record is the ship alone, not the full stack.
		var sparts: Array = []
		for p in (active.get("parts", []) as Array):
			if int((p as Dictionary).get("section", 0)) == 1:
				var sp: Dictionary = (p as Dictionary).duplicate(true)
				sp["section"] = 0
				sparts.append(sp)
		if not sparts.is_empty():
			active["sections"] = [{"name": "Ship", "fuel_owner": true}]
			active["parts"] = sparts
			active["kind"] = "debris" if PartScript.is_debris_craft(active) else "ship"
		active["docked"] = false
		var added := StoreScript.add_craft(data, booster)
		booster["kind"] = "debris" if PartScript.is_debris_craft(booster) else "ship"
		if added != "" and PartScript.craft_has_landing_system(booster) and PartScript.craft_has_controller(booster):
			pending_auto_land_id = added
			offer = {"offer": true, "booster_id": added, "text": "Land booster automatically"}
	autosave("separation")
	return offer


func accept_auto_land(booster_id: String = "") -> bool:
	var id := booster_id if booster_id != "" else pending_auto_land_id
	var c := get_craft(id)
	if c.is_empty():
		return false
	c["mode"] = "landed"
	c["landed"] = {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0}
	for p in (c.get("parts", []) as Array):
		(p as Dictionary)["heat"] = 0.0
	c["kind"] = "debris" if PartScript.is_debris_craft(c) else "ship"
	if pending_auto_land_id == id:
		pending_auto_land_id = ""
	autosave("auto_land")
	_emit()
	return true


func auto_land_offer() -> Dictionary:
	if pending_auto_land_id == "" or get_craft(pending_auto_land_id).is_empty():
		return {}
	return {"id": pending_auto_land_id, "text": "Land booster automatically", "name": craft_display_name(pending_auto_land_id)}


func can_fly(craft_id: String, ctx: Dictionary = {}) -> bool:
	return fly_block_reason(craft_id, ctx) == ""


## Round 40: Fly is allowed at the pad and on a clean coast (no atmosphere,
## burn, docking or contact). Any other live flight is refused with the reason.
func fly_block_reason(craft_id: String, ctx: Dictionary = {}) -> String:
	var target := get_craft(craft_id)
	if target.is_empty():
		return "Can't switch: craft not found."
	if craft_id == active_id():
		return "Already flying this craft."
	var throttle := float(ctx.get("throttle", 0.0))
	if throttle > 0.0001 or bool(ctx.get("engines_on", false)):
		return "Can't switch: engines are on."
	if bool(ctx.get("in_atmosphere", false)):
		return "Can't switch: craft is in atmosphere."
	if bool(ctx.get("docking_transition", false)) or bool(ctx.get("docking", false)):
		return "Can't switch: docking in progress."
	if bool(ctx.get("contact_transition", false)):
		return "Can't switch: contact in progress."
	var active := active_craft()
	var active_mode := str(active.get("mode", "pad")) if not active.is_empty() else "pad"
	# A live ascent/entry body is not on rails. A pad that has not lifted off
	# has dynamic_flight=false, so the pad stays allowed.
	if bool(ctx.get("dynamic_flight", false)):
		return "Can't switch: craft is flying, not on rails."
	if not active.is_empty():
		var speed := float(ctx.get("speed", 0.0))
		if active_mode == "landed":
			if speed >= REST_SPEED_MPS or bool(ctx.get("ground_moving", false)):
				return "Can't switch: craft is moving."
			var rest_s := float(ctx.get("rest_time_s", 1.0))
			if rest_s < REST_TIME_S:
				return "Can't switch: craft is not at rest yet."
		elif active_mode == "orbit":
			if not RailsScript.safe_orbit(active) and not bool(ctx.get("safe_orbit", false)):
				return "Can't switch: orbit is not stable."
		elif active_mode != "pad":
			return "Can't switch: craft is not at the pad or on rails."
	var target_mode := str(target.get("mode", "pad"))
	if target_mode == "pad":
		return ""
	if target_mode == "orbit" or target_mode == "landed":
		if not RailsScript.on_rails(target, ctx):
			return "Can't switch: target craft is not on rails."
		return ""
	if target_mode == "destroyed":
		return "Can't switch: craft is destroyed."
	return "Can't switch: target craft is not at the pad or on rails."


func switch_to(craft_id: String, ctx: Dictionary = {}) -> bool:
	var reason := fly_block_reason(craft_id, ctx)
	if reason != "":
		return false
	# Docked assemblies stay one craft; switching away from an assembly is fine
	# only after undock, so the active id is the assembly record.
	if str(get_craft(craft_id).get("docked", false)) and bool(ctx.get("docking_transition", false)):
		return false
	data["active"] = craft_id
	var tgt := target()
	if str(tgt.get("id", "")) == craft_id:
		data["target"] = StoreScript.default_target()
	autosave("switch")
	_emit()
	return true


func select_target(craft_id: String) -> bool:
	if get_craft(craft_id).is_empty():
		return false
	if craft_id == active_id():
		data["target"] = StoreScript.default_target()
	else:
		data["target"] = {"kind": "craft", "id": craft_id}
	autosave("target")
	_emit()
	return true


func rename_craft(craft_id: String, new_name: String) -> bool:
	var c := get_craft(craft_id)
	var clean := new_name.strip_edges()
	if c.is_empty() or clean == "":
		return false
	c["name"] = clean.left(32)
	autosave("rename")
	_emit()
	return true


func delete_craft(craft_id: String) -> bool:
	if get_craft(craft_id).is_empty():
		return false
	# A player cannot delete the active craft; switch first.
	if craft_id == active_id() and count() > 1:
		return false
	var ok := StoreScript.delete_craft(data, craft_id)
	if ok:
		if pending_auto_land_id == craft_id:
			pending_auto_land_id = ""
		autosave("delete")
		_emit()
	return ok


func clean_debris() -> int:
	var ids: Array = []
	for c in debris_list():
		ids.append(str((c as Dictionary).get("id", "")))
	var removed := 0
	for id in ids:
		if id == active_id() and count() > 1:
			continue
		if StoreScript.delete_craft(data, str(id)):
			removed += 1
	if removed > 0:
		autosave("delete")
		_emit()
	return removed


func set_last_skip(plan: Dictionary) -> void:
	last_skip = plan.duplicate(true)


## Plan a Round 25 time skip without changing any record.
func plan_time_skip(request: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	return TimeSkipScript.plan(self, request, ctx)


## Plan and, when allowed, jump every craft record analytically to the stop
## time, log routine SOI crossings, autosave and return the plan/result.
func run_time_skip(request: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var planned: Dictionary = TimeSkipScript.plan(self, request, ctx)
	if not bool(planned.get("ok", false)):
		return planned
	return TimeSkipScript.apply(self, planned)


## Round 26 docking wrappers. Planning never changes records.
func plan_docking(request: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	return DockingScript.plan(self, request, ctx)


## Round 27 fuel transfer confirm. Only called at the end of the 2 s pump.
func commit_transfer(planned: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var FuelScript = load("res://scripts/fuel_transfer.gd")
	var out: Dictionary = FuelScript.apply(self, planned, ctx)
	if bool(out.get("ok", false)):
		last_transfer = out.duplicate(true)
	return out


func dock_to_target(planned: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	var req_active := str(planned.get("active_id", active_id()))
	var req_target := str(planned.get("target_id", target().get("id", "")))
	var out: Dictionary = DockingScript.dock(self, req_active, req_target, planned, ctx)
	if bool(out.get("ok", false)):
		last_dock = out.duplicate(true)
	return out


func undock_assembly(assembly_id: String = "", separation_mps: float = DockingScript.SEPARATION_MPS, ctx: Dictionary = {}) -> Dictionary:
	var out: Dictionary = DockingScript.undock(self, assembly_id, separation_mps, ctx)
	if bool(out.get("ok", false)):
		last_undock = out.duplicate(true)
	return out


func on_rails(craft_id: String, ctx: Dictionary = {}) -> bool:
	var c := get_craft(craft_id)
	if c.is_empty():
		return false
	return RailsScript.on_rails(c, ctx)


func switch_context(throttle: float, in_atmosphere: bool, safe_orbit: bool, speed: float = 0.0, docking: bool = false, contact_transition: bool = false, rest_time_s: float = 1.0, landed: bool = false) -> Dictionary:
	return {
		"throttle": throttle, "in_atmosphere": in_atmosphere, "safe_orbit": safe_orbit,
		"speed": speed, "docking_transition": docking, "contact_transition": contact_transition,
		"rest_time_s": rest_time_s, "landed": landed,
	}


func update_saved_position(craft_id: String, epoch_s: float, orbit: Dictionary) -> void:
	var c := get_craft(craft_id)
	if c.is_empty():
		return
	c["epoch"] = epoch_s
	c["orbit"] = orbit
	_emit()


func migrate_from_v3_if_needed() -> bool:
	if not craft_list().is_empty():
		return false
	if FileAccess.file_exists(StoreScript.MANUAL_PATH):
		return false
	var save = load("res://scripts/save_store.gd")
	if save == null:
		return false
	var slot: Dictionary = save.get_flight_slot()
	if slot.is_empty():
		return false
	var migrated: Dictionary = StoreScript.migrate_from_save_store()
	if migrated.get("craft", []) is Array and (migrated.get("craft", []) as Array).is_empty():
		return false
	data = StoreScript.sanitize_data(migrated)
	return true
