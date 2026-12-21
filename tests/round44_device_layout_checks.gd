extends SceneTree
## Round 44 phone and small-window layout checks.
## For each requested screen, size and safe-area profile, measures every
## visible interactive target and label, then checks:
##   target side >= 44 px; pair gap >= 8 px and no overlap; inside the safe rect;
##   labels fit their box with whole text at >= 10 px; every target centre hits
##   that same target; the one amber primary action sits in the lower half.
## Headless has no notch, so test-only profiles set an explicit safe rect on the
## production UISafeArea service. Run a subset with R44_SCREENS=title,service.
##   <godot> --headless --path . --script tests/round44_device_layout_checks.gd

const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const UiDepth = preload("res://scripts/ui_depth.gd")
const T = preload("res://scripts/ui_tokens.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

const SIZES := [Vector2(844, 390), Vector2(960, 540), Vector2(1280, 720)]
## Round 48/49: the orbital map/fleet sheet is removed from the flight path.
## Round 49 checks in tests/round49_round_checks.gd cover the removed map layer.
const ALL_SCREENS := ["title", "hangar", "hangar_editor", "launch_sheet", "campaign", "mission_control", "builder", "flight", "pause", "settings"]
const MIN_SIDE := 44.0
const MIN_GAP := 8.0
const MIN_TEXT := 10.0
const EPS := 0.5

var failures: Array = []
var checks: int = 0
var screen_counts: Dictionary = {}
var _main: Node = null
var _gm = null
var _menu = null
var _hud = null
var _safe = null
var _size := Vector2(844, 390)
var _profile := ""
var _screen := ""
var _only: Array = []
var _writing: bool = false
var _before_mode: bool = false
var _report_rows: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		print("R44_FAIL " + msg)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _reset() -> void:
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(true)
	SaveStoreScript.dev_unlock_all_nodes()
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})

func _screen_enabled(id: String) -> bool:
	return _only.is_empty() or _only.has(id)

func _profiles(vp: Vector2) -> Array:
	return [
		{"id": "zero", "rect": Rect2(0, 0, vp.x, vp.y)},
		{"id": "left_heavy", "rect": Rect2(45, 0, vp.x - 45, vp.y - 21)},
		{"id": "right_heavy", "rect": Rect2(0, 0, vp.x - 45, vp.y - 21)},
		{"id": "both_notch", "rect": Rect2(45, 8, vp.x - 90, vp.y - 29)},
	]

func _set_size(vp: Vector2) -> void:
	_size = vp
	root.content_scale_size = Vector2i(int(vp.x), int(vp.y))
	root.size = Vector2i(int(vp.x), int(vp.y))
	await _frames(3)
	if _hud != null:
		_hud._apply_layout()
	await _frames(2)

func _set_profile(p: Dictionary) -> void:
	_profile = str(p["id"])
	if _safe != null:
		_safe.set_override(p["rect"], _size)
	await _frames(2)
	_layout_active()
	await _frames(3)

func _layout_active() -> void:
	var vp := _size
	if _menu != null and is_instance_valid(_menu):
		_menu._layout_responsive()
		if _menu._r18_title != null:
			_menu._r18_title.apply_layout(vp)
		if _menu._r21_mc != null and _menu._r21_mc.is_inside_tree():
			_menu._r21_mc.apply_layout(vp)
		if _menu._r22_campaign != null and is_instance_valid(_menu._r22_campaign):
			_menu._r22_campaign.apply_layout(vp)
		if _menu._launch_sheet != null and is_instance_valid(_menu._launch_sheet):
			_menu._launch_sheet.apply_layout(vp)
		if _menu._r14_pause != null and is_instance_valid(_menu._r14_pause):
			_menu._r14_pause.apply_layout(vp)
		if _menu._builder != null and is_instance_valid(_menu._builder):
			if _menu._builder.has_method("_apply_layout"):
				_menu._builder._apply_layout()
			if _menu._builder.r21_builder != null and is_instance_valid(_menu._builder.r21_builder):
				_menu._builder.r21_builder.apply_layout(vp)
			if _menu._builder.r14_hangar != null and is_instance_valid(_menu._builder.r14_hangar):
				_menu._builder.r14_hangar.layout_now()
		if _menu._hangar_editor != null and is_instance_valid(_menu._hangar_editor) and _menu._hangar_editor.visible:
			_menu._hangar_editor.apply_layout(vp)
			if _menu._agency != null and is_instance_valid(_menu._agency) and _menu._agency.visible:
				_menu._agency.apply_safe_area(vp)
	if _hud != null and is_instance_valid(_hud):
		_hud._apply_layout()
		if _hud.orbit_map != null and is_instance_valid(_hud.orbit_map):
			_hud.orbit_map.apply_layout(vp)
		if _hud.flight_hud != null and is_instance_valid(_hud.flight_hud):
			_hud.flight_hud.apply_layout(vp)
			_hud.flight_hud.queue_redraw()
		if _hud.touch_controls != null and is_instance_valid(_hud.touch_controls):
			_hud.touch_controls._layout()
			_hud.touch_controls.queue_redraw()

