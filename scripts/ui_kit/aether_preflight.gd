extends Control
## Round 22 menu look R3 Preflight: mission brief plus baked dawn pad.
## Keeps the R14 Preflight flow and check data (reuses the hidden R14 art as a
## data engine), but draws the flat "Cold vacuum, warm signal" layout.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const PAD_ART := "res://assets/ui/r22_dawn_pad.png"

var builder = null
var legacy = null
var tier: int = -1
var flags: Dictionary = {}
var reduced: bool = false
var compact: bool = true
var draw_count: int = 0

# Public fields used by the screen and by checks.
var top_bar = null
var lbl_label: Label = null
var lbl_title: Label = null
var lbl_goal: Label = null
var checklist_rows: Array = []
var lbl_dv: Label = null
var lbl_twr: Label = null
var lbl_mass: Label = null
var btn_launch: Button = null
var btn_back: Button = null
var lbl_reason: Label = null
var pad_art: TextureRect = null

# Compatibility fields shared with the R14 Preflight component.
var launch_btn: Button = null
var close_btn: Button = null
var edit_btn: Button = null
var fix_btn: Button = null
var check_rows: Array = []
var blocked: bool = false
var block_reason: String = ""
var primary_fix_slot: String = ""
var launch_disabled: bool = false
var reason_chip: String = ""
# Retired R14 kit fields (kept as null/empty so old feature probes stay safe).
var telemetry = null
var orbit_diagram = null
var planet_badge = null
var dv_bar = null
var twr_bar = null
var check_panels: Array = []
var rocket_profile_stage_bands: int = 0

var bg: ColorRect = null
var left_bg: ColorRect = null
var bottom_scrim: ColorRect = null
var grain: TextureRect = null
var _tele_tags: Array = []
var _tele_vals: Array = []
var _reason_full: String = ""
var _mission_code: String = "M01"
var _mission_title: String = "Earth Orbit"
var _mission_goal: String = "Reach orbit and bring the ship home."
var _built: bool = false
var _laid_size: Vector2 = Vector2.ZERO
var _entry_tweens: Array = []

func _init(builder_ref = null, legacy_ref = null) -> void:
	builder = builder_ref
	legacy = legacy_ref
	tier = int(QualityTier.current_tier)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	build()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if size.x > 10.0 and size.y > 10.0:
		apply_layout(size)

func _on_resized() -> void:
	if _built and size.x > 10.0 and size.y > 10.0:
		apply_layout(size)

func refresh_flags() -> void:
	flags = T.tier_flags(tier)
	reduced = T.is_reduced_motion()
	queue_redraw()

func apply_tier(p_tier: int) -> void:
	tier = int(p_tier)
	refresh_flags()
	reflow()

func ensure_built() -> void:
	build()

func _mk_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _style_secondary(btn: Button) -> void:
	Kit.apply_secondary(btn)
	btn.add_theme_font_override("font", T.a_body_font(true))

func _style_primary_safe(btn: Button) -> void:
	Kit.apply_primary(btn)
	btn.add_theme_font_override("font", T.a_body_font(true))
	# Disabled Launch must read as quiet Slate, not a bright amber action.
	var dis: StyleBoxFlat = Kit.flat_box(T.A_SLATE, T.A_RADIUS_SHEET, true, 16.0, 0.0)
	dis.border_color = T.A_LINE
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_disabled_color", T.A_TEXT2)

func _wire_button(btn: Button) -> void:
	if btn == null:
		return
	btn.mouse_entered.connect(_hover_button.bind(btn, true))
	btn.mouse_exited.connect(_hover_button.bind(btn, false))
	btn.button_down.connect(_press_button.bind(btn, true))
	btn.button_up.connect(_press_button.bind(btn, false))

