extends Control
## Round 22 menu look R3 full-screen Results. One band: mission patch,
## results, actions, over a baked orbital sunrise and a Void scrim. No dialog
## card, no scroll, no raw logs. Reuses the existing result action handlers.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const ProfileScript = preload("res://scripts/profile.gd")

const SUNRISE := "res://assets/ui/r22_orbital_sunrise.png"
const ENTRY_MS := 180
const ENTRY_RISE_PX := 8.0
const STAGGER_MS := 20
const STAGGER_MAX := 6
const DRIFT_PERIOD_S := 35.0
const SCRIM_ALPHA := 0.70

class PatchDraw extends Control:
	var accent: Color = Color(1.0, 0.690196, 0.227451, 1.0)
	var draw_count: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		draw_count += 1
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.46
		if r <= 2.0:
			return
		# Outer embroidered ring, inner orbit ring and planet disc.
		draw_arc(c, r, 0.0, TAU, 72, T.A_TEXT2, 1.6, true)
		draw_arc(c, r * 0.84, 0.0, TAU, 64, T.A_LINE, 1.0, true)
		draw_arc(c, r * 0.82, -PI * 0.82, PI * 0.18, 48, accent, 2.6, true)
		var pc: Vector2 = c + Vector2(0.0, r * 0.10)
		var pr: float = r * 0.36
		draw_circle(pc, pr, T.A_SLATE)
		draw_arc(pc, pr, 0.0, TAU, 48, T.A_CYAN, 1.5, true)
		draw_arc(pc, pr * 0.72, PI * 0.08, PI * 0.92, 24, T.A_SLATE_PLUS, 1.2, true)
		# Tilted orbit ellipse around the planet.
		var pts := PackedVector2Array()
		var rot: float = deg_to_rad(-24.0)
		for i in 49:
			var a: float = TAU * float(i) / 48.0
			pts.append(c + Vector2(cos(a) * r * 0.78, sin(a) * r * 0.26).rotated(rot))
		draw_polyline(pts, T.A_TEXT1, 1.4, true)
		# Small satellite on the orbit.
		var sat_a: float = deg_to_rad(38.0)
		var sat: Vector2 = c + Vector2(cos(sat_a) * r * 0.78, sin(sat_a) * r * 0.26).rotated(rot)
		draw_circle(sat, 2.6, accent)
		# Rocket chevron above the planet.
		var top: Vector2 = c + Vector2(0.0, -r * 0.62)
		var rock_base: Vector2 = c + Vector2(0.0, -r * 0.34)
		draw_line(rock_base, top, T.A_TEXT1, 2.0, true)
		draw_polyline(PackedVector2Array([top + Vector2(-5.0, 6.0), top, top + Vector2(5.0, 6.0)]), T.A_TEXT1, 2.0, true)
		draw_line(rock_base + Vector2(-4.0, 4.0), rock_base + Vector2(0.0, 8.0), T.A_TEXT1, 1.6, true)
		draw_line(rock_base + Vector2(4.0, 4.0), rock_base + Vector2(0.0, 8.0), T.A_TEXT1, 1.6, true)
		# Three small stars in the upper-left sky of the patch.
		for sp in [Vector2(-r * 0.46, -r * 0.38), Vector2(-r * 0.30, -r * 0.58), Vector2(-r * 0.58, -r * 0.14)]:
			draw_circle(c + (sp as Vector2), 1.7, T.A_TEXT1)
		# Short cross ticks at the four cardinal points.
		for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
			var d: Vector2 = Vector2(cos(float(ang)), sin(float(ang)))
			draw_line(c + d * r * 0.90, c + d * r, T.A_TEXT2, 1.2, true)

