extends SceneTree
## Round 27 checks: docked fuel transfer sheet (Fill/Half/Custom, capacity and
## overfill, matching resource, state refusals, 2 s pump confirm/cancel,
## ownership + save v4 round trip, preview numbers) and the planet target card
## (game planet data/mu numbers, window wait and phase lead, Hohmann times,
## leave/arrive speeds, need/have/short with 20% reserve, non-round message,
## Show Path data and Skip to Window through the Time Skip engine).

const Store = preload("res://scripts/craft_store.gd")
const Fleet = preload("res://scripts/craft_fleet.gd")
const Rails = preload("res://scripts/craft_rails.gd")
const OrbitMath = preload("res://scripts/orbit_math.gd")
const Docking = preload("res://scripts/docking.gd")
const Fuel = preload("res://scripts/fuel_transfer.gd")
const TransferPlan = preload("res://scripts/transfer_plan.gd")
const TimeSkip = preload("res://scripts/time_skip.gd")
const PlanetCatalog = preload("res://scripts/planet_catalog.gd")
const MapScript = preload("res://scripts/orbit_map.gd")

class FakeHud extends Control:
	var advanced: bool = false
	func is_advanced() -> bool:
		return advanced

class FakeGM extends RefCounted:
	var fleet = null
	var ctx: Dictionary = {"throttle": 0.0, "engines_on": false, "rcs": false, "autopilot_burn": false}
	var dv_available: float = 8000.0
	var skip_calls: int = 0
	func get_craft_fleet():
		return fleet
	func _fleet_context() -> Dictionary:
		return ctx
	func time_skip_context() -> Dictionary:
		var c: Dictionary = ctx.duplicate(true)
		if not c.has("throttle"):
			c["throttle"] = 0.0
		if fleet != null:
			c["ut"] = float(fleet.data.get("ut", 0.0))
		return c
	func docking_context() -> Dictionary:
		var c: Dictionary = time_skip_context()
		c["dv_available_mps"] = dv_available
		return c
	func run_time_skip(req: Dictionary) -> Dictionary:
		skip_calls += 1
		return fleet.run_time_skip(req, time_skip_context())

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R27_CHECK: " + msg)
	return ok

func near(a: float, b: float, tol: float = 1e-6) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))

func _part(type_name: String, variant: String = "pod") -> Dictionary:
	return {"type": type_name, "variant": variant, "section": 0, "parent": -1, "pos": [0, 0, 0], "rot": [0, 0, 0, 1], "palette": [], "fuel": [], "heat": 0.0}

func _tank(resource: String, cur: float, mx: float) -> Dictionary:
	var p := _part("ship_tank", "standard_300")
	p["resource"] = resource
	p["fuel"] = [[cur, mx, resource]]
	return p

func _parts_for(resource: String, cur: float, mx: float) -> Array:
	return [_part("command", "command_pod"), _part("docking_port", "open_port"), _tank(resource, cur, mx)]

