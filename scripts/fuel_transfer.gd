class_name FuelTransfer
extends RefCounted
## Round 27 docked fuel transfer. Pure planning and apply helpers.
## Fuel moves only between sections of one docked assembly, only for the same
## resource, and only when the craft is not thrusting, undocking or skipping.
## The confirm is applied by apply() at the end of the 2 s pump; cancel changes
## nothing. Sections keep their names, fuel_owner and source_id (v4 fields).

const PUMP_S := 2.0
const DEFAULT_RESOURCE := "propellant"
const RESERVE_FRAC := 0.2


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "moved": 0.0, "amount": 0.0}


static func _f(v, fallback: float = 0.0) -> float:
	if v is int or v is float:
		var f := float(v)
		if is_finite(f):
			return f
	return fallback


static func fmt_kg(v: float) -> String:
	var n: int = int(round(maxf(0.0, v)))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func _sections(asm: Dictionary) -> Array:
	var raw = asm.get("sections", [])
	return raw if raw is Array else []


static func _resource_of(part: Dictionary, item) -> String:
	var r := str(part.get("resource", "")).strip_edges().to_lower()
	if r != "":
		return r
	if item is Array and (item as Array).size() >= 3:
		var r2 := str((item as Array)[2]).strip_edges().to_lower()
		if r2 != "":
			return r2
	return DEFAULT_RESOURCE


static func _tanks(asm: Dictionary) -> Array:
	var out: Array = []
	var parts = asm.get("parts", [])
	if not (parts is Array):
		return out
	for pi in (parts as Array).size():
		var p: Dictionary = (parts as Array)[pi] if (parts as Array)[pi] is Dictionary else {}
		var fuel = p.get("fuel", [])
		if not (fuel is Array):
			continue
		for ti in (fuel as Array).size():
			var item = (fuel as Array)[ti]
			if not (item is Array) or (item as Array).size() < 2:
				continue
			var mx: float = maxf(0.0, _f((item as Array)[1], 0.0))
			if mx <= 0.0:
				continue
			var cur: float = clampf(_f((item as Array)[0], 0.0), 0.0, mx)
			out.append({
				"part_index": pi, "tank_index": ti,
				"section": int(p.get("section", 0)),
				"cur": cur, "max": mx,
				"resource": _resource_of(p, item),
			})
	return out