var menu = null
var lbl_label: Label = null
var lbl_mission: Label = null
var lbl_headline: Label = null
var patch_control: PatchDraw = null
var result_rows: Array = []
var xp_block: Control = null
var lbl_xp: Label = null
var xp_track: ColorRect = null
var xp_bar: ColorRect = null
var lbl_rank: Label = null
var btn_primary: Button = null
var btn_secondary: Button = null
var btn_campaign: Button = null
var sunrise: TextureRect = null
var scrim: ColorRect = null
var grain: TextureRect = null
var band_rects: Dictionary = {}

var compact: bool = true
var success: bool = false
var entry_duration_ms: int = ENTRY_MS
var entry_rise_px: float = ENTRY_RISE_PX
var stagger_ms: int = STAGGER_MS
var stagger_max: int = STAGGER_MAX
var drift_period_s: float = DRIFT_PERIOD_S
var _built: bool = false
var _last_vp: Vector2 = Vector2(844, 390)
var _base_positions: Dictionary = {}
var _tweens: Array = []
var _drift_t: float = 0.0
var _sun_base_pos: Vector2 = Vector2.ZERO
var _sun_size: Vector2 = Vector2(844, 390)
var _xp_fraction: float = 0.0
var _headline_lines: int = 1
var _headline_px: int = 36
var _row_h: float = 24.0
var _xp_px: int = 18
var _rank_px: int = 11
var _label_px: int = 11
var _mission_px: int = 14
var _btn_px: int = 14
var _primary_text: String = "Next Mission"
var _secondary_visible: bool = true
var _campaign_visible: bool = true

func _init(menu_ref = null) -> void:
	menu = menu_ref
	name = "R22Results"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	if not _built:
		build()
	else:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _mk_label(node_name: String, text: String, font: Font, px: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	return l

func build() -> bool:
	if _built:
		return true
	_built = true
	if name == "R22Results" or name == "":
		name = "R22Results"
	z_index = 120
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	sunrise = TextureRect.new()
	sunrise.name = "R22ResultsSunrise"
	sunrise.texture = Kit.asset_texture(SUNRISE)
	sunrise.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sunrise.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sunrise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sunrise.modulate = Color(1, 1, 1, 0.92)
	add_child(sunrise)

	scrim = ColorRect.new()
	scrim.name = "R22ResultsScrim"
	scrim.color = Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, SCRIM_ALPHA)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	grain = TextureRect.new()
	grain.name = "R22ResultsGrain"
	grain.texture = Kit.grain_texture()
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grain)

	patch_control = PatchDraw.new()
	patch_control.name = "R22ResultsPatch"
	add_child(patch_control)

	lbl_label = _mk_label("R22ResultsLabel", "MISSION COMPLETE", T.a_tracked(T.a_body_font(true), 11, 0.14), 11, T.A_AMBER)
	add_child(lbl_label)

	lbl_mission = _mk_label("R22ResultsMission", "", T.a_body_font(false), 14, T.A_TEXT2)
	add_child(lbl_mission)

	lbl_headline = _mk_label("R22ResultsHeadline", "", T.a_display_font(), 36, T.A_TEXT1)
	lbl_headline.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lbl_headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_headline.clip_text = true
	lbl_headline.max_lines_visible = 2
	add_child(lbl_headline)

	result_rows.clear()
	for i in 3:
		var row := _mk_label("R22ResultRow_%d" % i, "", T.a_mono_font(), 14, T.A_TEXT1)
		add_child(row)
		result_rows.append(row)

	xp_block = Control.new()
	xp_block.name = "R22ResultsXPBlock"
	xp_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_block.focus_mode = Control.FOCUS_NONE
	add_child(xp_block)

	lbl_xp = _mk_label("R22ResultsXP", "+0 XP", T.a_mono_font(), 18, T.A_AMBER)
	xp_block.add_child(lbl_xp)
	lbl_rank = _mk_label("R22ResultsRank", "RANK · CADET", T.a_tracked(T.a_body_font(true), 11, 0.08), 11, T.A_TEXT2, HORIZONTAL_ALIGNMENT_RIGHT)
	xp_block.add_child(lbl_rank)
	xp_track = ColorRect.new()
	xp_track.name = "R22ResultsXPTrack"
	xp_track.color = T.A_SLATE_PLUS
	xp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_block.add_child(xp_track)
	xp_bar = ColorRect.new()
	xp_bar.name = "R22ResultsXPBar"
	xp_bar.color = T.A_AMBER
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_block.add_child(xp_bar)

	btn_primary = Button.new()
	btn_primary.name = "R22ResultsPrimary"
	btn_primary.text = "Next Mission"
	btn_primary.focus_mode = Control.FOCUS_ALL
	btn_primary.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_primary(btn_primary)
	btn_primary.add_theme_font_override("font", T.a_body_font(true))
	btn_primary.pressed.connect(_on_primary)
	add_child(btn_primary)

	btn_secondary = Button.new()
	btn_secondary.name = "R22ResultsReplay"
	btn_secondary.text = "Replay"
	btn_secondary.focus_mode = Control.FOCUS_ALL
	btn_secondary.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_secondary(btn_secondary, T.A_RADIUS_SHEET)
	btn_secondary.add_theme_font_override("font", T.a_body_font(true))
	btn_secondary.pressed.connect(_on_secondary)
	add_child(btn_secondary)

	btn_campaign = Button.new()
	btn_campaign.name = "R22ResultsCampaign"
	btn_campaign.text = "Return to Campaign"
	btn_campaign.focus_mode = Control.FOCUS_ALL
	btn_campaign.mouse_filter = Control.MOUSE_FILTER_STOP
	Kit.apply_text_button(btn_campaign, T.A_RADIUS_SHEET)
	btn_campaign.add_theme_font_override("font", T.a_body_font(false))
	btn_campaign.pressed.connect(_on_campaign)
	add_child(btn_campaign)

	if is_inside_tree() and get_parent() is Control:
		var p: Control = get_parent() as Control
		if p.size.x > 10.0 and p.size.y > 10.0:
			_last_vp = p.size
	apply_layout(_last_vp)
	set_process(true)
	return true