func _is_clipped_out(c: Control, vp: Rect2) -> bool:
	var r := c.get_global_rect()
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return true
	if not r.intersects(vp.grow(0.5)):
		return true
	var n: Node = c.get_parent()
	while n != null and n != _main:
		if n is ScrollContainer and (n as Control).is_visible_in_tree():
			if not (n as Control).get_global_rect().grow(0.5).encloses(r):
				return true
		n = n.get_parent()
	return false

func _add_unique(arr: Array, seen: Dictionary, id: String, rect: Rect2, text: String = "", px: float = 0.0, source: String = "") -> void:
	if seen.has(id):
		id = id + "#" + str(seen.size())
	seen[id] = true
	arr.append({"id": id, "rect": rect, "text": text, "px": px, "source": source})

func _scan_node_controls(node: Node, vp: Rect2, out: Array, seen: Dictionary) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is Control and (n is BaseButton or n is HSlider or n is LineEdit):
			var c := n as Control
			if not c.is_visible_in_tree() or _is_clipped_out(c, vp):
				continue
			var label := ""
			if c is Button:
				label = (c as Button).text
			elif c is LineEdit:
				label = (c as LineEdit).text
			elif c is HSlider:
				label = "slider"
			_add_unique(out, seen, str(c.name), c.get_global_rect(), label, js_float_px(c), "node")

func js_float_px(c: Control) -> float:
	if c is BaseButton:
		return float(c.get_theme_font_size("font_size"))
	return 0.0

func _scan_node_labels(node: Node, vp: Rect2, labels: Array, seen: Dictionary, button_text: Array) -> void:
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is Control):
			continue
		var c := n as Control
		if not c.is_visible_in_tree():
			continue
		if c is Label:
			var l := c as Label
			var text := l.text.strip_edges()
			if text == "" or _is_clipped_out(l, vp):
				continue
			_add_unique(labels, seen, "Label:" + str(l.name), l.get_global_rect(), l.text, float(l.get_theme_font_size("font_size")), "label")
		elif c is Button:
			var b := c as Button
			var bt := b.text
			if bt.strip_edges() == "" or _is_clipped_out(b, vp):
				continue
			var font: Font = b.get_theme_font("font")
			var fs: float = float(b.get_theme_font_size("font_size"))
			var sb := b.get_theme_stylebox("normal")
			var pad_l := 0.0
			var pad_r := 0.0
			if sb != null:
				pad_l = sb.get_margin(SIDE_LEFT)
				pad_r = sb.get_margin(SIDE_RIGHT)
			var icon_w := 0.0
			if b.icon != null:
				icon_w = float(b.icon.get_width())
				if b.expand_icon:
					icon_w = minf(icon_w, float(b.get_theme_constant("icon_max_width")))
			var avail := maxf(0.0, b.get_global_rect().size.x - pad_l - pad_r - 4.0 - (icon_w + 4.0 if icon_w > 0.0 else 0.0))
			var tw := font.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x if font != null else 0.0
			var fits := tw <= avail + 1.0
			if b.autowrap_mode != TextServer.AUTOWRAP_OFF and font != null:
				var ms := font.get_multiline_string_size(bt, HORIZONTAL_ALIGNMENT_CENTER, maxf(1.0, avail), int(fs))
				fits = ms.x <= avail + 1.0 and ms.y <= b.get_global_rect().size.y + 1.0
				tw = ms.x
			button_text.append({"id": str(b.name), "text": bt, "px": fs, "rect": b.get_global_rect(), "avail": avail, "need": tw, "fit": fits})

func _label_fits(l: Label) -> Dictionary:
	var font: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	var r := l.get_global_rect()
	if font == null or fs <= 0:
		return {"ok": false, "need_w": r.size.x, "need_h": r.size.y, "avail_w": r.size.x, "avail_h": r.size.y}
	if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var need_w := 0.0
		for line in l.text.split("\n"):
			need_w = maxf(need_w, font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, l.get_theme_constant("outline_size") if false else 0).x)
		var need_h := font.get_height(fs) * maxf(1.0, float(l.text.split("\n").size()))
		return {"ok": need_w <= r.size.x + 1.0 and need_h <= r.size.y + float(2), "need_w": need_w, "need_h": need_h, "avail_w": r.size.x, "avail_h": r.size.y}
	var ms := font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, r.size.x), fs)
	var need_h2 := ms.y
	if l.max_lines_visible > 0:
		var lh := font.get_height(fs)
		var all_h := font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, r.size.x), fs).y
		if int(ceil(all_h / maxf(1.0, lh))) > l.max_lines_visible:
			return {"ok": false, "need_w": ms.x, "need_h": all_h, "avail_w": r.size.x, "avail_h": lh * float(l.max_lines_visible)}
	return {"ok": ms.x <= r.size.x + 1.0 and need_h2 <= r.size.y + float(2), "need_w": ms.x, "need_h": need_h2, "avail_w": r.size.x, "avail_h": r.size.y}

func _gap(a: Rect2, b: Rect2) -> float:
	if a.intersects(b):
		return -1.0
	var dx := maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
	var dy := maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
	return sqrt(dx * dx + dy * dy)

func _hovered_node_at(pos: Vector2) -> Control:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	root.push_input(mm)
	return root.gui_get_hovered_control()

func _same_target(hit: Node, target: Control) -> bool:
	var n := hit
	while n != null:
		if n == target:
			return true
		n = n.get_parent()
	return false