static func check_state(asm: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if _f(ctx.get("throttle", 0.0)) > 0.0001 or bool(ctx.get("engines_on", false)):
		return _fail("Can't transfer while engines are on.")
	if bool(ctx.get("undocking", false)):
		return _fail("Can't transfer during undocking.")
	if bool(ctx.get("docking", false)):
		return _fail("Can't transfer during docking.")
	if bool(ctx.get("skipping", false)) or bool(ctx.get("time_skip", false)):
		return _fail("Can't transfer during time skip.")
	if bool(ctx.get("pumping", false)) or bool(ctx.get("fuel_transfer", false)):
		return _fail("A transfer is already running.")
	if asm.is_empty():
		return _fail("Can't transfer: no docked assembly.")
	var sections: Array = _sections(asm)
	if not bool(asm.get("docked", false)) or sections.size() < 2:
		return _fail("Can't transfer: no docked assembly.")
	return {"ok": true, "reason": "", "moved": 0.0, "amount": 0.0}


## One card per section: name, fuel bar values and tank count.
static func sections_info(asm: Dictionary) -> Array:
	var out: Array = []
	var sections: Array = _sections(asm)
	var tanks: Array = _tanks(asm)
	for si in sections.size():
		var sec: Dictionary = sections[si] if sections[si] is Dictionary else {}
		var cur := 0.0
		var mx := 0.0
		var count := 0
		for raw in tanks:
			var t: Dictionary = raw
			if int(t.section) != si:
				continue
			cur += float(t.cur)
			mx += float(t.max)
			count += 1
		var nm := str(sec.get("name", "")).strip_edges()
		if nm == "":
			nm = "Section %d" % (si + 1)
		out.append({
			"index": si, "name": nm,
			"fuel_owner": bool(sec.get("fuel_owner", true)),
			"source_id": str(sec.get("source_id", "")),
			"cur": cur, "max": mx, "tank_count": count,
			"percent": (100.0 * cur / mx) if mx > 0.0 else 0.0,
		})
	return out


## Build a transfer preview without changing any record.
## mode: "fill", "half" or "custom" (custom_kg in kg).
static func preview(asm: Dictionary, receiver_index: int, mode: String = "fill", custom_kg: float = 0.0, ctx: Dictionary = {}) -> Dictionary:
	var st: Dictionary = check_state(asm, ctx)
	if not bool(st.ok):
		return st
	var sections: Array = _sections(asm)
	if receiver_index < 0 or receiver_index >= sections.size():
		return _fail("Pick a section to receive fuel.")
	var rsec: Dictionary = sections[receiver_index] if sections[receiver_index] is Dictionary else {}
	if not bool(rsec.get("fuel_owner", true)):
		return _fail("Can't transfer: that section cannot take fuel.")
	var tanks: Array = _tanks(asm)
	var r_tanks: Array = []
	for raw in tanks:
		if int((raw as Dictionary).section) == receiver_index:
			r_tanks.append(raw)
	if r_tanks.is_empty():
		return _fail("Can't transfer: the receiver has no tank.")
	# Choose the first receiver resource that also has a donor tank.
	var chosen_res := ""
	var res_order: Array = []
	for raw in r_tanks:
		var rn := str((raw as Dictionary).resource)
		if not res_order.has(rn):
			res_order.append(rn)
	var donors_all: Array = []
	for raw in tanks:
		if int((raw as Dictionary).section) != receiver_index:
			donors_all.append(raw)
	for rn in res_order:
		var has_donor := false
		for raw in donors_all:
			var d: Dictionary = raw
			if str(d.resource) != str(rn):
				continue
			var dsi := int(d.section)
			if dsi >= 0 and dsi < sections.size():
				var dsec: Dictionary = sections[dsi] if sections[dsi] is Dictionary else {}
				if bool(dsec.get("fuel_owner", true)):
					has_donor = true
					break
		if has_donor:
			chosen_res = str(rn)
			break
	if chosen_res == "":
		if donors_all.is_empty():
			return _fail("Can't transfer: there is no other section to take fuel from.")
		return _fail("Can't transfer: no matching fuel type.")
	var recv_tanks: Array = []
	var free := 0.0
	for raw in r_tanks:
		if str((raw as Dictionary).resource) == chosen_res:
			recv_tanks.append(raw)
			free += float((raw as Dictionary).max) - float((raw as Dictionary).cur)
	var donor_tanks: Array = []
	var supply := 0.0
	for raw in donors_all:
		var d2: Dictionary = raw
		if str(d2.resource) != chosen_res:
			continue
		var dsi2 := int(d2.section)
		if dsi2 < 0 or dsi2 >= sections.size():
			continue
		var dsec2: Dictionary = sections[dsi2] if sections[dsi2] is Dictionary else {}
		if not bool(dsec2.get("fuel_owner", true)):
			continue
		donor_tanks.append(d2)
		supply += float(d2.cur)
	var m := str(mode).to_lower()
	if not m in ["fill", "half", "custom"]:
		m = "fill"
	var amount := 0.0
	if m == "fill":
		if free <= 1e-9:
			return _fail("Can't transfer: the receiver tank is full.")
		if supply <= 1e-9:
			return _fail("Can't transfer: the donor tank is empty.")
		amount = minf(free, supply)
	elif m == "half":
		if free <= 1e-9:
			return _fail("Can't transfer: the receiver tank is full.")
		if supply <= 1e-9:
			return _fail("Can't transfer: the donor tank is empty.")
		amount = minf(free * 0.5, supply)
	else:
		var want := _f(custom_kg, float("nan"))
		if not is_finite(want) or want <= 0.0:
			return _fail("Enter an amount above zero.")
		if want > free + 1e-6:
			return _fail("Can't transfer: the receiver tank would overfill.")
		if want > supply + 1e-6:
			return _fail("Can't transfer: not enough fuel in the donor.")
		amount = want
	if amount <= 1e-9:
		return _fail("Can't transfer: nothing would move.")
	# Simulate tank amounts. Receiver fills in order; donors drain in order.
	var new_cur: Dictionary = {}
	for raw in tanks:
		var t: Dictionary = raw
		new_cur[_tank_key(int(t.part_index), int(t.tank_index))] = float(t.cur)
	var left_r := amount
	for raw in recv_tanks:
		var t2: Dictionary = raw
		var room := float(t2.max) - float(t2.cur)
		var add := minf(room, left_r)
		if add > 0.0:
			var k := _tank_key(int(t2.part_index), int(t2.tank_index))
			new_cur[k] = float(t2.cur) + add
			left_r -= add
		if left_r <= 1e-9:
			break
	var left_d := amount
	for raw in donor_tanks:
		var t3: Dictionary = raw
		var take := minf(float(t3.cur), left_d)
		if take > 0.0:
			var k2 := _tank_key(int(t3.part_index), int(t3.tank_index))
			new_cur[k2] = float(t3.cur) - take
			left_d -= take
		if left_d <= 1e-9:
			break
	# Preview lines in section order (affected sections only).
	var lines: Array = []
	var before_by_sec: Dictionary = {}
	var after_by_sec: Dictionary = {}
	for raw in tanks:
		var t4: Dictionary = raw
		if str(t4.resource) != chosen_res:
			continue
		var si := int(t4.section)
		before_by_sec[si] = float(before_by_sec.get(si, 0.0)) + float(t4.cur)
		after_by_sec[si] = float(after_by_sec.get(si, 0.0)) + float(new_cur[_tank_key(int(t4.part_index), int(t4.tank_index))])
	for si in sections.size():
		if not after_by_sec.has(si):
			continue
		var before := float(before_by_sec.get(si, 0.0))
		var after := float(after_by_sec.get(si, 0.0))
		if absf(after - before) <= 1e-9:
			continue
		var sec4: Dictionary = sections[si] if sections[si] is Dictionary else {}
		var nm2 := str(sec4.get("name", "")).strip_edges()
		if nm2 == "":
			nm2 = "Section %d" % (si + 1)
		lines.append("%s: %s -> %s kg" % [nm2, fmt_kg(before), fmt_kg(after)])
	var moves: Array = []
	for k3 in new_cur.keys():
		var parts_k: PackedStringArray = str(k3).split(":")
		var pi2 := int(parts_k[0])
		var ti2 := int(parts_k[1])
		moves.append({"part_index": pi2, "tank_index": ti2, "new_cur": float(new_cur[k3])})
	var receiver_name := str((sections[receiver_index] as Dictionary).get("name", "Section %d" % (receiver_index + 1)))
	var preview_text := ""
	for i in lines.size():
		if i > 0:
			preview_text += "; "
		preview_text += str(lines[i])
	return {
		"ok": true, "reason": "", "mode": m,
		"assembly_id": str(asm.get("id", "")),
		"receiver": receiver_index, "receiver_name": receiver_name,
		"resource": chosen_res,
		"amount": amount, "moved": amount,
		"lines": lines, "preview_text": preview_text,
		"moves": moves,
		"receiver_free": free, "donor_supply": supply,
		"custom_kg": custom_kg,
	}


static func _tank_key(part_index: int, tank_index: int) -> String:
	return "%d:%d" % [part_index, tank_index]


## Apply a preview to the fleet active assembly and autosave. Refuses without
## changing fuel when the plan is stale or the state changed.
static func apply(fleet, plan: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if fleet == null:
		return _fail("Can't transfer: no fleet.")
	if plan.is_empty() or not bool(plan.get("ok", false)):
		return _fail(str(plan.get("reason", "Can't transfer now.")))
	var asm: Dictionary = fleet.active_craft()
	if asm.is_empty() or str(asm.get("id", "")) != str(plan.get("assembly_id", "")):
		return _fail("Can't transfer: the docked assembly changed.")
	var st: Dictionary = check_state(asm, ctx)
	if not bool(st.ok):
		return st
	var sections: Array = _sections(asm)
	var recv := int(plan.get("receiver", -1))
	if recv < 0 or recv >= sections.size():
		return _fail("Pick a section to receive fuel.")
	var rsec: Dictionary = sections[recv] if sections[recv] is Dictionary else {}
	if not bool(rsec.get("fuel_owner", true)):
		return _fail("Can't transfer: that section cannot take fuel.")
	var parts = asm.get("parts", [])
	if not (parts is Array):
		return _fail("Can't transfer: orbit data is not valid.")
	for raw in (plan.get("moves", []) as Array):
		var m: Dictionary = raw
		var pi := int(m.get("part_index", -1))
		var ti := int(m.get("tank_index", -1))
		if pi < 0 or pi >= (parts as Array).size():
			return _fail("Can't transfer: the tank is missing.")
		var part: Dictionary = (parts as Array)[pi] if (parts as Array)[pi] is Dictionary else {}
		var fuel = part.get("fuel", [])
		if not (fuel is Array) or ti < 0 or ti >= (fuel as Array).size():
			return _fail("Can't transfer: the tank is missing.")
		var item = (fuel as Array)[ti]
		if not (item is Array) or (item as Array).size() < 2:
			return _fail("Can't transfer: the tank is missing.")
		var mx: float = maxf(0.0, _f((item as Array)[1], 0.0))
		var want: float = clampf(_f(m.get("new_cur", 0.0), 0.0), 0.0, mx)
		(item as Array)[0] = want
		if (item as Array).size() >= 2:
			(item as Array)[1] = mx
	# Keep v4 ownership fields untouched; only tank amounts changed.
	var moved := float(plan.get("amount", 0.0))
	var entry := {
		"type": "fuel_transfer", "assembly_id": str(asm.get("id", "")),
		"receiver": recv, "resource": str(plan.get("resource", DEFAULT_RESOURCE)),
		"amount": moved, "preview_text": str(plan.get("preview_text", "")),
		"ut": _f(ctx.get("ut", 0.0)),
	}
	if "transfer_log" in fleet and fleet.transfer_log is Array:
		(fleet.transfer_log as Array).append(entry)
	if fleet.has_method("autosave"):
		fleet.autosave("fuel_transfer")
	if fleet.has_method("mark_changed"):
		fleet.mark_changed()
	return {
		"ok": true, "reason": "", "moved": moved, "amount": moved,
		"preview_text": str(plan.get("preview_text", "")),
		"receiver": recv, "resource": str(plan.get("resource", DEFAULT_RESOURCE)),
	}


## True only when the pump has run for the full 2 s.
static func pump_complete(elapsed_s: float) -> bool:
	return is_finite(elapsed_s) and elapsed_s >= PUMP_S - 1e-6