func refresh() -> void:
	if not _built:
		build()
	if menu == null or not is_instance_valid(menu):
		return
	_kill_tweens()
	var title_lbl := _menu_node("ResultsScreen/Panel/VBox/LblResultTitle") as Label
	success = false
	if title_lbl != null:
		if title_lbl.has_meta("success"):
			success = bool(title_lbl.get_meta("success"))
		else:
			success = title_lbl.text.to_upper().contains("SUCCESS")
	var ctx = menu.get("_result_context")
	var context: Dictionary = ctx if ctx is Dictionary else {}
	var action := "retry"
	var act_val = menu.get("_next_action")
	if act_val != null:
		action = str(act_val)
	var legacy_btn := menu.get("btn_next_step") as Button
	var legacy_text: String = str(legacy_btn.text) if legacy_btn != null and is_instance_valid(legacy_btn) else ""
	var headline_lbl := menu.get("lbl_outcome_headline") as Label
	if headline_lbl == null:
		headline_lbl = _menu_node("ResultsScreen/Panel/VBox/OutcomeCard/OutcomeVBox/LblOutcomeHeadline") as Label
	var headline := ""
	if headline_lbl != null and is_instance_valid(headline_lbl):
		headline = str(headline_lbl.text).strip_edges()
	if headline == "":
		headline = "Both vehicles recovered." if success else "Mission incomplete."
	var mission_lbl := _menu_node("ResultsScreen/Panel/VBox/LblResultMission") as Label
	var mission_text := str(mission_lbl.text).strip_edges() if mission_lbl != null else ""
	if mission_text == "":
		mission_text = str(context.get("mission_name", "Mission"))

	# Labels and headline.
	lbl_label.text = "MISSION COMPLETE" if success else "FLIGHT ENDED"
	lbl_label.add_theme_color_override("font_color", T.A_AMBER if success else T.A_STOP)
	if patch_control != null:
		patch_control.accent = T.A_AMBER if success else T.A_STOP
		patch_control.queue_redraw()
	lbl_mission.text = mission_text
	lbl_headline.text = headline

	# Three compact mono result rows from existing populated result fields.
	var details_lbl := _menu_node("ResultsScreen/Panel/VBox/LblResultDetails") as Label
	var detail_map := _parse_details(str(details_lbl.text) if details_lbl != null else "")
	var time_val := "—"
	var stat_time := menu.get("lbl_stat_time") as Label
	if stat_time != null and stat_time.text.strip_edges() != "":
		time_val = stat_time.text.strip_edges().trim_prefix("TIME").strip_edges()
	if time_val == "—" or time_val == "":
		time_val = str(detail_map.get("duration", ""))
	if time_val == "":
		var elapsed_ctx = context.get("elapsed", null)
		if elapsed_ctx != null:
			time_val = "%.1f s" % float(elapsed_ctx)
	if time_val == "":
		time_val = "—"
	var booster_val := "—"
	var stat_booster := menu.get("lbl_stat_booster") as Label
	if stat_booster != null and stat_booster.text.strip_edges() != "":
		booster_val = "Recovered" if stat_booster.text.to_upper().contains("OK") else "Failed"
	if booster_val == "—":
		booster_val = str(detail_map.get("booster", "—"))
	var ship_val := "—"
	var stat_ship := menu.get("lbl_stat_ship") as Label
	if stat_ship != null and stat_ship.text.strip_edges() != "":
		ship_val = "Recovered" if stat_ship.text.to_upper().contains("OK") else "Failed"
	if ship_val == "—":
		ship_val = str(detail_map.get("ship", "—"))
	if result_rows.size() == 3:
		(result_rows[0] as Label).text = _row_text("TIME", time_val)
		(result_rows[1] as Label).text = _row_text("BOOSTER", booster_val)
		(result_rows[2] as Label).text = _row_text("SHIP", ship_val)

	# XP block.
	var xp_gained: int = int(context.get("xp_gained", 0))
	var xp_after: int = int(context.get("xp_after", ProfileScript.get_total_xp()))
	var rank := str(context.get("rank", ""))
	if rank == "":
		rank = str(ProfileScript.get_rank())
	lbl_xp.text = ("+%d XP" % xp_gained) if xp_gained >= 0 else ("%d XP" % xp_gained)
	lbl_rank.text = "RANK · %s · %d XP" % [rank.to_upper(), maxi(0, xp_after)]
	_xp_fraction = _rank_fraction(xp_after)

	# Actions: one amber primary, secondary replay, quiet campaign return.
	_primary_text = "Next Mission"
	_secondary_visible = true
	_campaign_visible = true
	if action == "ladder_back_campaign":
		_primary_text = "Campaign"
		_campaign_visible = false
	elif success:
		_primary_text = "Next Mission"
	else:
		if action == "retry" or action == "retry_phase":
			_primary_text = _title_case(legacy_text if legacy_text.strip_edges() != "" else "Fly Again")
			_secondary_visible = false
		elif action == "stronger_rocket":
			_primary_text = "Build Rocket"
		elif action == "next_mission":
			_primary_text = "Next Mission"
		else:
			_primary_text = _title_case(legacy_text if legacy_text.strip_edges() != "" else "Replay")
	btn_secondary.visible = _secondary_visible
	btn_campaign.visible = _campaign_visible

	# Fit fixed labels to their current band width.
	var bands: Dictionary = _compute_bands(_last_vp)
	var mid_w: float = (bands["mid"] as Rect2).size.x
	var act_w: float = (bands["act"] as Rect2).size.x
	lbl_label.text = T.fit_text(lbl_label.text, "label", mid_w, 0.14)
	lbl_mission.text = _fit_px(lbl_mission.text, T.a_body_font(false), _mission_px, mid_w)
	for row in result_rows:
		var rl := row as Label
		rl.text = _fit_px(rl.text, T.a_mono_font(), _row_px(), mid_w)
	lbl_rank.text = _fit_px(lbl_rank.text, T.a_tracked(T.a_body_font(true), _rank_px, 0.08), _rank_px, mid_w * 0.56)
	btn_primary.text = _fit_px(_primary_text, T.a_body_font(true), _btn_px, act_w - 12.0)
	btn_secondary.text = _fit_px("Replay", T.a_body_font(true), _btn_px, act_w - 12.0)
	btn_campaign.text = _fit_px("Return to Campaign", T.a_body_font(false), _btn_px, act_w - 8.0)

	apply_layout(_last_vp)
	_play_entry()