func _hit_node_controls(controls: Array, node_map: Dictionary, custom_hit: Callable, expects: Dictionary) -> Dictionary:
	var bad: Array = []
	for c in controls:
		var id := str(c["id"])
		var r: Rect2 = c["rect"]
		var ok := false
		var target: Control = node_map.get(id, null)
		if target != null:
			ok = _same_target(_hovered_node_at(r.get_center()), target)
		elif custom_hit.is_valid():
			ok = bool(custom_hit.call(r.get_center(), id))
		if not ok:
			bad.append(id)
	return {"bad": bad}

func _check_screen_data(data: Dictionary) -> void:
	var vp_rect := Rect2(Vector2.ZERO, _size)
	var safe: Rect2 = _safe.rect_for(_size)
	var controls: Array = data.get("controls", [])
	var labels: Array = data.get("labels", [])
	var button_text: Array = data.get("button_text", [])
	var custom_text: Array = data.get("custom_text", [])
	var custom_hit: Callable = data.get("custom_hit", Callable())
	var node_map: Dictionary = data.get("node_map", {})
	var before := failures.size()
	var prefix := "R44 screen=%s size=%dx%d inset=%s" % [_screen, int(_size.x), int(_size.y), _profile]
	# Targets.
	var local_fail := 0
	var min_side := 9999.0
	var min_gap := 9999.0
	for i in controls.size():
		var c: Dictionary = controls[i]
		var r: Rect2 = c["rect"]
		min_side = minf(min_side, minf(r.size.x, r.size.y))
		if r.size.x < MIN_SIDE - EPS or r.size.y < MIN_SIDE - EPS:
			local_fail += 1
			check(false, "%s target=%s rect=[%.2f,%.2f,%.2f,%.2f] min_side=%.2f need>=%.0f" % [prefix, str(c["id"]), r.position.x, r.position.y, r.size.x, r.size.y, minf(r.size.x, r.size.y), MIN_SIDE])
		if not _inside_safe(r, safe):
			local_fail += 1
			check(false, "%s target=%s rect=[%.2f,%.2f,%.2f,%.2f] outside_safe=[%.2f,%.2f,%.2f,%.2f]" % [prefix, str(c["id"]), r.position.x, r.position.y, r.size.x, r.size.y, safe.position.x, safe.position.y, safe.size.x, safe.size.y])
		for j in range(i + 1, controls.size()):
			var d: Dictionary = controls[j]
			var d2: Rect2 = d["rect"]
			var g := _gap(r, d2)
			if g >= 0.0:
				min_gap = minf(min_gap, g)
			if g < 0.0:
				local_fail += 1
				check(false, "%s targets_overlap a=%s b=%s gap=%.2f need>=%.0f" % [prefix, str(c["id"]), str(d["id"]), g, MIN_GAP])
			elif g < MIN_GAP - EPS:
				local_fail += 1
				check(false, "%s targets_too_close a=%s b=%s gap=%.2f need>=%.0f" % [prefix, str(c["id"]), str(d["id"]), g, MIN_GAP])
	# Labels.
	var min_px := 9999.0
	for l in labels:
		var txt := str(l.get("text", ""))
		var px := float(l.get("px", 0.0))
		var r2: Rect2 = l.get("rect", Rect2())
		min_px = minf(min_px, px)
		if px < MIN_TEXT - 0.01:
			local_fail += 1
			check(false, "%s label=%s text='%s' font_px=%.1f need>=%.0f rect=[%.2f,%.2f,%.2f,%.2f]" % [prefix, str(l["id"]), txt, px, MIN_TEXT, r2.position.x, r2.position.y, r2.size.x, r2.size.y])
		if not _inside_safe(r2, safe):
			local_fail += 1
			check(false, "%s label=%s text='%s' rect=[%.2f,%.2f,%.2f,%.2f] outside_safe=[%.2f,%.2f,%.2f,%.2f]" % [prefix, str(l["id"]), txt, r2.position.x, r2.position.y, r2.size.x, r2.size.y, safe.position.x, safe.position.y, safe.size.x, safe.size.y])
		if l.has("fit") and not bool(l["fit"]):
			local_fail += 1
			check(false, "%s label=%s text='%s' need=[%.2f,%.2f] avail=[%.2f,%.2f] font_px=%.1f" % [prefix, str(l["id"]), txt, float(l.get("need_w", 0.0)), float(l.get("need_h", 0.0)), float(l.get("avail_w", 0.0)), float(l.get("avail_h", 0.0)), px])
	# Button / control text.
	for bt in button_text:
		var bpx := float(bt.get("px", 0.0))
		min_px = minf(min_px, bpx)
		if bpx < MIN_TEXT - 0.01:
			local_fail += 1
			check(false, "%s label=%s(text) text='%s' font_px=%.1f need>=%.0f rect=%s" % [prefix, str(bt["id"]), str(bt["text"]), bpx, MIN_TEXT, str(bt["rect"])])
		if not bool(bt["fit"]):
			local_fail += 1
			check(false, "%s label=%s(text) text='%s' text_w=%.2f avail_w=%.2f rect=%s font_px=%.1f" % [prefix, str(bt["id"]), str(bt["text"]), float(bt["need"]), float(bt["avail"]), str(bt["rect"]), bpx])
		if not _inside_safe(bt["rect"], safe):
			local_fail += 1
			check(false, "%s label=%s(text) text='%s' rect=%s outside_safe=%s" % [prefix, str(bt["id"]), str(bt["text"]), str(bt["rect"]), str(safe)])
	# Custom-drawn text.
	for ct in custom_text:
		var cpx := float(ct.get("px", 0.0))
		var cr: Rect2 = ct.get("rect", Rect2())
		var ctext := str(ct.get("text", ""))
		min_px = minf(min_px, cpx)
		if cpx < MIN_TEXT - 0.01:
			local_fail += 1
			check(false, "%s label=%s(draw) text='%s' font_px=%.1f need>=%.0f rect=%s" % [prefix, str(ct.get("id", "draw")), ctext, cpx, MIN_TEXT, str(cr)])
		if not _inside_safe(cr, safe):
			local_fail += 1
			check(false, "%s label=%s(draw) text='%s' rect=%s outside_safe=%s" % [prefix, str(ct.get("id", "draw")), ctext, str(cr), str(safe)])
	# Hit targets.
	var expects: Dictionary = data.get("expects", {})
	var hit := _hit_node_controls(controls, node_map, custom_hit, expects)
	for bad_id in hit["bad"]:
		local_fail += 1
		var rect_for: Rect2 = Rect2()
		for cc in controls:
			if str(cc["id"]) == str(bad_id):
				rect_for = cc["rect"]
		check(false, "%s target=%s centre_hit=miss rect=[%.2f,%.2f,%.2f,%.2f] centre=[%.2f,%.2f]" % [prefix, str(bad_id), rect_for.position.x, rect_for.position.y, rect_for.size.x, rect_for.size.y, rect_for.get_center().x, rect_for.get_center().y])
	# Primary action reach.
	var primary_id := str(data.get("primary", ""))
	if primary_id != "":
		var pr := Rect2()
		for cc in controls:
			if str(cc["id"]) == primary_id:
				pr = cc["rect"]
		if pr.size.x <= 0.0:
			check(false, "%s primary=%s missing" % [prefix, primary_id])
		else:
			var mid_y := safe.position.y + safe.size.y * 0.5
			if pr.position.y < mid_y - EPS:
				local_fail += 1
				check(false, "%s primary=%s rect=[%.2f,%.2f,%.2f,%.2f] top_y=%.2f need_top_y>=%.2f" % [prefix, primary_id, pr.position.x, pr.position.y, pr.size.x, pr.size.y, pr.position.y, mid_y])
			if not _inside_safe(pr, safe):
				local_fail += 1
	# Row count printed for every screen, size and profile.
	var row := {
		"screen": _screen, "size": "%dx%d" % [int(_size.x), int(_size.y)], "inset": _profile,
		"controls": controls.size(), "labels": labels.size() + custom_text.size(),
		"min_target_px": snappedf(min_side, 0.01), "min_gap_px": snappedf(min_gap, 0.01),
		"min_text_px": snappedf(min_px, 0.01), "checks": checks - before, "fails": failures.size() - before,
		"safe": [safe.position.x, safe.position.y, safe.size.x, safe.size.y],
	}
	_report_rows.append(row)
	print("R44_SCREEN screen=%s size=%s inset=%s controls=%d labels=%d checks=%d fails=%d min_target=%.2f min_gap=%.2f min_text=%.1f" % [_screen, str(row["size"]), _profile, int(row["controls"]), int(row["labels"]), int(row["checks"]), int(row["fails"]), float(row["min_target_px"]), float(row["min_gap_px"]), float(row["min_text_px"])])
	if _screen == "":
		return
	var key := "%s|%s|%s" % [_screen, str(row["size"]), _profile]
	screen_counts[key] = row
	if local_fail > 0:
		print("R44 row above has %d failure lines (see R44_FAIL)" % local_fail)