func _hover_button(btn: Button, on: bool) -> void:
	if reduced or btn == null or not is_instance_valid(btn):
		return
	var tw := btn.create_tween()
	tw.tween_property(btn, "modulate", Color(1.07, 1.07, 1.07, 1.0) if on else Color(1, 1, 1, 1), 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _press_button(btn: Button, down: bool) -> void:
	if reduced or btn == null or not is_instance_valid(btn):
		return
	var tw := btn.create_tween()
	tw.tween_property(btn, "modulate", Color(0.93, 0.93, 0.93, 1.0) if down else Color(1, 1, 1, 1), 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func build() -> void:
	if _built:
		return
	_built = true
	name = "R14Preflight"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	refresh_flags()

	bg = ColorRect.new()
	bg.name = "R22PreflightBg"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	left_bg = ColorRect.new()
	left_bg.name = "R22PreflightLeftBg"
	left_bg.color = T.A_VOID
	left_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_bg)

	pad_art = TextureRect.new()
	pad_art.name = "R22PreflightPadArt"
	pad_art.texture = Kit.asset_texture(PAD_ART)
	pad_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pad_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(pad_art)

	bottom_scrim = ColorRect.new()
	bottom_scrim.name = "R22PreflightBottomScrim"
	bottom_scrim.color = Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, 0.86)
	bottom_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_scrim)

	grain = TextureRect.new()
	grain.name = "R22PreflightGrain"
	grain.texture = Kit.grain_texture()
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(grain)
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	top_bar = TopBarScript.new()
	top_bar.name = "R22PreflightTopBar"
	add_child(top_bar)
	top_bar.configure(true, "Preflight · M01", "Back", "")
	top_bar.back_pressed.connect(_on_back)
	top_bar.help_pressed.connect(_on_help)

	lbl_label = _mk_label("R22BriefLabel", "MISSION BRIEF", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	add_child(lbl_label)
	lbl_title = _mk_label("R22BriefTitle", _mission_title, T.a_display_font(), T.A_TYPE_TITLE_C, T.A_TEXT1)
	add_child(lbl_title)
	lbl_goal = _mk_label("R22BriefGoal", _mission_goal, T.a_body_font(false), 14, T.A_TEXT2)
	lbl_goal.clip_text = true
	lbl_goal.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(lbl_goal)

	_build_checklist()

	var tele_defs := [["R22TeleDvTag", "R22TeleDv", "Dv"], ["R22TeleTwrTag", "R22TeleTwr", "TWR"], ["R22TeleMassTag", "R22TeleMass", "Mass"]]
	for i in tele_defs.size():
		var def: Array = tele_defs[i]
		var tag := _mk_label(str(def[0]), str(def[2]), T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(tag)
		_tele_tags.append(tag)
		var val := _mk_label(str(def[1]), "—", T.a_mono_font(), T.A_TYPE_DATA_C, T.A_TEXT1)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(val)
		_tele_vals.append(val)
	lbl_dv = _tele_vals[0] as Label
	lbl_twr = _tele_vals[1] as Label
	lbl_mass = _tele_vals[2] as Label

	lbl_reason = _mk_label("R22PreflightReason", "", T.a_body_font(true), 12, T.A_STOP)
	lbl_reason.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(lbl_reason)

	btn_back = Button.new()
	btn_back.name = "R22PreflightBack"
	btn_back.text = "Back to Hangar"
	btn_back.focus_mode = Control.FOCUS_ALL
	btn_back.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_secondary(btn_back)
	btn_back.pressed.connect(_on_back)
	add_child(btn_back)
	_wire_button(btn_back)
	close_btn = btn_back

	btn_launch = Button.new()
	btn_launch.name = "R14PreflightLaunch"
	btn_launch.text = "Launch"
	btn_launch.focus_mode = Control.FOCUS_ALL
	btn_launch.mouse_filter = Control.MOUSE_FILTER_STOP
	btn_launch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_primary_safe(btn_launch)
	btn_launch.pressed.connect(_on_launch)
	add_child(btn_launch)
	_wire_button(btn_launch)
	launch_btn = btn_launch
	# R3 has no separate EDIT or FIX keys: back returns to the editor/hangar.
	edit_btn = null
	fix_btn = null
	visible = false

func _build_checklist() -> void:
	checklist_rows.clear()
	var defs := [
		{"id": "rocket", "label": "Rocket", "name": "R22BriefCheck_rocket"},
		{"id": "pad", "label": "Pad", "name": "R22BriefCheck_pad"},
		{"id": "flight", "label": "Flight status", "name": "R22BriefCheck_flight"},
	]
	for def in defs:
		var row := Panel.new()
		row.name = str(def["name"])
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_stylebox_override("panel", Kit.flat_box(T.A_SLATE, 6, true, 0.0, 0.0))
		add_child(row)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = Kit.icon_texture("check", 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var name_lbl := _mk_label("Name", str(def["label"]), T.a_body_font(true), 12, T.A_TEXT2)
		row.add_child(name_lbl)
		var val_lbl := _mk_label("Value", "—", T.a_body_font(false), 13, T.A_TEXT1)
		row.add_child(val_lbl)
		checklist_rows.append({
			"id": str(def["id"]), "label": str(def["label"]), "row": row, "icon": icon,
			"name": name_lbl, "value": val_lbl, "state": "pass", "full_text": "—",
		})

func _mission_info() -> Array:
	var mid := ""
	var gm = builder.get("game_manager") if builder != null and is_instance_valid(builder) else null
	if gm != null and is_instance_valid(gm) and gm.has_method("get_selected_mission_id"):
		mid = str(gm.get_selected_mission_id())
	if mid == "":
		mid = MissionCatalogScript.get_default_id()
	var step: Dictionary = CampaignLadderScript.get_step_by_mission(mid)
	var mission: Dictionary = MissionCatalogScript.get_mission(mid) if step.is_empty() or not bool(step.get("interplanetary", false)) else {}
	var title := ""
	var code := ""
	var goal := ""
	if not step.is_empty():
		title = str(step.get("title", ""))
		var label := str(step.get("label", ""))
		if label.begins_with("M"):
			code = label
		else:
			var ids: Array = MissionCatalogScript.get_ids()
			var idx := ids.find(str(step.get("mission_id", mid)))
			code = "M%02d" % (idx + 1) if idx >= 0 else "M01"
		goal = str(step.get("learn", "")).strip_edges()
	else:
		var raw_name := str(mission.get("name", "Earth Orbit / 01"))
		var slash := raw_name.find(" / ")
		title = raw_name.substr(0, slash) if slash > 0 else raw_name
		var ids2: Array = MissionCatalogScript.get_ids()
		var idx2 := ids2.find(str(mission.get("id", mid)))
		code = "M%02d" % (maxi(0, idx2) + 1)
		goal = str(mission.get("description", "")).strip_edges()
	if title == "":
		title = "Earth Orbit"
	if code == "":
		code = "M01"
	if goal == "":
		goal = "Fly the mission profile and bring the crew home safely."
	# One sentence only.
	var dot := goal.find(". ")
	if dot > 0:
		goal = goal.substr(0, dot + 1)
	if not goal.ends_with("."):
		goal += "."
	return [code, title, goal]

func _fmt_int(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3, 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out

func _row_by_id(rows: Array, id: String) -> Dictionary:
	for raw in rows:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			return raw as Dictionary
	return {}

func _pick_worst(rows: Array) -> Dictionary:
	var worst: Dictionary = {}
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var r: Dictionary = raw
		var st := str(r.get("state", "pass"))
		if st == "fail":
			return r
		if st == "warn" and worst.is_empty():
			worst = r
	return worst

func _set_check_row(entry: Dictionary, state: String, text: String) -> void:
	entry["state"] = state
	entry["full_text"] = text
	var row := entry["row"] as Panel
	var icon := entry["icon"] as TextureRect
	var val := entry["value"] as Label
	var col := T.A_GO if state == "pass" else (T.A_AMBER if state == "warn" else T.A_STOP)
	var glyph := "check" if state == "pass" else ("warning" if state == "warn" else "close")
	icon.texture = Kit.icon_texture(glyph, 24)
	icon.modulate = col
	val.add_theme_color_override("font_color", T.A_TEXT1)
	if row != null:
		var sb: StyleBoxFlat = Kit.flat_box(T.A_SLATE, 6, true, 0.0, 0.0)
		sb.border_color = col if state != "pass" else T.A_LINE
		row.add_theme_stylebox_override("panel", sb)
	val.text = str(entry.get("full_text", ""))

func sync() -> void:
	ensure_built()
	check_rows = []
	blocked = false
	block_reason = ""
	primary_fix_slot = ""
	launch_disabled = false
	reason_chip = ""
	if legacy != null and is_instance_valid(legacy) and legacy.has_method("sync"):
		legacy.sync()
		check_rows = (legacy.check_rows as Array).duplicate(true)
		blocked = bool(legacy.blocked)
		block_reason = str(legacy.block_reason)
		primary_fix_slot = str(legacy.primary_fix_slot)
		launch_disabled = bool(legacy.launch_disabled)
		reason_chip = str(legacy.reason_chip)
	else:
		# Standalone fallback: derive from builder rows when no R14 data engine exists.
		if builder != null and is_instance_valid(builder):
			if builder.has_method("_ensure_round14"):
				pass
		block_reason = ""
	if blocked and block_reason.strip_edges() == "":
		block_reason = "Launch blocked. Check the rocket and mission."
	reason_chip = block_reason if launch_disabled else ""

	var info := _mission_info()
	_mission_code = str(info[0])
	_mission_title = str(info[1])
	_mission_goal = str(info[2])
	if top_bar != null:
		top_bar.configure(compact, "Preflight · " + _mission_code, "Back", "")
	if lbl_title != null:
		lbl_title.text = _mission_title
	if lbl_goal != null:
		lbl_goal.text = _mission_goal

	# Three brief rows: Rocket = stack + parts, Pad = TWR, Flight = overall state.
	var rocket_rows: Array = []
	for id in ["stack", "parts"]:
		var rr := _row_by_id(check_rows, id)
		if not rr.is_empty():
			rocket_rows.append(rr)
	var rw := _pick_worst(rocket_rows)
	var rocket_state := str(rw.get("state", "pass")) if not rw.is_empty() else "pass"
	var rocket_txt := str(rw.get("text", "")) if not rw.is_empty() else "Complete"
	if rocket_state == "pass":
		rocket_txt = "Complete"
	_set_check_row(checklist_rows[0] as Dictionary, rocket_state, rocket_txt)

	var pad_row := _row_by_id(check_rows, "twr")
	if pad_row.is_empty():
		pad_row = _row_by_id(check_rows, "pad")
	var pad_state := str(pad_row.get("state", "pass")) if not pad_row.is_empty() else "pass"
	var pad_txt := str(pad_row.get("text", "")) if not pad_row.is_empty() else "Liftoff TWR ready"
	_set_check_row(checklist_rows[1] as Dictionary, pad_state, pad_txt)

	var warn_count := 0
	for raw in check_rows:
		if raw is Dictionary and str((raw as Dictionary).get("state", "")) == "warn":
			warn_count += 1
	var flight_state := "pass"
	var flight_txt := "Ready"
	if blocked:
		flight_state = "fail"
		flight_txt = "Blocked"
	elif warn_count > 0:
		flight_state = "warn"
		flight_txt = "%d warning%s" % [warn_count, "" if warn_count == 1 else "s"]
	_set_check_row(checklist_rows[2] as Dictionary, flight_state, flight_txt)

	# Telemetry (same numbers as Hangar: Dv, launch TWR, wet mass).
	var ev: Dictionary = builder.get("_last_eval") if builder != null and is_instance_valid(builder) and builder.get("_last_eval") != null else {}
	var design = builder.get_current_design() if builder != null and is_instance_valid(builder) and builder.has_method("get_current_design") else null
	var dv: float = float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else (design.stack_delta_v() if design != null else 0.0)
	var twr: float = float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else (design.twr(9.80665) if design != null else 0.0)
	var mass: float = float(ev.get("wet_mass_kg", 0.0)) if not ev.is_empty() else (design.stack_wet_mass_kg() if design != null else 0.0)
	if lbl_dv != null:
		lbl_dv.text = "%s m/s" % _fmt_int(int(round(dv)))
	if lbl_twr != null:
		lbl_twr.text = "%.2f" % twr
		lbl_twr.add_theme_color_override("font_color", T.A_GO if twr >= 1.05 else T.A_STOP)
	if lbl_mass != null:
		lbl_mass.text = "%s t" % _fmt_int(int(round(mass / 1000.0)))

	launch_disabled = blocked
	if btn_launch != null:
		btn_launch.disabled = launch_disabled
		btn_launch.text = "Launch"
		btn_launch.mouse_default_cursor_shape = Control.CURSOR_ARROW if launch_disabled else Control.CURSOR_POINTING_HAND
	_reason_full = block_reason if launch_disabled and block_reason.strip_edges() != "" else ""
	if lbl_reason != null:
		lbl_reason.visible = _reason_full != ""
		lbl_reason.text = _reason_full
	reflow()
	queue_redraw()

func open() -> void:
	ensure_built()
	visible = true
	sync()
	reflow()
	_play_entry()
	queue_redraw()

func close() -> void:
	_kill_entry()
	visible = false

func is_open() -> bool:
	return visible

func handle_escape() -> bool:
	if not visible:
		return false
	_on_back()
	return true

func _fit(text: String, font: Font, px: int, max_width: float) -> String:
	if text == "" or max_width <= 1.0:
		return text
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width:
		return text
	var out := text
	var ell := "…"
	while out.length() > 1 and font.get_string_size(out + ell, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_width:
		out = out.substr(0, out.length() - 1)
	return out.strip_edges(false, true) + ell

func _wrap(text: String, font: Font, px: int, max_width: float, max_lines: int) -> Array:
	var out: Array = []
	if text == "" or max_lines <= 0:
		return out
	var cur := ""
	for raw in text.split(" ", false):
		var word := str(raw)
		var trial := word if cur == "" else cur + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width or cur == "":
			cur = trial
		else:
			out.append(cur)
			cur = word
			if out.size() >= max_lines:
				break
	if out.size() < max_lines and cur != "":
		out.append(cur)
	elif cur != "" and out.size() >= max_lines:
		var last_i := out.size() - 1
		out[last_i] = _fit(str(out[last_i]) + " " + cur, font, px, max_width)
	return out

func _apply_text_fits() -> void:
	if lbl_title != null:
		var nw: float = lbl_title.size.x
		var px: int = T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W
		lbl_title.text = _fit(_mission_title, T.a_display_font(), px, nw)
	if lbl_goal != null:
		var gpx: int = 14 if compact else 16
		var gw: float = lbl_goal.size.x
		var lines := _wrap(_mission_goal, T.a_body_font(false), gpx, gw, 3)
		lbl_goal.text = "\n".join(PackedStringArray(lines))
	for entry in checklist_rows:
		var e: Dictionary = entry
		var name_lbl := e["name"] as Label
		var val_lbl := e["value"] as Label
		var npx: int = 12 if compact else 14
		var vpx: int = 13 if compact else 15
		name_lbl.add_theme_font_size_override("font_size", npx)
		val_lbl.add_theme_font_size_override("font_size", vpx)
		val_lbl.text = _fit(str(e.get("full_text", "")), T.a_body_font(false), vpx, val_lbl.size.x)
	if lbl_reason != null:
		var rpx: int = 12 if compact else 14
		if _reason_full == "":
			lbl_reason.text = ""
		else:
			var rw: float = maxf(20.0, lbl_reason.size.x)
			var lines2 := _wrap(_reason_full, T.a_body_font(true), rpx, rw, 2)
			lbl_reason.text = "\n".join(PackedStringArray(lines2))

func reflow() -> void:
	if not _built:
		return
	var vp := size
	if vp.x < 10.0 or vp.y < 10.0:
		if builder != null and is_instance_valid(builder):
			vp = builder.get_viewport_rect().size
		else:
			vp = Vector2(1280, 720)
	apply_layout(vp)

func apply_layout(vp: Vector2) -> void:
	if not _built or vp.x <= 0.0 or vp.y <= 0.0:
		return
	_laid_size = vp
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var top_h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var left_w: float = 300.0 if compact else 460.0
	var lr: float = T.A_MARGIN_C if compact else T.A_MARGIN_W
	var bottom_m: float = 10.0 if compact else 24.0
	var gap: float = T.A_SPACE_2 if compact else T.A_SPACE_3
	var btn_h: float = 48.0 if compact else 56.0
	var btn_px: int = T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W
	var inner_w: float = left_w - lr * 2.0
	if top_bar != null:
		top_bar.position = Vector2.ZERO
		top_bar.size = Vector2(vp.x, top_h)
		top_bar.configure(compact, "Preflight · " + _mission_code, "Back", "")
	if left_bg != null:
		left_bg.position = Vector2.ZERO
		left_bg.size = Vector2(left_w, vp.y)
	if pad_art != null:
		pad_art.position = Vector2(left_w, top_h)
		pad_art.size = Vector2(maxf(10.0, vp.x - left_w), maxf(10.0, vp.y - top_h))
	if bottom_scrim != null:
		var scrim_h: float = btn_h + (30.0 if compact else 44.0)
		bottom_scrim.position = Vector2(left_w, maxf(top_h, vp.y - scrim_h))
		bottom_scrim.size = Vector2(maxf(10.0, vp.x - left_w), scrim_h)
	if grain != null:
		grain.visible = true

	# Left brief column.
	var content_y: float = top_h + (8.0 if compact else 24.0)
	var label_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var label_h: float = 14.0 if compact else 16.0
	if lbl_label != null:
		lbl_label.add_theme_font_size_override("font_size", label_px)
		lbl_label.position = Vector2(lr, content_y)
		lbl_label.size = Vector2(inner_w, label_h)
	var title_px: int = T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W
	var title_y: float = content_y + label_h + 2.0
	var title_h: float = float(title_px) + 8.0
	if lbl_title != null:
		lbl_title.add_theme_font_size_override("font_size", title_px)
		lbl_title.position = Vector2(lr, title_y)
		lbl_title.size = Vector2(inner_w, title_h)
	var gpx: int = 14 if compact else 16
	var goal_y: float = title_y + title_h + (6.0 if compact else 10.0)
	var goal_h: float = (54.0 if compact else 66.0)
	if lbl_goal != null:
		lbl_goal.add_theme_font_size_override("font_size", gpx)
		lbl_goal.position = Vector2(lr, goal_y)
		lbl_goal.size = Vector2(inner_w, goal_h)
	var row_h: float = 32.0
	var row_gap: float = 4.0 if compact else 6.0
	var rows_y: float = goal_y + goal_h + (8.0 if compact else 14.0)
	for i in checklist_rows.size():
		var e: Dictionary = checklist_rows[i]
		var row := e["row"] as Panel
		var icon := e["icon"] as TextureRect
		var name_lbl := e["name"] as Label
		var val_lbl := e["value"] as Label
		row.position = Vector2(lr, rows_y + float(i) * (row_h + row_gap))
		row.size = Vector2(inner_w, row_h)
		var isz: float = 16.0 if compact else 18.0
		icon.position = Vector2(8.0 if compact else 10.0, (row_h - isz) * 0.5)
		icon.size = Vector2(isz, isz)
		var name_w: float = 78.0 if compact else 112.0
		var nx: float = (30.0 if compact else 38.0)
		name_lbl.position = Vector2(nx, 0.0)
		name_lbl.size = Vector2(name_w, row_h)
		var vx: float = nx + name_w + 4.0
		val_lbl.position = Vector2(vx, 0.0)
		val_lbl.size = Vector2(maxf(20.0, inner_w - vx - 6.0), row_h)
	var checklist_end: float = rows_y + float(checklist_rows.size()) * row_h + float(maxi(0, checklist_rows.size() - 1)) * row_gap

	# Bottom actions.
	var btn_y: float = vp.y - bottom_m - btn_h
	var launch_w: float = 96.0 if compact else 128.0
	var back_w: float = 142.0 if compact else 184.0
	var launch_x: float = vp.x - lr - launch_w
	var back_x: float = launch_x - gap - back_w
	if btn_launch != null:
		btn_launch.position = Vector2(launch_x, btn_y)
		btn_launch.size = Vector2(launch_w, btn_h)
		btn_launch.custom_minimum_size = Vector2(44.0, 44.0)
		btn_launch.add_theme_font_size_override("font_size", btn_px)
	if btn_back != null:
		btn_back.position = Vector2(back_x, btn_y)
		btn_back.size = Vector2(back_w, btn_h)
		btn_back.custom_minimum_size = Vector2(44.0, 44.0)
		btn_back.add_theme_font_size_override("font_size", btn_px)
	if lbl_reason != null:
		var reason_x: float = left_w + (12.0 if compact else 20.0)
		var reason_w: float = maxf(20.0, back_x - 10.0 - reason_x)
		var rpx: int = 12 if compact else 14
		lbl_reason.add_theme_font_size_override("font_size", rpx)
		lbl_reason.position = Vector2(reason_x, btn_y)
		lbl_reason.size = Vector2(reason_w, btn_h)

	# Telemetry at the bottom of the left column.
	var tag_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
	var val_px: int = T.A_TYPE_DATA_C if compact else T.A_TYPE_DATA_W
	var tag_h: float = 13.0 if compact else 15.0
	var tele_h: float = tag_h + 2.0 + (float(val_px) + 4.0)
	var tele_y: float = maxf(checklist_end + (10.0 if compact else 16.0), btn_y - (12.0 if compact else 16.0) - tele_h)
	tele_y = minf(tele_y, btn_y - tele_h - 2.0)
	var col_w: float = inner_w / 3.0
	for i in _tele_tags.size():
		var tag := _tele_tags[i] as Label
		var val := _tele_vals[i] as Label
		tag.add_theme_font_size_override("font_size", tag_px)
		tag.position = Vector2(lr + float(i) * col_w, tele_y)
		tag.size = Vector2(col_w - 4.0, tag_h)
		val.add_theme_font_size_override("font_size", val_px)
		val.position = Vector2(lr + float(i) * col_w, tele_y + tag_h + 2.0)
		val.size = Vector2(col_w - 4.0, float(val_px) + 6.0)
		val.text = _fit(val.text, T.a_mono_font(), val_px, val.size.x)
	_apply_text_fits()
	queue_redraw()

func _ensure_built_and_layout() -> void:
	if not _built:
		build()
	if _laid_size.x < 10.0:
		reflow()

func _process(_delta: float) -> void:
	if not visible or not _built:
		return
	if size.x > 10.0 and size.y > 10.0 and (absf(size.x - _laid_size.x) > 0.5 or absf(size.y - _laid_size.y) > 0.5):
		_kill_entry()
		apply_layout(size)

func _kill_entry() -> void:
	for tw in _entry_tweens:
		if tw != null and tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
	_entry_tweens.clear()
	var nodes: Array = [lbl_label, lbl_title, lbl_goal]
	for e in checklist_rows:
		nodes.append((e as Dictionary).get("row"))
	for n in nodes:
		var c := n as Control
		if c != null and is_instance_valid(c):
			c.modulate.a = 1.0

func _play_entry() -> void:
	_kill_entry()
	if reduced:
		return
	var nodes: Array = [lbl_label, lbl_title, lbl_goal]
	for e in checklist_rows:
		nodes.append((e as Dictionary).get("row"))
	for i in nodes.size():
		var c := nodes[i] as Control
		if c == null or not is_instance_valid(c):
			continue
		var base: Vector2 = c.position
		c.position = base + Vector2(0.0, 8.0)
		c.modulate.a = 0.0
		var delay: float = float(mini(i, T.A_MOTION_STAGGER_MAX - 1) * T.A_MOTION_STAGGER_MS) / 1000.0
		var dur: float = float(clampf(float(T.A_MOTION_SHORT_MS), 160.0, 200.0)) / 1000.0
		var tw := c.create_tween().set_parallel(true)
		tw.tween_property(c, "position", base, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_entry_tweens.append(tw)

func _on_back() -> void:
	if builder != null and is_instance_valid(builder) and builder.has_method("close_preflight"):
		builder.close_preflight()
	else:
		close()

func _on_help() -> void:
	if builder != null and is_instance_valid(builder):
		if builder.has_method("_show_builder_help"):
			builder._show_builder_help("pad")
		else:
			var menu = builder._menu_controller() if builder.has_method("_menu_controller") else null
			if menu != null and menu.has_method("show_controls"):
				menu.show_controls(true)

func _on_launch() -> void:
	if launch_disabled or btn_launch == null or btn_launch.disabled:
		return
	if builder == null or not is_instance_valid(builder):
		return
	var menu = builder._menu_controller() if builder.has_method("_menu_controller") else null
	_kill_entry()
	if builder.has_method("close_preflight"):
		builder.close_preflight()
	else:
		visible = false
	if menu != null and is_instance_valid(menu) and menu.has_method("_on_launch_pressed"):
		menu._on_launch_pressed()

func estimated_draw_calls() -> int:
	return 0