func _row_px() -> int:
	return 14 if compact else 15

func _row_text(key: String, value: String) -> String:
	return key.rpad(8) + value

func _parse_details(text: String) -> Dictionary:
	var out := {"duration": "", "booster": "", "ship": ""}
	for raw in text.split("\n", false):
		var line := str(raw).strip_edges()
		if line.begins_with("Mission Duration:"):
			var rest := line.substr("Mission Duration:".length()).strip_edges()
			var token := rest.split(" ", false)
			if token.size() > 0:
				out["duration"] = "%s s" % str(token[0])
		elif line.begins_with("Booster ->"):
			out["booster"] = _clean_stage_value(line.substr("Booster ->".length()).strip_edges())
		elif line.begins_with("Starship ->"):
			out["ship"] = _clean_stage_value(line.substr("Starship ->".length()).strip_edges())
	return out

func _clean_stage_value(raw: String) -> String:
	var u := raw.to_upper()
	if u.contains("SAFE_TOUCHDOWN") or u.contains("STABLE_ORBIT") or u.contains("RECOVERED"):
		return "Recovered"
	if u.contains("FAIL") or u.contains("ERROR"):
		return "Failed"
	return raw.capitalize() if raw != "" else "—"

func _rank_fraction(xp: int) -> float:
	var thresholds: Array = []
	thresholds = ProfileScript.RANK_THRESHOLDS
	if thresholds.is_empty():
		return 0.0
	var x: int = maxi(0, xp)
	var idx: int = thresholds.size() - 1
	for i in thresholds.size():
		if x >= int((thresholds[i] as Dictionary).get("xp", 0)):
			idx = i
			break
	if idx <= 0:
		return 1.0
	var floor_xp: float = float((thresholds[idx] as Dictionary).get("xp", 0))
	var next_xp: float = float((thresholds[idx - 1] as Dictionary).get("xp", floor_xp + 1.0))
	if next_xp <= floor_xp:
		return 1.0
	return clampf((float(x) - floor_xp) / (next_xp - floor_xp), 0.0, 1.0)