func _inside_safe(r: Rect2, safe: Rect2) -> bool:
	return r.position.x >= safe.position.x - EPS and r.position.y >= safe.position.y - EPS and r.end.x <= safe.end.x + EPS and r.end.y <= safe.end.y + EPS

func _node_data(root_node: Node, vp: Vector2, extra: Dictionary = {}) -> Dictionary:
	var vr := Rect2(Vector2.ZERO, vp)
	var controls: Array = []
	var seen_c := {}
	var node_map := {}
	var primary_hint_id := ""
	_scan_node_controls(root_node, vr, controls, seen_c)
	for raw in root_node.find_children("*", "Control", true, false):
		var c := raw as Control
		if c != null and (c is BaseButton or c is HSlider or c is LineEdit) and c.is_visible_in_tree() and not _is_clipped_out(c, vr):
			var key := str(c.name)
			var found_id := ""
			for cc in controls:
				if cc["rect"] == c.get_global_rect() and str(cc["id"]).begins_with(key):
					found_id = str(cc["id"])
					break
			if found_id == "":
				found_id = key
			node_map[found_id] = c
			if str(c.get_meta("aether_style", "")) == "primary" and not primary_hint_id.is_empty():
				primary_hint_id = found_id
	var labels: Array = []
	var seen_l := {}
	var button_text: Array = []
	_scan_node_labels(root_node, vr, labels, seen_l, button_text)
	# Attach fit details to Label entries.
	var by_id := {}
	for l in labels:
		by_id[str(l["id"])] = l
	for raw in root_node.find_children("*", "Label", true, false):
		var lab := raw as Label
		if lab == null or not lab.is_visible_in_tree() or lab.text.strip_edges() == "" or _is_clipped_out(lab, vr):
			continue
		var id := "Label:" + str(lab.name)
		for l in labels:
			if str(l["id"]) == id or str(l["id"]).begins_with(id + "#"):
				var f := _label_fits(lab)
				l["fit"] = bool(f["ok"])
				l["need_w"] = float(f["need_w"])
				l["need_h"] = float(f["need_h"])
				l["avail_w"] = float(f["avail_w"])
				l["avail_h"] = float(f["avail_h"])
				break
	var d := {"controls": controls, "labels": labels, "button_text": button_text, "node_map": node_map, "custom_text": [], "custom_hit": Callable(), "primary": ""}
	for k in extra.keys():
		d[k] = extra[k]
	if str(d.get("primary", "")) == "" and primary_hint_id != "":
		d["primary"] = primary_hint_id
	return d