func _circ_orbit(radius: float, phase: float = 0.0, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var v: float = sqrt(mu / radius)
	var st: Dictionary = OrbitMath.make_state(radius * cos(phase), radius * sin(phase), 0.0, -v * sin(phase), v * cos(phase), 0.0)
	return Rails.elements_from_state(st, mu).orbit

func _ellipse_orbit(a: float, e: float, nu: float = 0.0, body: String = "earth") -> Dictionary:
	var mu: float = Rails.body_mu(body)
	var el := {"a": a, "e": e, "i": 0.0, "raan": 0.0, "argp": 0.0, "nu": nu}
	var st: Dictionary = OrbitMath.state_from_elements(el, mu)
	return Rails.elements_from_state(st, mu).orbit

func _add_craft(f, id: String, name: String, parts: Array, mode: String = "orbit", body: String = "earth", orbit: Dictionary = {}) -> String:
	var raw := {
		"id": id, "name": name, "kind": "ship", "body": body, "mode": mode, "epoch": 0.0,
		"orbit": orbit, "landed": {"lat": 0.0, "lon": 0.0, "alt": 0.0, "facing": 0.0, "sit": 1.0 if mode == "landed" else 0.0},
		"sections": [{"name": name, "fuel_owner": true}], "parts": parts, "docked": false,
	}
	return Store.add_craft(f.data, raw)

func _docked_fixture(res_a: String = "propellant", res_b: String = "propellant", a_cur: float = 420.0, a_max: float = 1240.0, b_cur: float = 1200.0, b_max: float = 2000.0, docked: bool = true) -> Fleet:
	var f = Fleet.new(false)
	f.data = Store.default_data()
	_add_craft(f, "c_0001", "Aether 1", _parts_for(res_a, a_cur, a_max), "orbit", "earth", _circ_orbit(7000000.0))
	_add_craft(f, "c_0002", "Tanker", _parts_for(res_b, b_cur, b_max), "orbit", "earth", _circ_orbit(7000000.0))
	f.data["active"] = "c_0001"
	if docked:
		var d: Dictionary = Docking.dock(f, "c_0001", "c_0002", {}, {"ut": 0.0})
		check(bool(d.get("ok", false)), "fixture dock must succeed: " + str(d.get("reason", "")))
	return f

func _single_craft_fleet(orbit: Dictionary, fuel_cur: float = 900.0, fuel_max: float = 1000.0) -> Fleet:
	var f = Fleet.new(false)
	f.data = Store.default_data()
	_add_craft(f, "c_0001", "Pathfinder", _parts_for("propellant", fuel_cur, fuel_max), "orbit", "earth", orbit)
	f.data["active"] = "c_0001"
	f.data["ut"] = 0.0
	return f

func _tank_fuel(f, section: int) -> Array:
	var asm: Dictionary = f.active_craft()
	for raw in (asm.get("parts", []) as Array):
		var p: Dictionary = raw
		if int(p.get("section", 0)) == section and (p.get("fuel", []) as Array).size() > 0:
			return p.get("fuel", [])[0]
	return []

func _section_cur(f, section: int) -> float:
	var arr := _tank_fuel(f, section)
	return float(arr[0]) if arr.size() >= 1 else -1.0

func _section_snapshot(f) -> Array:
	var out: Array = []
	for si in 4:
		out.append(_section_cur(f, si))
	return out

func _control(controls: Array, id: String) -> Dictionary:
	for raw in controls:
		var c: Dictionary = raw
		if str(c.get("id", "")) == id:
			return c
	return {}

func _make_map(f, gm: FakeGM) -> Dictionary:
	var hud := FakeHud.new()
	var map = MapScript.new()
	root.add_child(map)
	root.add_child(hud)
	map.setup(gm, hud)
	map.set_craft_fleet(f)
	map.apply_layout(Vector2(844, 390))
	map.open_map()
	map._build_controls()
	return {"map": map, "hud": hud}

func _free_map(ctx: Dictionary) -> void:
	var map = ctx["map"]
	var hud = ctx["hud"]
	if map != null and is_instance_valid(map):
		map.queue_free()
	if hud != null and is_instance_valid(hud):
		hud.queue_free()

func _msg_has(res: Dictionary, needle: String, label: String) -> void:
	check(not bool(res.get("ok", true)), label + " must refuse")
	var r := str(res.get("reason", ""))
	check(r.contains(needle), label + " reason wrong: " + r)

# ---------------------------------------------------------------- fuel transfer

func _test_transfer_preview_amounts() -> void:
	var f := _docked_fixture()
	var asm: Dictionary = f.active_craft()
	check(bool(asm.get("docked", false)) and (asm.get("sections", []) as Array).size() == 2, "docked fixture must have 2 sections")
	var cards: Array = Fuel.sections_info(asm)
	check(cards.size() == 2 and str(cards[0].name) == "Aether 1" and str(cards[1].name) == "Tanker", "section card names wrong")
	check(near(float(cards[0].cur), 420.0) and near(float(cards[0].max), 1240.0), "Aether 1 card fuel wrong")
	check(near(float(cards[1].cur), 1200.0) and near(float(cards[1].max), 2000.0), "Tanker card fuel wrong")
	# Fill: 420 -> 1,240; Tanker 1,200 -> 380.
	var pf: Dictionary = Fuel.preview(asm, 0, "fill", 0.0, {})
	check(bool(pf.get("ok", false)), "Fill preview must be ok: " + str(pf.get("reason", "")))
	check(near(float(pf.amount), 820.0), "Fill amount must be 820 kg: " + str(pf.get("amount", 0.0)))
	check(str(pf.preview_text) == "Aether 1: 420 -> 1,240 kg; Tanker: 1,200 -> 380 kg", "Fill preview text wrong: " + str(pf.preview_text))
	# Half: half the free room (820 / 2 = 410).
	var ph: Dictionary = Fuel.preview(asm, 0, "half", 0.0, {})
	check(bool(ph.get("ok", false)) and near(float(ph.amount), 410.0), "Half amount must be 410 kg: " + str(ph.get("amount", 0.0)))
	check(str(ph.preview_text) == "Aether 1: 420 -> 830 kg; Tanker: 1,200 -> 790 kg", "Half preview text wrong: " + str(ph.preview_text))
	# Custom 500.
	var pc: Dictionary = Fuel.preview(asm, 0, "custom", 500.0, {})
	check(bool(pc.get("ok", false)) and near(float(pc.amount), 500.0), "Custom 500 must be ok")
	check(str(pc.preview_text) == "Aether 1: 420 -> 920 kg; Tanker: 1,200 -> 700 kg", "Custom preview text wrong: " + str(pc.preview_text))
	# Capacity limit: custom over free space refuses and never overfills.
	var po: Dictionary = Fuel.preview(asm, 0, "custom", 900.0, {})
	_msg_has(po, "would overfill", "custom over capacity")
	var pzero: Dictionary = Fuel.preview(asm, 0, "custom", 0.0, {})
	_msg_has(pzero, "above zero", "custom zero")
	# Receiver pick: Tanker can receive Aether's 420 kg.
	var pr: Dictionary = Fuel.preview(asm, 1, "fill", 0.0, {})
	check(bool(pr.get("ok", false)), "Tanker Fill must be ok: " + str(pr.get("reason", "")))
	check(near(float(pr.amount), 420.0), "Tanker Fill must move 420 kg")
	check(str(pr.preview_text) == "Aether 1: 420 -> 0 kg; Tanker: 1,200 -> 1,620 kg", "Tanker Fill preview wrong: " + str(pr.preview_text))
	# Fill refuses when the receiver is full.
	var f_full := _docked_fixture("propellant", "propellant", 1240.0, 1240.0, 1200.0, 2000.0)
	_msg_has(Fuel.preview(f_full.active_craft(), 0, "fill", 0.0, {}), "receiver tank is full", "fill full receiver")
	# Fill refuses when the donor is empty.
	var f_empty := _docked_fixture("propellant", "propellant", 420.0, 1240.0, 0.0, 2000.0)
	_msg_has(Fuel.preview(f_empty.active_craft(), 0, "fill", 0.0, {}), "donor tank is empty", "fill empty donor")
	# Donor supply limit with a large receiver.
	var f_big := _docked_fixture("propellant", "propellant", 420.0, 5000.0, 1200.0, 2000.0)
	_msg_has(Fuel.preview(f_big.active_craft(), 0, "custom", 1500.0, {}), "not enough fuel in the donor", "custom over donor supply")
	# Capacity clamp: custom exactly equal to free space is allowed.
	var p_exact: Dictionary = Fuel.preview(asm, 0, "custom", 820.0, {})
	check(bool(p_exact.get("ok", false)) and near(float(p_exact.amount), 820.0), "custom exactly to tank capacity must be allowed")

func _test_transfer_refusals_resources_ownership() -> void:
	# Matching resource only.
	var fm := _docked_fixture("lox", "methane")
	_msg_has(Fuel.preview(fm.active_craft(), 0, "fill", 0.0, {}), "no matching fuel type", "different resources")
	# Mixed sections: only the matching donor is used.
	var fmix := _docked_fixture("propellant", "propellant")
	var mix_parts: Array = fmix.active_craft().parts
	var extra: Dictionary = _tank("xenon", 500.0, 500.0).duplicate(true)
	extra["section"] = 1
	mix_parts.append(extra)
	var pmix: Dictionary = Fuel.preview(fmix.active_craft(), 0, "fill", 0.0, {})
	check(bool(pmix.get("ok", false)) and str(pmix.resource) == "propellant", "matching resource must be picked")
	check(near(float(pmix.amount), 820.0), "matching resource Fill must ignore xenon fuel")
	check(str(pmix.preview_text) == "Aether 1: 420 -> 1,240 kg; Tanker: 1,200 -> 380 kg", "matching resource preview wrong: " + str(pmix.preview_text))
	mix_parts.pop_back()
	# Wrong states: thrusting, undocking, skipping, pumping.
	var f := _docked_fixture()
	var asm: Dictionary = f.active_craft()
	_msg_has(Fuel.preview(asm, 0, "fill", 0.0, {"throttle": 0.4}), "while engines are on", "throttle on")
	_msg_has(Fuel.preview(asm, 0, "fill", 0.0, {"engines_on": true}), "while engines are on", "engines flag")
	_msg_has(Fuel.preview(asm, 0, "fill", 0.0, {"undocking": true}), "during undocking", "undocking")
	_msg_has(Fuel.preview(asm, 0, "fill", 0.0, {"skipping": true}), "during time skip", "skipping")
	_msg_has(Fuel.preview(asm, 0, "fill", 0.0, {"pumping": true}), "already running", "pumping")
	# Separate craft: an undocked craft is not an assembly.
	var fsep := _docked_fixture("propellant", "propellant", 420.0, 1240.0, 1200.0, 2000.0, false)
	_msg_has(Fuel.preview(fsep.active_craft(), 0, "fill", 0.0, {}), "no docked assembly", "separate craft preview")
	var pl: Dictionary = Fuel.preview(fsep.active_craft(), 0, "fill", 0.0, {})
	_msg_has(Fuel.apply(fsep, pl, {}), "no docked assembly", "separate craft apply")
	# Fuel ownership: a section without fuel rights cannot receive.
	var fown := _docked_fixture()
	fown.active_craft().sections[0]["fuel_owner"] = false
	_msg_has(Fuel.preview(fown.active_craft(), 0, "fill", 0.0, {}), "cannot take fuel", "no fuel rights receiver")
	fown.active_craft().sections[0]["fuel_owner"] = true
	# Ownership fields stay correct after a confirm; separate craft untouched.
	var f2 := _docked_fixture()
	_add_craft(f2, "c_0003", "Relay", _parts_for("propellant", 300.0, 500.0), "orbit", "earth", _circ_orbit(7000000.0))
	var before_sections: Array = (f2.active_craft().sections as Array).duplicate(true)
	var p2: Dictionary = Fuel.preview(f2.active_craft(), 0, "fill", 0.0, {})
	var res: Dictionary = f2.commit_transfer(p2, {})
	check(bool(res.get("ok", false)), "commit must succeed: " + str(res.get("reason", "")))
	var asm2: Dictionary = f2.active_craft()
	var after_sections: Array = asm2.sections
	check(after_sections.size() == 2, "sections must stay 2 after transfer")
	check(str(after_sections[0].name) == "Aether 1" and str(after_sections[1].name) == "Tanker", "section names must stay")
	check(bool(after_sections[0].fuel_owner) and bool(after_sections[1].fuel_owner), "fuel_owner must stay true")
	check(str(after_sections[0].source_id) == str(before_sections[0].source_id) and str(after_sections[1].source_id) == str(before_sections[1].source_id), "section source_id must stay")
	check(str(after_sections[1].source_id) == "c_0002", "Tanker source_id must stay c_0002")
	check(near(_section_cur(f2, 0), 1240.0) and near(_section_cur(f2, 1), 380.0), "fuel amounts after commit wrong")
	check(near(float((f2.get_craft("c_0003").parts[2].fuel[0] as Array)[0]), 300.0), "separate craft fuel must not change")
	check(not f2.save_events.is_empty() and str(f2.save_events[-1].reason) == "fuel_transfer", "confirm must autosave with fuel_transfer reason")
	check(f2.transfer_log.size() == 1 and near(float(f2.transfer_log[0].amount), 820.0), "transfer log entry wrong")
	# Save v4 JSON round trip keeps fuel and ownership fields.
	check(Store.VERSION == 4, "save version must stay 4")
	var parsed: Dictionary = Store._parse_text(JSON.stringify(f2.data))
	check(bool(parsed.get("ok", false)), "v4 round trip must parse: " + str(parsed.get("reason", "")))
	var rt: Dictionary = parsed.get("data", {})
	check(int(rt.get("version", 0)) == 4, "v4 round trip version wrong")
	var rts: Array = rt.get("craft", [])
	check(rts.size() == 2, "v4 round trip must keep 2 craft")
	var rt_asm: Dictionary = rts[0]
	var rt_secs: Array = rt_asm.get("sections", [])
	check(rt_secs.size() == 2 and str(rt_secs[0].name) == "Aether 1" and str(rt_secs[1].name) == "Tanker", "v4 round trip section names wrong")
	check(bool(rt_secs[0].fuel_owner) and bool(rt_secs[1].fuel_owner), "v4 round trip fuel_owner wrong")
	check(str(rt_secs[1].source_id) == "c_0002", "v4 round trip source_id wrong")
	var san: Dictionary = Store.sanitize_data(rt)
	var san_asm: Dictionary = san.craft[0]
	var fu0 := 0.0
	var fu1 := 0.0
	for raw in (san_asm.parts as Array):
		var p: Dictionary = raw
		if (p.get("fuel", []) as Array).size() > 0:
			if int(p.section) == 0:
				fu0 = float((p.fuel[0] as Array)[0])
			elif int(p.section) == 1:
				fu1 = float((p.fuel[0] as Array)[0])
	check(near(fu0, 1240.0) and near(fu1, 380.0), "v4 round trip fuel wrong: %.1f / %.1f" % [fu0, fu1])
	# Stale plan refuses cleanly after assembly changes (undock).
	var und: Dictionary = f2.undock_assembly(f2.active_id(), 0.5, {"ut": 0.0})
	check(bool(und.get("ok", false)), "undock fixture must succeed")
	var stale: Dictionary = f2.commit_transfer(p2, {})
	_msg_has(stale, "docked assembly", "stale plan after undock")

func _test_transfer_ui() -> void:
	var f := _docked_fixture()
	var gm := FakeGM.new()
	gm.fleet = f
	var ctx: Dictionary = _make_map(f, gm)
	var map = ctx["map"]
	var hud = ctx["hud"]
	# Docked card entry is [Fuel]; tapping it opens the sheet.
	var dc: Array = map.docking_controls_for_test()
	var fuel_btn := _control(dc, "dock_fuel_entry")
	check(not fuel_btn.is_empty() and str(fuel_btn.get("label", "")) == "Fuel", "docked card entry label must be Fuel")
	map._activate("dock_fuel_entry")
	check(map.transfer_sheet_open(), "Fuel entry must open the transfer sheet")
	check(map.transfer_header_texts_for_test() == ["Docked - Fuel Transfer", "Who should receive fuel?"], "sheet title/question wrong")
	# Layout: 3 sizes, 44 px, inside sheet, no overlap, one amber action.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		map.apply_layout(sz)
		map._build_controls()
		var sr: Rect2 = map.transfer_sheet_rect_for_test()
		check(sr.position.x >= 0.0 and sr.position.y >= 0.0 and sr.end.x <= sz.x and sr.end.y <= sz.y, "transfer sheet outside %s: %s" % [str(sz), str(sr)])
		var tc: Array = map.transfer_controls_for_test()
		var amber := 0
		for need in ["transfer_section_0", "transfer_section_1", "transfer_mode_fill", "transfer_mode_half", "transfer_mode_custom", "transfer_later", "transfer_go"]:
			var cc := _control(tc, need)
			var cr: Rect2 = cc.get("rect", Rect2())
			check(not cc.is_empty() and cr.size.x >= 44.0 and cr.size.y >= 44.0, "transfer control %s missing or under 44 px at %s" % [need, str(sz)])
			check(cr.position.x >= sr.position.x and cr.position.y >= sr.position.y and cr.end.x <= sr.end.x and cr.end.y <= sr.end.y, "transfer control %s outside sheet at %s" % [need, str(sz)])
		for raw in tc:
			if bool((raw as Dictionary).get("amber", false)):
				amber += 1
		check(amber == 1, "transfer sheet must show exactly one amber action at %s, got %d" % [str(sz), amber])
		for i in tc.size():
			for j in range(i + 1, tc.size()):
				if ((tc[i] as Dictionary).rect as Rect2).intersects((tc[j] as Dictionary).rect as Rect2):
					check(false, "transfer controls overlap at %s: %s / %s" % [str(sz), str(tc[i].get("id", "")), str(tc[j].get("id", ""))])
	map.apply_layout(Vector2(844, 390))
	map._build_controls()
	# Simple preview numbers, switch modes.
	var pv: Dictionary = map.transfer_plan_for_test()
	check(bool(pv.get("ok", false)) and near(float(pv.amount), 820.0), "default sheet preview must be Fill 820 kg")
	map._activate("transfer_mode_half")
	pv = map.transfer_plan_for_test()
	check(bool(pv.get("ok", false)) and near(float(pv.amount), 410.0), "Half mode preview must be 410 kg: " + str(pv.get("reason", "")))
	map._activate("transfer_mode_custom")
	var edit: LineEdit = map.transfer_custom_edit_for_test()
	check(edit != null and edit.visible, "Custom mode must show the amount field")
	check(edit != null and edit.size.x >= 44.0 and edit.size.y >= 44.0, "Custom amount field must be at least 44 px")
	# Simple vs Advanced: Advanced adds exact detail (kg / tank counts), Simple stays default.
	var active_simple: bool = bool(map._transfer_plan.get("ok", false))
	hud.advanced = true
	map._build_controls()
	check(active_simple, "Simple preview must be available by default")
	hud.advanced = false
	# Custom overfill refusal via sheet.
	map.transfer_set_custom_for_test(1000.0)
	pv = map.transfer_plan_for_test()
	check(not bool(pv.get("ok", true)) and str(pv.get("reason", "")).contains("would overfill"), "custom 1000 must refuse overfill: " + str(pv.get("reason", "")))
	map._activate("transfer_go")
	check(not bool(map.transfer_state_for_test().pumping), "overfill refusal must not start the pump")
	check(map.transfer_feedback_text().contains("overfill"), "overfill feedback wrong: " + map.transfer_feedback_text())
	check(near(_section_cur(f, 0), 420.0) and near(_section_cur(f, 1), 1200.0), "refused transfer must not change fuel")
	# Custom valid amount preview.
	map.transfer_set_custom_for_test(500.0)
	pv = map.transfer_plan_for_test()
	check(bool(pv.get("ok", false)) and near(float(pv.amount), 500.0), "custom 500 must preview")
	# Receiver pick: card button picks section 1.
	map._activate("transfer_mode_fill")
	map._activate("transfer_section_1")
	pv = map.transfer_plan_for_test()
	check(int(map.transfer_state_for_test().receiver) == 1 and bool(pv.get("ok", false)) and near(float(pv.amount), 420.0), "receiver pick must recompute preview")
	map._activate("transfer_section_0")
	pv = map.transfer_plan_for_test()
	check(int(map.transfer_state_for_test().receiver) == 0 and near(float(pv.amount), 820.0), "receiver pick back to Aether 1 wrong")
	# Start pump, cancel with Later before 2 s: no fuel moved, no autosave.
	var saves_before: int = f.save_events.size()
	map._activate("transfer_go")
	check(bool(map.transfer_state_for_test().pumping), "Transfer must start the pump")
	check(map.fuel_transfer_active(), "active pump must report fuel transfer active")
	# Time Skip refuses while the pump is active.
	var ts_ref: Dictionary = TimeSkip.plan(f, {"target": "custom", "ut": 0.0, "days": 1.0}, {"fuel_transfer": map.fuel_transfer_active()})
	check(not bool(ts_ref.get("ok", true)) and str(ts_ref.get("reason", "")) == "Can't skip during fuel transfer.", "time skip must refuse during fuel transfer")
	map.transfer_tick_for_test(1.0)
	check(near(_section_cur(f, 0), 420.0) and near(_section_cur(f, 1), 1200.0), "fuel must not move during the pump")
	check(f.save_events.size() == saves_before, "no autosave during the pump")
	map._activate("transfer_later")
	check(not map.transfer_sheet_open(), "Later must close the sheet")
	check(not map.fuel_transfer_active(), "closed sheet must not report transfer active")
	map.transfer_tick_for_test(2.0)
	check(near(_section_cur(f, 0), 420.0) and near(_section_cur(f, 1), 1200.0), "cancel before 2 s must not move fuel")
	check(f.save_events.size() == saves_before, "cancel must not autosave")
	# Leaving the map during the pump also cancels.
	map._activate("dock_fuel_entry")
	map._activate("transfer_go")
	map.transfer_tick_for_test(1.0)
	map.close_map()
	map.transfer_tick_for_test(2.0)
	check(near(_section_cur(f, 0), 420.0) and near(_section_cur(f, 1), 1200.0), "leaving the map during pump must not move fuel")
	check(f.save_events.size() == saves_before, "leaving the map must not autosave fuel transfer")
	map.open_map()
	# Confirm: commit only at the end of the 2 s pump, autosave on confirm.
	map._activate("dock_fuel_entry")
	check(map.transfer_sheet_open(), "sheet must reopen from [Fuel]")
	map._activate("transfer_go")
	map.transfer_tick_for_test(1.9)
	check(near(_section_cur(f, 0), 420.0) and near(_section_cur(f, 1), 1200.0), "fuel must not move at 1.9 s")
	check(f.save_events.size() == saves_before, "no autosave at 1.9 s")
	map.transfer_tick_for_test(0.1)
	check(near(_section_cur(f, 0), 1240.0) and near(_section_cur(f, 1), 380.0), "confirm must commit at 2.0 s: %.1f / %.1f" % [_section_cur(f, 0), _section_cur(f, 1)])
	check(not map.transfer_sheet_open() and not bool(map.transfer_state_for_test().pumping), "sheet must close after confirm")
	check(f.save_events.size() == saves_before + 1 and str(f.save_events[-1].reason) == "fuel_transfer", "confirm must autosave once with fuel_transfer reason")
	check(map.docking_feedback_text().contains("Fuel moved"), "docked card feedback after confirm wrong: " + map.docking_feedback_text())
	# Reopen and close with Later; no fuel moves.
	map._activate("dock_fuel_entry")
	check(map.transfer_sheet_open(), "sheet must reopen from [Fuel] after confirm")
	map._activate("transfer_later")
	check(not map.transfer_sheet_open(), "Later must close the reopened sheet")
	check(near(_section_cur(f, 0), 1240.0) and near(_section_cur(f, 1), 380.0), "Later must not change fuel")
	_free_map(ctx)

# ---------------------------------------------------------------- planet card

func _formula_numbers(ut: float) -> Dictionary:
	var spec: Dictionary = TimeSkip.default_window_spec("mars")
	var r1 := float(spec.r1)
	var r2 := float(spec.r2)
	var mu_sun := float(spec.mu_sun)
	var t_earth := float(spec.period1_s)
	var t_target := float(spec.period2_s)
	var a_t: float = 0.5 * (r1 + r2)
	var t_h: float = PI * sqrt(a_t * a_t * a_t / mu_sun)
	var lead_deg: float = rad_to_deg(PI - (TAU / t_target) * t_h)
	var syn: float = TAU / absf(TAU / t_earth - TAU / t_target)
	var mu_p: float = PlanetCatalog.get_mu("earth")
	var mu_t: float = PlanetCatalog.get_mu("mars")
	var rp: float = float(PlanetCatalog.get_planet("earth").radius_m) + 200000.0
	var rc: float = float(PlanetCatalog.get_planet("mars").radius_m) + 200000.0
	var v_peri: float = sqrt(mu_sun * (2.0 / r1 - 1.0 / a_t))
	var v_earth: float = sqrt(mu_sun / r1)
	var v_inf_l: float = absf(v_peri - v_earth)
	var dv_l: float = sqrt(v_inf_l * v_inf_l + 2.0 * mu_p / rp) - sqrt(mu_p / rp)
	var v_apo: float = sqrt(mu_sun * (2.0 / r2 - 1.0 / a_t))
	var v_t: float = sqrt(mu_sun / r2)
	var v_inf_a: float = absf(v_t - v_apo)
	var dv_a: float = sqrt(v_inf_a * v_inf_a + 2.0 * mu_t / rc) - sqrt(mu_t / rc)
	return {
		"spec": spec, "r1": r1, "r2": r2, "mu_sun": mu_sun, "mu_p": mu_p, "mu_t": mu_t,
		"a_t": a_t, "t_h": t_h, "lead_deg": lead_deg, "syn": syn,
		"dv_l": dv_l, "dv_a": dv_a, "need": dv_l + dv_a,
		"wait": TimeSkip.window_time(spec, ut) - ut, "window_ut": TimeSkip.window_time(spec, ut),
	}

func _test_planet_card_numbers() -> void:
	var rp: float = float(PlanetCatalog.get_planet("earth").radius_m) + 200000.0
	var f := _single_craft_fleet(_circ_orbit(rp))
	var gm := FakeGM.new()
	gm.fleet = f
	gm.dv_available = 8000.0
	var ctx: Dictionary = _make_map(f, gm)
	var map = ctx["map"]
	var hud = ctx["hud"]
	# Toggle the system view and tap Mars on the map.
	map._activate("system_toggle")
	check(map.system_view_for_test(), "System toggle must show the planet view")
	var marker: Dictionary = map.planet_marker_for_test("mars")
	check(not marker.is_empty(), "Mars marker missing in system view")
	var tr: Rect2 = marker.get("tap_rect", Rect2())
	check(tr.size.x >= 44.0 and tr.size.y >= 44.0, "planet marker tap target must be >= 44 px")
	map._tap_plot(marker.get("pos", Vector2.ZERO) as Vector2)
	var card: Dictionary = map.planet_card_for_test()
	check(bool(card.get("ok", false)), "tapping Mars must open its card: " + str(card.get("reason", "")))
	check(str(card.get("body_id", "")) == "mars" and str(card.get("target_name", "")) == "Mars", "planet card target wrong")
	var exp: Dictionary = _formula_numbers(0.0)
	check(near(float(card.a_t), float(exp.a_t)), "a_t must use game window data")
	check(near(float(card.t_h), float(exp.t_h)), "Hohmann time must use mu_sun")
	check(near(float(card.synodic_s), float(exp.syn)), "synodic period wrong")
	check(near(float(card.phase_lead_deg), float(exp.lead_deg), 1e-4), "Mars phase lead wrong: %.4f vs %.4f" % [float(card.phase_lead_deg), float(exp.lead_deg)])
	check(near(float(card.wait_s), float(exp.wait), 1e-5), "next window wait wrong: %.1f vs %.1f" % [float(card.wait_s), float(exp.wait)])
	check(near(float(card.window_ut), float(exp.window_ut), 1e-5), "window time wrong")
	check(TimeSkip.window_error_deg(exp.spec, float(card.window_ut)) <= 0.5 + 1e-9, "window time must put phase within 0.5 deg")
	check(near(float(card.dv_leave), float(exp.dv_l)), "leave speed wrong: %.2f vs %.2f" % [float(card.dv_leave), float(exp.dv_l)])
	check(near(float(card.dv_arrive), float(exp.dv_a)), "arrive speed wrong: %.2f vs %.2f" % [float(card.dv_arrive), float(exp.dv_a)])
	check(near(float(card.mu_earth), float(exp.mu_p)) and near(float(card.mu_target), float(exp.mu_t)), "mu values must come from game planet data")
	check(near(float(card.need), float(exp.need)), "need dv wrong")
	# Have = active craft remaining speed change with 20% reserve kept; agrees with docking context source.
	var dc: Dictionary = gm.docking_context()
	check(near(float(dc.dv_available_mps), 8000.0), "docking context dv source wrong")
	check(near(float(card.have), 8000.0 * 0.8), "have must keep 20%% reserve: %.1f" % float(card.have))
	check(is_equal_approx(Docking.RESERVE_FRAC, 0.2), "docking reserve must stay 20%")
	var ro: Dictionary = Docking.make_readouts({"dv_available": float(dc.dv_available_mps), "wait_s": 1.0, "trip_s": 1.0, "total_dv": float(card.need)})
	check(str(ro.get("dv_left_text", "")) == "Your change left 8000 m/s (reserve 20%)", "docking card reserve readout changed")
	check(bool(card.can_reach), "8000 available (6400 usable) should reach Mars in game numbers: need %.0f" % float(card.need))
	check(str(card.fuel_text) == "Need %s m/s, you have %s" % [TransferPlan.fmt_int(float(card.need)), TransferPlan.fmt_int(8000.0 * 0.8)], "fuel check text wrong: " + str(card.fuel_text))
	# Wording from the research.
	var when_s: String = "When: Next window in %s; Mars leads by %d deg" % [TimeSkip.human_time(float(exp.wait)), int(round(float(exp.lead_deg)))]
	check(str(card.when_text) == when_s, "when text wrong: " + str(card.when_text))
	check(str(card.leave_text).begins_with("Leave orbit: Burn ") and str(card.leave_text).ends_with(" m/s from 200 km"), "leave text wrong: " + str(card.leave_text))
	check(str(card.arrive_text).begins_with("Arrive: ") and str(card.arrive_text).ends_with(" m/s into 200 km orbit"), "arrive text wrong: " + str(card.arrive_text))
	check(str(card.trip_text) == "Trip %s" % TimeSkip.human_time(float(exp.t_h)), "trip text wrong: " + str(card.trip_text))
	check(str(card.estimate_label) == "Estimate: circular, coplanar transfer.", "estimate label wrong")
	check(str(card.orbit_message) == "" and bool(card.round_ok), "round 200 km orbit must not show the round-orbit message")
	# Short case: 5000 available -> 4000 usable.
	gm.dv_available = 5000.0
	map.open_planet_card("mars")
	card = map.planet_card_for_test()
	check(not bool(card.can_reach), "5000 available must be short for Mars")
	var short_exp: float = float(exp.need) - 5000.0 * 0.8
	check(near(float(card.short_by), short_exp), "short_by wrong: %.2f vs %.2f" % [float(card.short_by), short_exp])
	check(str(card.fuel_text) == "Short by %s m/s" % TransferPlan.fmt_int(short_exp), "short text wrong: " + str(card.fuel_text))
	# Controls and layout: [Show Path] [Skip to Window] [Clear], >= 44 px, one amber, 3 sizes.
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		map.apply_layout(sz)
		map._build_controls()
		var cr: Rect2 = map.planet_card_rect_for_test()
		check(cr.position.x >= 0.0 and cr.position.y >= 0.0 and cr.end.x <= sz.x and cr.end.y <= sz.y, "planet card outside %s: %s" % [str(sz), str(cr)])
		var pc: Array = map.planet_card_controls_for_test()
		var amber := 0
		for need in ["planet_show_path", "planet_skip_window", "planet_clear"]:
			var cc := _control(pc, need)
			var rr: Rect2 = cc.get("rect", Rect2())
			check(not cc.is_empty() and rr.size.x >= 44.0 and rr.size.y >= 44.0, "planet control %s missing or under 44 px at %s" % [need, str(sz)])
			check(rr.position.x >= cr.position.x and rr.position.y >= cr.position.y and rr.end.x <= cr.end.x and rr.end.y <= cr.end.y, "planet control %s outside card at %s" % [need, str(sz)])
		for raw in pc:
			if bool((raw as Dictionary).get("amber", false)):
				amber += 1
		check(amber == 1, "planet card must show exactly one amber action at %s, got %d" % [str(sz), amber])
		for i in pc.size():
			for j in range(i + 1, pc.size()):
				if ((pc[i] as Dictionary).rect as Rect2).intersects((pc[j] as Dictionary).rect as Rect2):
					check(false, "planet controls overlap at %s" % str(sz))
	map.apply_layout(Vector2(844, 390))
	map._build_controls()
	# Layout and text-fit check for the card at 844x390 (controls inside card, card inside plot).
	var pr: Rect2 = map.map_rect()
	var card_r: Rect2 = map.planet_card_rect_for_test()
	check(pr.encloses(card_r), "phone planet card must stay inside the plot: %s in %s" % [str(card_r), str(pr)])
	_free_map(ctx)

func _test_planet_nonround_show_path_clear() -> void:
	var rp: float = float(PlanetCatalog.get_planet("earth").radius_m) + 200000.0
	# Eccentric orbit e > 0.05.
	var f := _single_craft_fleet(_ellipse_orbit(rp, 0.08))
	var gm := FakeGM.new()
	gm.fleet = f
	gm.dv_available = 5000.0
	var ctx: Dictionary = _make_map(f, gm)
	var map = ctx["map"]
	map.open_planet_card("mars")
	var card: Dictionary = map.planet_card_for_test()
	check(bool(card.get("ok", false)) and not bool(card.round_ok), "eccentric orbit must fail the round check")
	check(str(card.orbit_message) == "Make your orbit round first.", "eccentric orbit message wrong: " + str(card.orbit_message))
	check((card.texts as Array).has("Make your orbit round first."), "card texts must include the round-orbit message")
	# Dips into the atmosphere (300 km? use 30 km altitude, below 50 km top).
	map.set_session(null)
	var f_low := _single_craft_fleet(_circ_orbit(float(PlanetCatalog.get_planet("earth").radius_m) + 30000.0))
	gm.fleet = f_low
	map.set_craft_fleet(f_low)
	map.open_map()
	map.open_planet_card("mars")
	card = map.planet_card_for_test()
	check(bool(card.dips_atmosphere) and str(card.orbit_message) == "Make your orbit round first.", "low orbit must show round-orbit message: " + str(card.orbit_message))
	# Show Path works while short and while non-round.
	check(not bool(card.can_reach), "fixture should be short on fuel")
	map._activate("planet_show_path")
	var path: Dictionary = map.planet_show_path_data_for_test()
	check(map.system_view_for_test() and not path.is_empty(), "Show Path must draw in the system view")
	var pts: Array = path.get("points", [])
	check(pts.size() == 97, "Show Path must give 97 transfer points, got %d" % pts.size())
	var exp: Dictionary = _formula_numbers(0.0)
	var r1: float = float(exp.r1)
	var r2: float = float(exp.r2)
	var norm: float = float(path.get("normalized_by", r2))
	check(near(norm, r2), "path normalization must use target radius")
	var path_tol: float = r2 * 1e-5
	check(((pts[0] as Vector2) * norm).distance_to(Vector2(r1, 0.0)) < path_tol, "transfer path must start at r_orbit: " + str((pts[0] as Vector2) * norm))
	check(((pts[pts.size() - 1] as Vector2) * norm).distance_to(Vector2(-r2, 0.0)) < path_tol, "transfer path must end at target radius: " + str((pts[pts.size() - 1] as Vector2) * norm))
	var radii_ok := true
	for raw in pts:
		var rr: float = (raw as Vector2).length() * norm
		if rr < r1 - path_tol or rr > r2 + path_tol:
			radii_ok = false
	check(radii_ok, "transfer path radii must stay between r_orbit and r_target")
	var closest: Dictionary = path.get("closest", {})
	check(bool(closest.get("known", false)), "closest approach must be known")
	check(((closest.get("point", Vector2.ZERO) as Vector2) * norm).distance_to(Vector2(-r2, 0.0)) < path_tol, "closest approach point wrong: " + str((closest.get("point", Vector2.ZERO) as Vector2) * norm))
	var style: Dictionary = map.planet_path_style_for_test()
	check(bool(style.get("dashed", false)) and is_equal_approx(float(style.get("width", 0.0)), 2.5), "Show Path must be dotted 2.5 px")
	check((style.get("color", Color.BLACK) as Color).is_equal_approx(Color(0.427451, 0.890196, 0.603922, 1.0)), "Show Path must be green")
	check((style.get("closest_color", Color.BLACK) as Color).r > 0.8 and (style.get("closest_color", Color.BLACK) as Color).g < 0.5, "closest approach must be magenta")
	# Short Card still offers Skip to Window as an action (rules are tested next).
	check(not _control(map.planet_card_controls_for_test(), "planet_skip_window").is_empty(), "Short by must still show Skip to Window")
	# Clear removes path and card.
	map._activate("planet_clear")
	check(str(map.planet_card_body_for_test()) == "", "Clear must remove the planet card")
	check(map.planet_show_path_data_for_test().is_empty(), "Clear must remove the path data")
	check(not map.planet_path_visible_for_test(), "Clear must hide the path")
	_free_map(ctx)

func _test_planet_skip_window() -> void:
	var rp: float = float(PlanetCatalog.get_planet("earth").radius_m) + 200000.0
	var f := _single_craft_fleet(_circ_orbit(rp))
	var gm := FakeGM.new()
	gm.fleet = f
	gm.dv_available = 5000.0
	var ctx: Dictionary = _make_map(f, gm)
	var map = ctx["map"]
	map.open_planet_card("mars")
	var spec: Dictionary = TransferPlan.window_spec("mars")
	# Refusal: engines on.
	gm.ctx["throttle"] = 0.5
	map._activate("planet_skip_window")
	check(is_equal_approx(float(f.data.ut), 0.0), "engine-on refusal must not change fleet time")
	check(map.planet_feedback_text().contains("Can't skip while engines are on."), "engine-on refusal feedback wrong: " + map.planet_feedback_text())
	check(f.save_events.is_empty() or str(f.save_events[-1].reason) != "time_skip", "refusal must not log a time skip autosave")
	gm.ctx["throttle"] = 0.0
	# Refusal: fuel transfer active.
	gm.ctx["fuel_transfer"] = true
	map._activate("planet_skip_window")
	check(is_equal_approx(float(f.data.ut), 0.0), "fuel-transfer refusal must not change fleet time")
	check(map.planet_feedback_text() == "Can't skip during fuel transfer.", "fuel-transfer refusal feedback wrong: " + map.planet_feedback_text())
	gm.ctx["fuel_transfer"] = false
	# Refusal: docking active (another Round 25 rule).
	gm.ctx["docking"] = true
	map._activate("planet_skip_window")
	check(is_equal_approx(float(f.data.ut), 0.0), "docking refusal must not change fleet time")
	check(map.planet_feedback_text() == "Can't skip during docking.", "docking refusal feedback wrong: " + map.planet_feedback_text())
	gm.ctx["docking"] = false
	# Success through the Time Skip engine with the window target.
	var req: Dictionary = TransferPlan.window_request(0.0, "mars")
	check(str(req.get("target", "")) == TimeSkip.TARGET_WINDOW and str(req.get("body_id", "")) == "mars", "window request target wrong")
	var expected: Dictionary = TimeSkip.plan(f, req, gm.time_skip_context())
	check(bool(expected.get("ok", false)), "window skip must plan: " + str(expected.get("reason", "")))
	var saves_before: int = f.save_events.size()
	var calls_before: int = gm.skip_calls
	map._activate("planet_skip_window")
	check(gm.skip_calls == calls_before + 1, "Skip to Window must use the Time Skip engine once")
	check(is_equal_approx(float(f.data.ut), float(expected.stop_ut)), "skip end time wrong: %.1f vs %.1f" % [float(f.data.ut), float(expected.stop_ut)])
	check(TimeSkip.window_error_deg(spec, float(f.data.ut)) <= 0.5 + 1e-9, "skip must stop within 0.5 deg of the window: %.4f" % TimeSkip.window_error_deg(spec, float(f.data.ut)))
	check(f.save_events.size() == saves_before + 1 and str(f.save_events[-1].reason) == "time_skip", "window skip must autosave with time_skip reason")
	check(map.planet_feedback_text() == "Skipped to window", "window skip feedback wrong: " + map.planet_feedback_text())
	check(str(f.data.craft[0].mode) == "orbit", "window skip must leave the craft in orbit")
	_free_map(ctx)

func run() -> void:
	Store.delete_all()
	_test_transfer_preview_amounts()
	_test_transfer_refusals_resources_ownership()
	_test_transfer_ui()
	_test_planet_card_numbers()
	_test_planet_nonround_show_path_clear()
	_test_planet_skip_window()
	Store.delete_all()
	print("ROUND27_TRANSFER_PLANET_CHECKS: %d checks, %d failures" % [checks, failures.size()])
	for msg in failures:
		print("FAIL: " + msg)
	quit(0 if failures.is_empty() else 1)