func _title_case(raw: String) -> String:
	var text := raw.strip_edges()
	if text == "":
		return ""
	if text == text.to_upper():
		var small := ["a", "an", "and", "as", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to"]
		var words: PackedStringArray = text.to_lower().split(" ", false)
		var out: PackedStringArray = []
		for i in words.size():
			var w := str(words[i])
			if w == "":
				continue
			if i > 0 and small.has(w):
				out.append(w)
			else:
				out.append(w.substr(0, 1).to_upper() + w.substr(1))
		return " ".join(out)
	return text

func _fit_px(text: String, font: Font, px: int, max_width: float) -> String:
	if text == "" or max_width <= 4.0 or font == null:
		return text
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_width:
		out = out.substr(0, out.length() - 1)
	return out.strip_edges(false, true) + "…"

func _wrapped_line_count(text: String, font: Font, px: int, max_width: float, max_lines: int = 2) -> int:
	if text.strip_edges() == "" or font == null:
		return 1
	var lines := 1
	var cur := ""
	for raw_word in text.split(" ", false):
		var word := str(raw_word)
		var trial: String = word if cur == "" else cur + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width or cur == "":
			cur = trial
		else:
			if lines < max_lines:
				lines += 1
			cur = word
	return lines

func _compute_bands(vp: Vector2) -> Dictionary:
	var comp: bool = vp.x <= 900.0 or vp.y <= 480.0
	var margin: float = T.A_MARGIN_C if comp else T.A_MARGIN_W
	var patch_px: float = 120.0 if comp else 160.0
	var gap: float = T.A_SPACE_4 if comp else 32.0
	var act_w: float = 156.0 if comp else 220.0
	var top_h: float = 0.0
	var col_top: float = 16.0 if comp else 28.0
	var col_bottom: float = vp.y - (16.0 if comp else 28.0)
	var patch_rect := Rect2(margin, (col_top + col_bottom - patch_px) * 0.5, patch_px, patch_px)
	var act_x: float = vp.x - margin - act_w
	var act_rect := Rect2(act_x, col_top, act_w, col_bottom - col_top)
	var mid_x: float = patch_rect.end.x + gap
	var mid_w: float = maxf(120.0, act_x - gap - mid_x)
	var mid_rect := Rect2(mid_x, col_top, mid_w, col_bottom - col_top)
	return {
		"compact": comp,
		"vp": vp,
		"margin": margin,
		"patch": patch_rect,
		"mid": mid_rect,
		"act": act_rect,
	}

func apply_layout(vp: Vector2) -> void:
	if not _built:
		build()
	if vp.x < 10.0 or vp.y < 10.0:
		vp = Vector2(1280, 720)
	_last_vp = vp
	var bands: Dictionary = _compute_bands(vp)
	compact = bool(bands["compact"])
	var patch_rect: Rect2 = bands["patch"]
	var mid_rect: Rect2 = bands["mid"]
	var act_rect: Rect2 = bands["act"]
	band_rects = {"patch": patch_rect, "results": mid_rect, "actions": act_rect}
	_kill_tweens()
	# Backdrop: full-bleed sunrise slightly oversized for a slow drift, scrim, grain.
	_sun_size = vp * 1.06
	_sun_base_pos = Vector2(-vp.x * 0.03, -vp.y * 0.03)
	if sunrise != null:
		sunrise.position = _sun_base_pos
		sunrise.size = _sun_size
	if scrim != null:
		scrim.position = Vector2.ZERO
		scrim.size = vp
	if grain != null:
		grain.position = Vector2.ZERO
		grain.size = vp

	# Type sizes.
	_label_px = 11 if compact else 12
	_mission_px = 14 if compact else 16
	_headline_px = T.A_TYPE_DISPLAY_C if compact else T.A_TYPE_DISPLAY_W
	_headline_px = 36 if compact else 52
	_row_h = 24.0 if compact else 28.0
	_xp_px = 18 if compact else 22
	_rank_px = 11 if compact else 12
	_btn_px = 14 if compact else 15
	var label_tracked: Font = T.a_tracked(T.a_body_font(true), _label_px, 0.14)
	var rank_tracked: Font = T.a_tracked(T.a_body_font(true), _rank_px, 0.08)
	lbl_label.add_theme_font_override("font", label_tracked)
	lbl_label.add_theme_font_size_override("font_size", _label_px)
	lbl_mission.add_theme_font_size_override("font_size", _mission_px)
	lbl_headline.add_theme_font_size_override("font_size", _headline_px)
	lbl_xp.add_theme_font_size_override("font_size", _xp_px)
	lbl_rank.add_theme_font_override("font", rank_tracked)
	lbl_rank.add_theme_font_size_override("font_size", _rank_px)
	for row in result_rows:
		var rl := row as Label
		rl.add_theme_font_size_override("font_size", _row_px())
	btn_primary.add_theme_font_size_override("font_size", _btn_px)
	btn_secondary.add_theme_font_size_override("font_size", _btn_px)
	btn_campaign.add_theme_font_size_override("font_size", _btn_px)

	# Patch.
	if patch_control != null:
		patch_control.position = patch_rect.position
		patch_control.size = patch_rect.size
		patch_control.queue_redraw()

	# Middle column vertical composition, centred in the band.
	_headline_lines = _wrapped_line_count(lbl_headline.text, T.a_display_font(), _headline_px, mid_rect.size.x, 2)
	_headline_lines = clampi(_headline_lines, 1, 2)
	var label_h: float = float(_label_px) + 8.0
	var mission_h: float = float(_mission_px) + 8.0
	var headline_line_h: float = float(_headline_px) + 8.0
	var headline_h: float = headline_line_h * float(_headline_lines)
	var rows_h: float = _row_h * 3.0
	var rows_gap: float = 10.0 if compact else 14.0
	var xp_h: float = float(_xp_px) + 8.0 + 4.0 + 6.0 + float(_rank_px) + 6.0
	var total_h: float = label_h + 2.0 + mission_h + 4.0 + headline_h + rows_gap + rows_h + rows_gap + xp_h
	var y: float = mid_rect.position.y + maxf(0.0, (mid_rect.size.y - total_h) * 0.5)
	var x: float = mid_rect.position.x
	var w: float = mid_rect.size.x

	lbl_label.position = Vector2(x, y)
	lbl_label.size = Vector2(w, label_h)
	y += label_h + 2.0
	lbl_mission.position = Vector2(x, y)
	lbl_mission.size = Vector2(w, mission_h)
	y += mission_h + 4.0
	lbl_headline.position = Vector2(x, y)
	lbl_headline.size = Vector2(w, headline_h)
	y += headline_h + rows_gap
	for i in result_rows.size():
		var row := result_rows[i] as Label
		row.position = Vector2(x, y + float(i) * _row_h)
		row.size = Vector2(w, _row_h)
	y += rows_h + rows_gap
	if xp_block != null:
		xp_block.position = Vector2(x, y)
		xp_block.size = Vector2(w, xp_h)
	if lbl_xp != null:
		lbl_xp.position = Vector2(0.0, 0.0)
		lbl_xp.size = Vector2(w * 0.42, float(_xp_px) + 8.0)
	if lbl_rank != null:
		lbl_rank.position = Vector2(w * 0.44, 0.0)
		lbl_rank.size = Vector2(w * 0.56, float(_xp_px) + 8.0)
	var bar_y: float = float(_xp_px) + 8.0 + 2.0
	if xp_track != null:
		xp_track.position = Vector2(0.0, bar_y)
		xp_track.size = Vector2(w, 4.0)
	if xp_bar != null:
		xp_bar.position = Vector2(0.0, bar_y)
		xp_bar.size = Vector2(w * clampf(_xp_fraction, 0.0, 1.0), 4.0)

	# Actions column, vertically centred; visible buttons stack with equal gaps.
	var act_gap: float = T.A_SPACE_2 if compact else T.A_SPACE_3
	var btn_h: float = 46.0 if compact else 56.0
	var visible_buttons: Array = [btn_primary]
	if btn_secondary != null and btn_secondary.visible:
		visible_buttons.append(btn_secondary)
	if btn_campaign != null and btn_campaign.visible:
		visible_buttons.append(btn_campaign)
	var stack_h: float = float(visible_buttons.size()) * btn_h + float(maxi(0, visible_buttons.size() - 1)) * act_gap
	var ay: float = act_rect.position.y + maxf(0.0, (act_rect.size.y - stack_h) * 0.5)
	for raw in visible_buttons:
		var b := raw as Button
		if b == null:
			continue
		b.position = Vector2(act_rect.position.x, ay)
		b.size = Vector2(act_rect.size.x, btn_h)
		b.custom_minimum_size = Vector2(T.A_CONTROL_MIN, T.A_CONTROL_MIN)
		ay += btn_h + act_gap

	# Remember rest positions for reduced-motion-safe entry rise.
	_base_positions.clear()
	for node in _entry_nodes():
		if node != null and is_instance_valid(node):
			(node as Control).modulate.a = 1.0
			_base_positions[node] = (node as Control).position
	queue_redraw()

func _entry_nodes() -> Array:
	var out: Array = []
	if patch_control != null:
		out.append(patch_control)
	if lbl_label != null:
		out.append(lbl_label)
	if lbl_headline != null:
		out.append(lbl_headline)
	for row in result_rows:
		out.append(row)
	if xp_block != null:
		out.append(xp_block)
	for b in [btn_primary, btn_secondary, btn_campaign]:
		if b != null and (b as Button).is_visible_in_tree():
			out.append(b)
	return out

func _kill_tweens() -> void:
	for tw in _tweens:
		if tw != null and is_instance_valid(tw):
			(tw as Tween).kill()
	_tweens.clear()

func _play_entry() -> void:
	_kill_tweens()
	if T.is_reduced_motion():
		for node in _entry_nodes():
			var c := node as Control
			if c == null:
				continue
			if _base_positions.has(c):
				c.position = _base_positions[c]
			c.modulate.a = 1.0
		return
	var stagger_used := 0
	for raw in _entry_nodes():
		var c := raw as Control
		if c == null or not _base_positions.has(c):
			continue
		var base: Vector2 = _base_positions[c]
		var delay: float = float(mini(stagger_used, STAGGER_MAX - 1) * STAGGER_MS) / 1000.0
		stagger_used += 1
		c.position = base + Vector2(0.0, ENTRY_RISE_PX)
		c.modulate.a = 0.0
		var tw: Tween = c.create_tween().set_parallel(true)
		tw.tween_property(c, "position", base, float(ENTRY_MS) / 1000.0).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, float(ENTRY_MS) / 1000.0).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tweens.append(tw)