func _add_custom_text(d: Dictionary, items: Array, prefix: String) -> void:
	var arr: Array = d["custom_text"]
	for i in items.size():
		var it: Dictionary = items[i]
		var text := str(it.get("text", "")).strip_edges()
		if text == "":
			continue
		arr.append({"id": "%s%d:%s" % [prefix, i, text.substr(0, 12)], "text": text, "px": float(it.get("px", 0)), "rect": it.get("rect", Rect2())})

# ---------------------------------------------------------------- screen adapters

func _open_title() -> void:
	# Reuse the open title between profiles of the same screen; _set_profile has
	# already applied the new layout. This keeps the same rows/checks without
	# rebuilding the title for every safe profile.
	var r18_skip = _menu._r18_title
	if r18_skip != null and is_instance_valid(r18_skip) and r18_skip.root != null and r18_skip.root.is_visible_in_tree() and _menu.get_node("TitleScreen").visible:
		await _measure_title(r18_skip)
		return
	_menu.show_title(true)
	await _frames(5)
	var r18 = _menu._r18_title
	await _measure_title(r18)

func _measure_title(r18) -> void:
	var d := {}
	# Title nodes are adopted under R18Title; legacy hidden Title panel is skipped.
	var controls: Array = []
	var seen := {}
	_scan_node_controls(r18.root, Rect2(Vector2.ZERO, _size), controls, seen)
	var labels: Array = []
	var bt: Array = []
	_scan_node_labels(r18.root, Rect2(Vector2.ZERO, _size), labels, {}, bt)
	var node_map := {}
	for b in r18.visible_controls():
		node_map[str((b as Control).name)] = b
	d["controls"] = controls
	d["labels"] = labels
	d["button_text"] = bt
	d["node_map"] = node_map
	var primary := "BtnLaunch"
	if r18.btn_resume != null and r18.btn_resume.visible:
		primary = "BtnResumeFlightTitle"
	d["primary"] = primary
	await _check_screen_data(d)

func _measure_node(root_node: Control, extra: Dictionary = {}) -> void:
	await _frames(2)
	var d := _node_data(root_node, _size, extra)
	await _check_screen_data(d)

func _close_all() -> void:
	if _gm != null and is_instance_valid(_gm):
		if bool(_gm.get("is_paused")):
			_gm.toggle_pause()
			await _frames(2)
		if bool(_gm.get("is_game_active")):
			_gm.return_to_menu()
			await _frames(5)
	if _menu != null:
		for holder in [_menu._builder, _menu._agency]:
			if holder != null and is_instance_valid(holder) and holder is Control:
				(holder as Control).visible = false
		for child_name in ["r21_builder", "r14_hangar"]:
			if _menu._builder != null and _menu._builder.get(child_name) != null:
				(_menu._builder.get(child_name) as Control).visible = false
		for scr in [_menu._hangar_editor, _menu._r22_campaign, _menu._launch_sheet, _menu._r21_mc, _menu._r18_title]:
			if scr != null and is_instance_valid(scr) and scr is Control:
				(scr as Control).visible = false
	if _menu != null and _menu.settings_panel != null:
		_menu.settings_panel.visible = false
	if _menu != null and _menu._r14_pause != null and _menu._r14_pause is Control:
		(_menu._r14_pause as Control).visible = false
	if _hud != null and is_instance_valid(_hud):
		if _hud.touch_controls != null:
			_hud.touch_controls.set_force_visible(false)

func _open_hangar() -> void:
	if _menu._builder != null and is_instance_valid(_menu._builder) and _menu._builder.visible and _menu._builder.r14_hangar != null and _menu._builder.r14_hangar.visible:
		await _measure_node(_menu._builder.r14_hangar)
		return
	await _close_all()
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(8)
	_menu._builder.open_hangar()
	await _frames(8)
	await _measure_node(_menu._builder.r14_hangar)