func _process(delta: float) -> void:
	if sunrise == null or not _built or not is_visible_in_tree():
		return
	if T.is_reduced_motion():
		_drift_t = 0.0
		sunrise.position = _sun_base_pos
		return
	_drift_t = fmod(_drift_t + delta, DRIFT_PERIOD_S)
	var phase: float = TAU * _drift_t / DRIFT_PERIOD_S
	if _last_vp.x > 0.0 and _last_vp.y > 0.0:
		sunrise.position = _sun_base_pos + Vector2(sin(phase) * _last_vp.x * 0.012, cos(phase) * _last_vp.y * 0.010)

func _on_primary() -> void:
	if menu != null and is_instance_valid(menu) and menu.has_method("_on_next_step_pressed"):
		menu._on_next_step_pressed()

func _on_secondary() -> void:
	if menu != null and is_instance_valid(menu) and menu.has_method("_on_restart_pressed"):
		menu._on_restart_pressed()

func _on_campaign() -> void:
	if menu != null and is_instance_valid(menu) and menu.has_method("_open_campaign_from_results"):
		menu._open_campaign_from_results("")

func handle_escape() -> bool:
	return false

func _menu_node(path: String) -> Node:
	if menu == null or not is_instance_valid(menu):
		return null
	var node: Node = menu.get_node_or_null(path)
	if node == null and path.begins_with("ResultsScreen/"):
		# This view is added under ResultsScreen, so allow the menu itself to be that node too.
		node = menu.get_node_or_null(path.substr("ResultsScreen/".length()))
	return node

func visible_controls() -> Array:
	var out: Array = []
	for b in [btn_primary, btn_secondary, btn_campaign]:
		if b != null and is_instance_valid(b) and (b as Button).is_visible_in_tree():
			out.append(b)
	return out