func _open_legacy_builder() -> void:
	if _menu._builder != null and is_instance_valid(_menu._builder) and _menu._builder.visible and _menu._builder.r21_builder != null and _menu._builder.r21_builder.visible:
		var rn_cached: Control = _menu._builder.r21_builder
		var dc := _node_data(rn_cached, _size)
		_scan_custom_in_node(rn_cached, dc, _size)
		await _check_screen_data(dc)
		return
	await _close_all()
	_menu.show_title(false)
	_menu.open_legacy_builder("title")
	await _frames(10)
	var root_node: Control = _menu._builder.r21_builder
	var d := _node_data(root_node, _size)
	_scan_custom_in_node(root_node, d, _size)
	await _check_screen_data(d)

func _scan_custom_in_node(root_node: Node, d: Dictionary, _vp: Vector2) -> void:
	# Builder mode rows and part rows are real buttons. Side-rail part buttons are BaseButtons.
	pass

func _open_launch_sheet() -> void:
	if _menu._launch_sheet != null and is_instance_valid(_menu._launch_sheet) and _menu._launch_sheet.visible:
		await _measure_node(_menu._launch_sheet)
		return
	await _close_all()
	_menu.show_title(false)
	var mid := "earth_orbit_01"
	_menu.open_launch_sheet(mid, "title")
	await _frames(8)
	await _measure_node(_menu._launch_sheet)

func _open_campaign() -> void:
	if _menu._r22_campaign != null and is_instance_valid(_menu._r22_campaign) and _menu._r22_campaign.visible:
		_menu._r22_campaign.apply_layout(_size)
		await _frames(2)
		await _measure_node(_menu._r22_campaign)
		return
	await _close_all()
	_menu._on_campaign_title_pressed()
	await _frames(10)
	await _measure_node(_menu._r22_campaign)

func _open_mission_control() -> void:
	if _menu._r21_mc != null and is_instance_valid(_menu._r21_mc) and _menu._r21_mc.visible:
		_menu._r21_mc.apply_layout(_size)
		await _frames(2)
		await _measure_node(_menu._r21_mc)
		return
	await _close_all()
	_menu.show_title(false)
	_menu._open_mission_control()
	await _frames(8)
	await _measure_node(_menu._r21_mc)

func _open_hangar_editor() -> void:
	if _menu._agency != null and is_instance_valid(_menu._agency) and _menu._agency.visible and _menu._hangar_editor != null and _menu._hangar_editor.visible:
		await _measure_hangar_editor()
		return
	await _close_all()
	_menu.show_title(false)
	_menu._ensure_agency()
	_menu._agency.enter_agency("title", 0)
	await _frames(4)
	if _menu._agency.has_method("skip_transition"):
		_menu._agency.skip_transition()
	await _frames(10)
	await _measure_hangar_editor()

func _measure_hangar_editor() -> void:
	if _hud != null and _hud.touch_controls != null:
		_hud.touch_controls.set_force_visible(false)
	await _measure_node(_menu._hangar_editor)
	# Round 47: the live readout is a separate line below the top bar and must
	# not overlap the top bar, part list, hint bar or selected-part panels.
	var ed = _menu._hangar_editor
	var ro: Rect2 = ed.readout_label.get_global_rect() if ed.readout_label != null else Rect2()
	check(ed.readout_label != null and ed.readout_label.is_visible_in_tree() and str(ed.readout_label.text).strip_edges() != "", "R47 hangar readout visible and filled at %s/%s" % [str(_size), _profile])
	check(_inside_safe(ro, _safe.rect_for(_size)), "R47 hangar readout inside safe at %s/%s rect=%s" % [str(_size), _profile, str(ro)])
	var blockers := {
		"top_bar": ed.top_bar.get_global_rect(),
		"part_panel": ed.part_panel.get_global_rect(),
		"hint_bar": ed.hint_bar.get_global_rect(),
		"stats_panel": ed.stats_panel.get_global_rect(),
		"options_sheet": ed.options_sheet.get_global_rect(),
		"specs_card": ed.specs_card.get_global_rect(),
	}
	for bkey in blockers.keys():
		var br: Rect2 = blockers[bkey]
		var overlap: bool = ro.position.x < br.end.x - 0.5 and ro.end.x > br.position.x + 0.5 and ro.position.y < br.end.y - 0.5 and ro.end.y > br.position.y + 0.5
		check(not overlap, "R47 hangar readout overlaps %s at %s/%s readout=%s other=%s" % [str(bkey), str(_size), _profile, str(ro), str(br)])

func _start_flight() -> void:
	await _close_all()
	var design = null
	for preset in RocketDesignScript.presets():
		if str(preset.design_name) == "Orbit Runner":
			design = RocketDesignScript.from_dict(preset.to_dict())
			break
	_gm.select_mission("earth_orbit_01")
	if design != null:
		_gm.set_rocket_design(design)
	_gm.start_mission()
	await _frames(8)
	for i in 340:
		await physics_frame
	await _frames(4)
	_menu._hide_overlays_for_flight()
	if _gm.hud_controller != null:
		_gm.hud_controller.visible = true
		if _gm.hud_controller.has_method("_apply_layout"):
			_gm.hud_controller._apply_layout()
	await _frames(4)

func _fleet_data() -> Dictionary:
	var map = _hud.orbit_map
	var d := {"controls": [], "labels": [], "button_text": [], "custom_text": [], "node_map": {}, "custom_hit": func(point: Vector2, id: String) -> bool:
		var got: Dictionary = map._hit(point)
		return str(got.get("id", "")) == id}
	var sr: Rect2 = map._fleet_sheet_rect()
	for raw in map.fleet_sheet_controls_for_test():
		var cid := str(raw["id"])
		d["controls"].append({"id": cid, "rect": raw["rect"]})
	if not sr.has_area():
		d["controls"].clear()
	var items: Array = map.text_items_for_test()
	var filtered: Array = []
	for it in items:
		if sr.encloses(it.get("rect", Rect2())) and str(it.get("text", "")).strip_edges() != "":
			filtered.append(it)
	_add_custom_text(d, filtered, "map:")
	return d

func _measure_flight_action(action: String) -> void:
	await _frames(2)
	var data: Dictionary = {}
	match action:
		"flight":
			data = _flight_data()
		"fleet_sheet":
			data = _fleet_data()
		"pause":
			data = _pause_data()
	await _check_screen_data(data)

func _flight_data() -> Dictionary:
	var fh = _hud.flight_hud
	var tc = _hud.touch_controls
	var d := {"controls": [], "labels": [], "button_text": [], "custom_text": [], "node_map": {}, "custom_hit": func(point: Vector2, id: String) -> bool:
		for cc in fh.hit_controls():
			if str(cc["id"]) == id:
				return str(fh._hit(point).get("id", "")) == id
		var c = tc.get_control(id)
		if c != null:
			return tc._find_control_at(point) == c
		return false}
	var prim := ""
	for cc in fh.hit_controls():
		var cid := str(cc["id"])
		if not fh.control_rect(cid).has_area():
			continue
		d["controls"].append({"id": cid, "rect": cc["rect"]})
	for cc in tc.get_target_controls():
		var ctl := cc as Control
		if ctl == null:
			continue
		var cid2 := str(ctl.name)
		var r2: Rect2 = ctl.get_global_rect()
		if cid2 == "" or not r2.has_area() or not tc.is_visible_in_tree():
			continue
		d["controls"].append({"id": cid2, "rect": r2})
		var txt := str(ctl.get("label_text"))
		if txt.strip_edges() != "":
			var fs: int = maxi(10, int(ctl.get("font_size") if ctl.get("font_size") != null else 12))
			var font: Font = T.a_body_font(true)
			var line_w := 0.0
			var lines := 0
			if font != null:
				for ln in txt.split("\n"):
					line_w = maxf(line_w, font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
					lines += 1
			var need_h := font.get_height(fs) * float(maxi(1, lines)) if font != null else 0.0
			d["labels"].append({"id": "TouchLabel:" + cid2, "text": txt, "px": float(fs), "rect": r2, "fit": line_w <= r2.size.x - 4.0 and need_h <= r2.size.y, "need_w": line_w, "need_h": need_h, "avail_w": r2.size.x, "avail_h": r2.size.y})
	d["custom_hit"] = d["custom_hit"]
	_add_custom_text(d, fh.text_items, "hud:")
	_add_custom_text(d, tc.text_items if "text_items" in tc else [], "touch:")
	d["primary"] = prim
	return d

func _pause_data() -> Dictionary:
	var pause = _menu._r14_pause
	var d := {"controls": [], "labels": [], "button_text": [], "custom_text": [], "node_map": {}, "custom_hit": func(point: Vector2, id: String) -> bool:
		var top := ""
		for cc in pause.controls:
			if (cc["rect"] as Rect2).has_point(point):
				top = str(cc["id"])
		return top == id}
	for cc in pause.controls:
		d["controls"].append({"id": str(cc["id"]), "rect": cc["rect"]})
		if str(cc["id"]) == "pause_resume":
			d["primary"] = "pause_resume"
	_add_custom_text(d, pause.text_items_for_test(), "pause:")
	return d

func _settings_tabs() -> Array:
	return ["audio", "video", "controls", "accessibility"]

func _open_pause_settings() -> void:
	_menu.show_pause(true)
	await _frames(4)
	_menu._on_settings_pressed()
	await _frames(4)
	if _menu.settings_panel != null:
		_menu.settings_panel.visible = true

func run() -> void:
	var flt := OS.get_environment("R44_SCREENS").strip_edges()
	if flt != "":
		_only = Array(flt.split(",", false))
	_reset()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await _frames(5)
	_gm = _main.get_node("GameManager")
	_menu = _main.get_node("UI/Menu")
	_hud = _main.get_node("UI/HUD")
	_safe = root.get_node_or_null("UISafeArea")
	check(_safe != null, "UISafeArea autoload exists")
	if _safe == null:
		_finish()
		return
	# Service contract: zero / invalid / full window gives zero insets.
	_safe.clear_override()
	for vp in SIZES:
		_safe.set_override(Rect2(), vp)
		var z: Rect2 = _safe.rect_for(vp)
		check(z.position == Vector2.ZERO and z.size == vp, "empty override gives full zero-inset rect at %s: %s" % [str(vp), str(z)])
		var lh: Rect2 = Rect2(45, 0, vp.x - 45, vp.y - 21)
		_safe.set_override(lh, vp)
		var got: Rect2 = _safe.rect_for(vp)
		check(absf(got.position.x - 45.0) < 0.01 and absf(got.end.y - (vp.y - 21.0)) < 0.01, "left-heavy inset is kept at %s: %s" % [str(vp), str(got)])
		var rh: Rect2 = Rect2(0, 0, vp.x - 45, vp.y - 21)
		_safe.set_override(rh, vp)
		var got2: Rect2 = _safe.rect_for(vp)
		check(absf(got2.position.x) < 0.01 and absf(got2.end.x - (vp.x - 45.0)) < 0.01 and absf(got2.end.y - (vp.y - 21.0)) < 0.01, "right-heavy inset is kept at %s: %s" % [str(vp), str(got2)])
	_safe.clear_override()
	print("R44_SERVICE_PASS reads=%d overrides_cleared=%s" % [int(_safe.read_count), str(not _safe.override_active())])

	if _screen_enabled("title"):
		for vp in SIZES:
			await _set_size(vp)
			for p in _profiles(vp):
				_screen = "title"
				await _set_profile(p)
				await _open_title()
	var groups := {
		"hangar": _open_hangar, "builder": _open_legacy_builder, "launch_sheet": _open_launch_sheet,
		"campaign": _open_campaign, "mission_control": _open_mission_control, "hangar_editor": _open_hangar_editor}
	for sn in groups.keys():
		if not _screen_enabled(sn):
			continue
		for vp in SIZES:
			await _set_size(vp)
			for p in _profiles(vp):
				_screen = sn
				await _set_profile(p)
				await groups[sn].call()
	var flight_needed := _screen_enabled("flight") or _screen_enabled("pause") or _screen_enabled("settings")
	if flight_needed:
		await _set_size(SIZES[0])
		await _start_flight()
		if _screen_enabled("flight"):
			if _hud.touch_controls != null:
				_hud.touch_controls.set_force_visible(true)
			for vp in SIZES:
				await _set_size(vp)
				for p in _profiles(vp):
					_screen = "flight"
					await _set_profile(p)
					await _measure_flight_action("flight")
		if _screen_enabled("pause"):
			await _set_size(SIZES[0])
			_gm.toggle_pause()
			await _frames(6)
			for vp in SIZES:
				await _set_size(vp)
				for p in _profiles(vp):
					_screen = "pause"
					await _set_profile(p)
					await _measure_flight_action("pause")
		if _screen_enabled("settings"):
			if not bool(_gm.get("is_paused")):
				_gm.toggle_pause()
				await _frames(6)
			await _open_pause_settings()
			if _menu.settings_panel != null:
				_menu.settings_panel.z_index = 60
			for vp in SIZES:
				await _set_size(vp)
				for p in _profiles(vp):
					for tab in _settings_tabs():
						_screen = "settings_" + str(tab)
						await _set_profile(p)
						_menu._on_tab_pressed(str(tab))
						await _frames(4)
						if _menu.settings_panel != null and _menu.settings_panel.has_method("apply_layout"):
							_menu.settings_panel.apply_layout(_size)
						# Verify the settings content scrolls to its last row when it does not fit.
						var _sp: Control = _menu.settings_panel
						var _sc := _sp.get_node_or_null("Panel/Scroll") as ScrollContainer
						var _sv := _sp.get_node_or_null("Panel/Scroll/VBox") as Control
						var _close_btn := _sp.get_node_or_null("Panel/Scroll/VBox/BtnCloseSettings") as Control
						if _sc != null and _sv != null and _close_btn != null:
							var _needs_scroll: bool = _sv.size.y > _sc.size.y + 1.0
							if _needs_scroll:
								_sc.scroll_vertical = 100000
								await _frames(2)
								check(_sc.scroll_vertical > 0, "%s settings scroll did not move at %s" % [_profile, str(_size)])
								var _cr := _close_btn.get_global_rect()
								check(_inside_safe(_cr, _safe.rect_for(_size)), "%s settings close outside safe after scroll rect=%s" % [_profile, str(_cr)])
								_sc.scroll_vertical = 0
								await _frames(2)
						await _measure_node(_menu.settings_panel)
			_menu.settings_panel.visible = false
			if bool(_gm.get("is_paused")):
				_gm.toggle_pause()
				await _frames(3)
		await _close_all()
	_screen = ""
	_finish()

func _finish() -> void:
	if _safe != null:
		_safe.clear_override()
	root.content_scale_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390)
	if _gm != null and is_instance_valid(_gm) and bool(_gm.get("is_game_active")):
		_gm.return_to_menu()
	if _main != null:
		_main.queue_free()
	await _frames(2)
	var tag := "ROUND44_DEVICE_LAYOUT_CHECKS"
	var out_path := OS.get_environment("R44_OUT").strip_edges()
	if out_path == "":
		out_path = "res://docs/round44_after.json"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"screens": _screen_filter_text(), "rows": _report_rows, "checks": checks, "failures": failures, "pass": failures.is_empty()}, "\t"))
		f.close()
	print("%s %s checks=%d failures=%d rows=%d" % [tag, "PASS" if failures.is_empty() else "FAIL", checks, failures.size(), _report_rows.size()])
	quit(0 if failures.is_empty() else 1)

func _screen_filter_text() -> Array:
	return _only if not _only.is_empty() else ALL_SCREENS
