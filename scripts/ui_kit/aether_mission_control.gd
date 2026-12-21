extends Control
## R21 Mission Control hub: Active mission card, four World tiles, Campaign row.
## Reuses the legacy buttons and data flow; old visuals stay hidden and inert.

const T = preload("res://scripts/ui_tokens.gd")
const SafeArea = preload("res://scripts/ui_safe_area.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const PlanetPortraitScript = preload("res://scripts/planet_portrait_badge.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")

const WORLD_IDS := ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]
const WORLD_COLS := 5
const STARFIELD := "res://assets/ui/r21_starfield.png"
const EARTH_LIMB := "res://assets/ui/r21_earth_limb.png"

var menu = null
var root: Control = null
var top_bar = null
var bg: ColorRect = null
var starfield: TextureRect = null
var earth_limb: TextureRect = null
var grain: TextureRect = null
var active_card: Panel = null
var lbl_active_tag: Label = null
var earth_disc = null
var lbl_mission_title: Label = null
var lbl_step: Label = null
var lbl_status: Label = null
var bar_bg: ColorRect = null
var bar_fill: ColorRect = null
var btn_fly: Button = null
var btn_brief: Button = null
var worlds_panel: Panel = null
var world_scroll: ScrollContainer = null
var world_strip: Control = null
var lbl_worlds: Label = null
var world_buttons: Dictionary = {}
var campaign_panel: Panel = null
var lbl_campaign_tag: Label = null
var lbl_campaign_count: Label = null
var btn_campaign: Button = null
var compact: bool = true
var _layout_done: bool = false

func _init(menu_ref) -> void:
	menu = menu_ref
	name = "R21MissionControl"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func build() -> bool:
	if menu == null:
		return false
	var mc := menu.get_node_or_null("MissionControl") as Control
	if mc == null:
		return false
	mc.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Adopt the real action buttons before hiding the legacy tree.
	btn_fly = mc.find_child("BtnLaunchSelected", true, false) as Button
	btn_brief = mc.find_child("BtnBriefMC", true, false) as Button
	btn_campaign = mc.find_child("BtnCampaignMC", true, false) as Button
	_adopt(btn_fly)
	_adopt(btn_brief)
	_adopt(btn_campaign)
	_hide_legacy(mc)
	_build_background()
	_build_top_bar()
	_build_active_card()
	_build_worlds()
	_build_campaign_row()
	_style_actions()
	refresh()
	apply_layout(menu.get_viewport_rect().size if menu.is_inside_tree() else Vector2(1280, 720))
	return true

func _adopt(node: Button) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != self:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		add_child(node)
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.focus_mode = Control.FOCUS_ALL

func _hide_legacy(mc: Control) -> void:
	for nm in ["DimBackground", "Margin"]:
		var c := mc.get_node_or_null(nm) as Control
		if c != null:
			_make_inert(c)

func _make_inert(c: Node) -> void:
	if c is Control:
		(c as Control).visible = false
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	for ch in c.get_children():
		_make_inert(ch)

func _build_background() -> void:
	bg = ColorRect.new()
	bg.name = "R21MCMBackdrop"
	bg.color = T.A_VOID
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	starfield = TextureRect.new()
	starfield.name = "R21MCStarfield"
	starfield.texture = Kit.asset_texture(STARFIELD)
	starfield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	starfield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	starfield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	starfield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(starfield)
	earth_limb = TextureRect.new()
	earth_limb.name = "R21MCEarthLimb"
	earth_limb.texture = Kit.asset_texture(EARTH_LIMB)
	earth_limb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	earth_limb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	earth_limb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	earth_limb.modulate = Color(1, 1, 1, 0.72)
	add_child(earth_limb)
	grain = TextureRect.new()
	grain.name = "R21MCGrain"
	grain.texture = Kit.grain_texture()
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(grain)

func _build_top_bar() -> void:
	top_bar = TopBarScript.new()
	top_bar.name = "R21MCTopBar"
	add_child(top_bar)
	top_bar.configure(true, "MISSION CONTROL", "Back", "PILOT · CADET")
	top_bar.back_pressed.connect(func() -> void:
		if menu.has_method("_close_mission_control_to_title"):
			menu._close_mission_control_to_title())
	top_bar.help_pressed.connect(func() -> void:
		if menu.has_method("show_help_article"):
			menu.show_help_article(HelpContentScript.screen_article("mission_control")))

func _new_label(node_name: String, text: String, font: Font, px: int, color: Color) -> Label:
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

func _build_active_card() -> void:
	active_card = Panel.new()
	active_card.name = "R21ActiveCard"
	active_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	active_card.add_theme_stylebox_override("panel", Kit.panel_box(false, T.A_RADIUS_SHEET, 16.0))
	add_child(active_card)
	lbl_active_tag = _new_label("R21ActiveTag", "ACTIVE MISSION", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	active_card.add_child(lbl_active_tag)
	earth_disc = PlanetPortraitScript.new("earth", 64.0, false)
	earth_disc.name = "R21EarthDisc"
	active_card.add_child(earth_disc)
	lbl_mission_title = _new_label("R21ActiveTitle", "M01 · Earth Orbit", T.a_display_font(), T.A_TYPE_TITLE_C, T.A_TEXT1)
	active_card.add_child(lbl_mission_title)
	lbl_step = _new_label("R21ActiveStep", "Step 1 of 4", T.a_body_font(false), T.A_TYPE_BODY_C, T.A_TEXT2)
	active_card.add_child(lbl_step)
	bar_bg = ColorRect.new()
	bar_bg.name = "R21ProgressTrack"
	bar_bg.color = T.A_SLATE_PLUS
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	active_card.add_child(bar_bg)
	bar_fill = ColorRect.new()
	bar_fill.name = "R21ProgressFill"
	bar_fill.color = T.A_AMBER
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(bar_fill)
	lbl_status = _new_label("R21MissionStatus", "", T.a_body_font(false), 11, T.A_TEXT2)
	lbl_status.name = "R21MissionStatus"
	active_card.add_child(lbl_status)

func _build_worlds() -> void:
	worlds_panel = Panel.new()
	worlds_panel.name = "R21WorldsPanel"
	worlds_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	worlds_panel.add_theme_stylebox_override("panel", Kit.panel_box(false, T.A_RADIUS_SHEET, 16.0))
	add_child(worlds_panel)
	lbl_worlds = _new_label("R21WorldsTitle", "WORLDS", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	worlds_panel.add_child(lbl_worlds)
	# Round 29: all 9 worlds live in a scrollable strip; every mission is reachable.
	world_scroll = ScrollContainer.new()
	world_scroll.name = "R21WorldScroll"
	world_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	world_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	world_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	worlds_panel.add_child(world_scroll)
	world_strip = Control.new()
	world_strip.name = "R21WorldStrip"
	world_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_scroll.add_child(world_strip)
	for pid in WORLD_IDS:
		var b := Button.new()
		b.name = "R21WorldButton_%s" % pid
		b.text = ""
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.clip_contents = true
		b.pressed.connect(func() -> void:
			if menu.has_method("_on_planet_pressed"):
				menu._on_planet_pressed(pid))
		world_strip.add_child(b)
		var badge = PlanetPortraitScript.new(pid, 64.0, false)
		badge.name = "R21WorldDisc_%s" % pid
		b.add_child(badge)
		var planet := PlanetCatalogScript.get_planet(pid)
		var name_lbl := _new_label("R21WorldName_%s" % pid, str(planet.get("name", str(pid).capitalize())), T.a_body_font(true), T.A_TYPE_BODY_C, T.A_TEXT1)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(name_lbl)
		var state_lbl := _new_label("R21WorldState_%s" % pid, "", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
		state_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(state_lbl)
		world_buttons[pid] = {"button": b, "badge": badge, "name": name_lbl, "state": state_lbl}

func _build_campaign_row() -> void:
	campaign_panel = Panel.new()
	campaign_panel.name = "R21CampaignPanel"
	campaign_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	campaign_panel.add_theme_stylebox_override("panel", Kit.flat_box(T.A_INK, T.A_RADIUS_CARD, true, 14.0, 0.0))
	add_child(campaign_panel)
	lbl_campaign_tag = _new_label("R21CampaignTag", "CAMPAIGN", T.a_tracked(T.a_body_font(true), T.A_TYPE_LABEL_C, T.A_TRACK_LABEL_C), T.A_TYPE_LABEL_C, T.A_TEXT2)
	campaign_panel.add_child(lbl_campaign_tag)
	lbl_campaign_count = _new_label("R21CampaignCount", "0 / 15", T.a_mono_font(), T.A_TYPE_DATA_C, T.A_TEXT1)
	lbl_campaign_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	campaign_panel.add_child(lbl_campaign_count)
	if btn_campaign != null:
		if btn_campaign.get_parent() != null:
			btn_campaign.get_parent().remove_child(btn_campaign)
		campaign_panel.add_child(btn_campaign)

func _style_actions() -> void:
	if btn_fly != null:
		btn_fly.text = "FLY"
		Kit.apply_primary(btn_fly)
		btn_fly.custom_minimum_size = Vector2(88, T.A_CONTROL_MIN)
	if btn_brief != null:
		btn_brief.text = "BRIEF"
		Kit.apply_secondary(btn_brief)
		btn_brief.custom_minimum_size = Vector2(88, T.A_CONTROL_MIN)
	if btn_campaign != null:
		btn_campaign.text = "CAMPAIGN"
		btn_campaign.icon = null
		Kit.apply_secondary(btn_campaign, T.A_RADIUS_CHIP)
		btn_campaign.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C)
		btn_campaign.custom_minimum_size = Vector2(110, T.A_CONTROL_MIN)

func style_primary(btn: Button) -> void:
	if btn == btn_fly and btn != null:
		Kit.apply_primary(btn)
		btn.text = "FLY"

func _mission_line() -> Array:
	var mid := str(menu.get("_mc_selected_mission_id")) if menu != null else MissionCatalogScript.get_default_id()
	var mission: Dictionary = MissionCatalogScript.get_mission(mid)
	var planet_id := str(mission.get("planet_id", "earth"))
	# Round 29: campaign missions show their real ladder label and step number.
	var ladder: Dictionary = CampaignLadderScript.get_step_by_mission(str(mission.get("id", mid)))
	if not ladder.is_empty():
		return ["%s · %s" % [str(ladder.get("label", "01")), str(ladder.get("title", ""))], planet_id, int(ladder.get("step", 1)), CampaignLadderScript.total_steps(), mission]
	var raw_name := str(mission.get("name", "Earth Orbit / 01"))
	var slash := raw_name.find(" / ")
	var title := raw_name.substr(0, slash) if slash > 0 else raw_name
	return [title, planet_id, 1, 1, mission]
func refresh() -> void:
	if root == null and top_bar == null:
		return
	var line := _mission_line()
	var planet_id := str(line[1])
	if lbl_mission_title != null:
		lbl_mission_title.text = str(line[0])
	# Keep title type at 26/34.
	lbl_mission_title.add_theme_font_size_override("font_size", T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W)
	if earth_disc != null:
		earth_disc.set_planet(planet_id)
	if lbl_step != null:
		lbl_step.text = "Step %d of %d" % [int(line[2]), int(line[3])]
		lbl_step.add_theme_font_size_override("font_size", T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W)
	if bar_fill != null and bar_bg != null:
		var frac: float = float(int(line[2])) / float(maxi(1, int(line[3])))
		bar_fill.size = Vector2(bar_bg.size.x * clampf(frac, 0.0, 1.0), bar_bg.size.y)
	if lbl_status != null:
		var lock: Dictionary = {}
		if menu != null and menu.has_method("_mission_lock_info"):
			lock = menu._mission_lock_info(line[4] as Dictionary)
		if bool(lock.get("locked", false)):
			lbl_status.text = str(lock.get("reason", "LOCKED"))
			lbl_status.add_theme_color_override("font_color", T.A_TEXT2)
		else:
			lbl_status.text = "READY"
			lbl_status.add_theme_color_override("font_color", T.A_GO)
	if btn_fly != null:
		var fly_px: int = T.A_TYPE_CARD_C if compact else T.A_TYPE_CARD_W
		btn_fly.add_theme_font_size_override("font_size", fly_px)
	if btn_brief != null:
		btn_brief.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
	if btn_campaign != null:
		btn_campaign.add_theme_font_size_override("font_size", T.A_TYPE_BUTTON_C if compact else T.A_TYPE_BUTTON_W)
	# Pilot chip.
	if top_bar != null:
		var rank := "Cadet"
		if menu != null and menu.has_method("_selected_mission_safe"):
			pass
		var raw := ""
		if ClassDB.class_exists("Profile") or true:
			raw = str(ProfileScript.get_rank()).strip_edges()
		if raw != "":
			rank = raw
		top_bar.set_chip("PILOT · " + rank.to_upper(), true)
	# Worlds.
	for pid in WORLD_IDS:
		var entry: Dictionary = world_buttons.get(pid, {})
		if entry.is_empty():
			continue
		var b := entry["button"] as Button
		var active: bool = pid == planet_id
		var planet: Dictionary = PlanetCatalogScript.get_planet(pid)
		var pname := str(planet.get("name", str(pid).capitalize()))
		(entry["name"] as Label).text = pname
		var state := str(planet.get("difficulty", ""))
		var done := false
		if menu != null and menu.has_method("_planet_completed"):
			done = bool(menu._planet_completed(pid))
		if active:
			state = "ACTIVE"
		elif done:
			state = "STAMPED"
		(entry["state"] as Label).text = str(state).to_upper()
		(entry["state"] as Label).add_theme_color_override("font_color", T.A_AMBER if active else T.A_TEXT2)
		var sb := Kit.flat_box(T.A_SLATE if active else T.A_INK_SOLID, T.A_RADIUS_CARD, true, 4.0, 4.0)
		sb.border_color = T.A_AMBER if active else T.A_WHITE8
		sb.border_width_left = 2 if active else 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = T.A_SLATE_PLUS
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", Kit._focus_box(T.A_RADIUS_CARD, 3.0))
		b.set_meta("planet_id", pid)
		b.set_meta("active", active)
	# Campaign count.
	if lbl_campaign_count != null:
		var summary: Dictionary = ProgressionScript.campaign_summary()
		lbl_campaign_count.text = "%d of %d done" % [int(summary.get("completed", 0)), int(summary.get("total", 15))]
		lbl_campaign_count.add_theme_font_size_override("font_size", T.A_TYPE_DATA_C if compact else T.A_TYPE_DATA_W)
	apply_layout(get_parent_rect_size())

func get_parent_rect_size() -> Vector2:
	if menu != null and menu.is_inside_tree():
		return menu.get_viewport_rect().size
	return size if size.x > 10.0 else Vector2(1280, 720)

func apply_layout(vp: Vector2) -> void:
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	compact = vp.x <= 900.0 or vp.y <= 480.0
	var w: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
	var safe: Rect2 = SafeArea.for_viewport(vp)
	if top_bar != null:
		top_bar.position = Vector2(0, safe.position.y)
		top_bar.size = Vector2(vp.x, w)
		top_bar.configure(compact, "MISSION CONTROL", "Back", top_bar.chip_text)
	var margin: float = T.A_MARGIN_C if compact else T.A_MARGIN_W
	var top_h: float = w
	var gap: float = T.A_SPACE_3 if compact else T.A_SPACE_4
	var content_y: float = safe.position.y + top_h + (8.0 if compact else 16.0)
	var content_bottom: float = safe.end.y - (12.0 if compact else 24.0)
	var content_h: float = maxf(120.0, content_bottom - content_y)
	var left_w: float = 310.0 if compact else 430.0
	if compact and safe.size.x < 844.0:
		left_w = minf(310.0, safe.size.x * 0.34)
	elif not compact and safe.size.x < 1100.0:
		left_w = minf(430.0, safe.size.x * 0.36)
	var right_x: float = safe.position.x + margin + left_w + gap
	var right_w: float = maxf(220.0, safe.end.x - margin - right_x)
	# Earth limb: lower-right, kept behind cards.
	if earth_limb != null:
		var ew: float = minf(vp.x * 0.62, 768.0 if compact else 980.0)
		var eh: float = ew * 0.62
		earth_limb.position = Vector2(vp.x - ew, vp.y - eh * 0.72)
		earth_limb.size = Vector2(ew, eh)
	# Active card.
	if active_card != null:
		active_card.position = Vector2(safe.position.x + margin, content_y)
		active_card.size = Vector2(left_w, content_h)
		var pad: float = 16.0 if compact else 24.0
		var disc_px: float = 64.0 if compact else 96.0
		var label_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
		lbl_active_tag.add_theme_font_size_override("font_size", label_px)
		lbl_active_tag.position = Vector2(pad, pad - 4.0)
		lbl_active_tag.size = Vector2(left_w - pad * 2.0, 18.0)
		if earth_disc != null:
			earth_disc.set_badge_size(disc_px)
			earth_disc.position = Vector2(pad, pad + 20.0)
			earth_disc.size = Vector2(disc_px, disc_px)
		var title_y: float = pad + 20.0 + disc_px + (6.0 if compact else 10.0)
		var title_px: int = T.A_TYPE_TITLE_C if compact else T.A_TYPE_TITLE_W
		lbl_mission_title.add_theme_font_size_override("font_size", title_px)
		lbl_mission_title.position = Vector2(pad, title_y)
		lbl_mission_title.size = Vector2(left_w - pad * 2.0, title_px + 10.0)
		var step_y: float = title_y + title_px + (8.0 if compact else 12.0)
		var step_px: int = T.A_TYPE_BODY_C if compact else T.A_TYPE_BODY_W
		lbl_step.add_theme_font_size_override("font_size", step_px)
		lbl_step.position = Vector2(pad, step_y)
		lbl_step.size = Vector2(left_w - pad * 2.0, step_px + 8.0)
		var bar_y: float = step_y + step_px + (10.0 if compact else 14.0)
		if bar_bg != null:
			bar_bg.position = Vector2(pad, bar_y)
			bar_bg.size = Vector2(left_w - pad * 2.0, 4.0)
		if bar_fill != null and bar_bg != null:
			bar_fill.position = Vector2.ZERO
			bar_fill.size = Vector2(bar_bg.size.x * 0.25, 4.0)
		if lbl_status != null:
			var stat_px: int = 10 if compact else 11
			lbl_status.add_theme_font_size_override("font_size", stat_px)
			lbl_status.position = Vector2(pad, bar_y + 10.0)
			lbl_status.size = Vector2(left_w - pad * 2.0, stat_px + 8.0)
		var btn_h: float = T.A_CONTROL_MIN if compact else 56.0
		var btn_y: float = content_h - pad - btn_h
		# Keep an 8 px+ clear gap between BRIEF and the primary FLY target.
		var gap_b: float = maxf(T.A_SPACE_2, 24.0)
		var brief_w: float = (92.0 if compact else 132.0)
		if btn_fly != null:
			btn_fly.position = Vector2(safe.position.x + margin + pad, btn_y)
			btn_fly.size = Vector2(left_w - pad * 2.0 - brief_w - gap_b, btn_h)
			btn_fly.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
		if btn_brief != null:
			btn_brief.position = Vector2(safe.position.x + margin + pad + left_w - pad * 2.0 - brief_w, btn_y)
			btn_brief.size = Vector2(brief_w, btn_h)
			btn_brief.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
	# Worlds panel.
	var campaign_h: float = 56.0 if compact else 68.0
	var panel_gap: float = T.A_SPACE_2 if compact else T.A_SPACE_3
	var worlds_h: float = maxf(118.0, content_h - campaign_h - panel_gap)
	if worlds_panel != null:
		worlds_panel.position = Vector2(right_x, content_y)
		worlds_panel.size = Vector2(right_w, worlds_h)
		var padw: float = 14.0 if compact else 24.0
		var wlabel_px: int = T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W
		lbl_worlds.add_theme_font_size_override("font_size", wlabel_px)
		lbl_worlds.position = Vector2(padw, padw - 4.0)
		lbl_worlds.size = Vector2(right_w - padw * 2.0, 18.0)
		var tile_gap: float = T.A_SPACE_2 if compact else T.A_SPACE_3
		var inner_w: float = right_w - padw * 2.0
		var tile_w: float = maxf(62.0, (inner_w - tile_gap * float(WORLD_COLS - 1)) / float(WORLD_COLS))
		var tile_y: float = 0.0
		var avail_h: float = maxf(76.0, worlds_h - padw - 22.0)
		var disc: float = 44.0 if compact else 56.0
		var tile_h: float = clampf(avail_h, 76.0, disc + 44.0)
		var rows_n: int = int(ceil(float(WORLD_IDS.size()) / float(WORLD_COLS)))
		if world_scroll != null:
			world_scroll.position = Vector2(padw, padw + 18.0)
			world_scroll.size = Vector2(inner_w, avail_h)
		if world_strip != null:
			world_strip.custom_minimum_size = Vector2(inner_w, float(rows_n) * tile_h + float(maxi(0, rows_n - 1)) * tile_gap)
			world_strip.size = world_strip.custom_minimum_size
		for i in WORLD_IDS.size():
			var pid := str(WORLD_IDS[i])
			var entry: Dictionary = world_buttons.get(pid, {})
			if entry.is_empty():
				continue
			var b := entry["button"] as Button
			var col: int = i % WORLD_COLS
			var row: int = int(i / WORLD_COLS)
			var tx: float = float(col) * (tile_w + tile_gap)
			var ty: float = float(row) * (tile_h + tile_gap)
			b.position = Vector2(tx, ty)
			b.size = Vector2(tile_w, tile_h)
			b.custom_minimum_size = Vector2(tile_w, 44.0)
			var badge = entry["badge"]
			badge.set_badge_size(disc)
			badge.position = Vector2((tile_w - disc) * 0.5, 2.0)
			badge.size = Vector2(disc, disc)
			var name_lbl := entry["name"] as Label
			var body_px: int = 10 if compact else 11
			name_lbl.add_theme_font_size_override("font_size", body_px)
			name_lbl.position = Vector2(2.0, badge.position.y + disc + 1.0)
			name_lbl.size = Vector2(tile_w - 4.0, body_px + 7.0)
			var state_lbl := entry["state"] as Label
			var st_px: int = 10
			state_lbl.add_theme_font_size_override("font_size", st_px)
			state_lbl.position = Vector2(2.0, name_lbl.position.y + body_px + 7.0)
			state_lbl.size = Vector2(tile_w - 4.0, st_px + 6.0)
	# Campaign row.
	if campaign_panel != null:
		campaign_panel.position = Vector2(right_x, content_y + worlds_h + panel_gap)
		campaign_panel.size = Vector2(right_w, campaign_h)
		# Round 39 defect 2: three clear slots (tag | count | button) with 12 px
		# gutters. The count is right-aligned in its own slot, so no item can
		# touch or share pixels with its neighbour.
		var pc: float = 10.0 if compact else 16.0
		var gutter: float = 12.0
		var tag_px: int = maxi(10, T.A_TYPE_LABEL_C if compact else T.A_TYPE_LABEL_W)
		var count_px: int = 10 if compact else T.A_TYPE_DATA_W
		var bw: float = 96.0 if compact else 156.0
		lbl_campaign_tag.add_theme_font_size_override("font_size", tag_px)
		lbl_campaign_count.add_theme_font_size_override("font_size", count_px)
		count_px = 13 if compact else 14
		lbl_campaign_count.add_theme_font_size_override("font_size", count_px)
		var tag_f: Font = lbl_campaign_tag.get_theme_font("font")
		var tag_tw: float = tag_f.get_string_size(lbl_campaign_tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_px).x if tag_f != null else 64.0
		var tag_w: float = clampf(tag_tw + 2.0, 56.0, 110.0 if compact else 140.0)
		var tag_x: float = pc
		var count_x: float = tag_x + tag_w + gutter
		var btn_x: float = right_w - pc - bw
		var count_w: float = maxf(40.0, btn_x - gutter - count_x)
		lbl_campaign_tag.position = Vector2(tag_x, 0.0)
		lbl_campaign_tag.size = Vector2(tag_w, campaign_h)
		lbl_campaign_count.position = Vector2(count_x, 0.0)
		lbl_campaign_count.size = Vector2(count_w, campaign_h)
		if btn_campaign != null:
			btn_campaign.position = Vector2(btn_x, (campaign_h - T.A_CONTROL_MIN) * 0.5)
			btn_campaign.size = Vector2(bw, T.A_CONTROL_MIN)
			btn_campaign.custom_minimum_size = Vector2(44.0, T.A_CONTROL_MIN)
	_layout_done = true
	queue_redraw()

## Round 39: measured campaign strip slots and text ink for the no-overlap test.
func campaign_strip_rects() -> Dictionary:
	if campaign_panel == null or lbl_campaign_tag == null or lbl_campaign_count == null or btn_campaign == null:
		return {}
	var tag_r: Rect2 = lbl_campaign_tag.get_global_rect()
	var count_r: Rect2 = lbl_campaign_count.get_global_rect()
	var btn_r: Rect2 = btn_campaign.get_global_rect()
	var tf: Font = lbl_campaign_tag.get_theme_font("font")
	var tpx: int = lbl_campaign_tag.get_theme_font_size("font_size")
	var cf: Font = lbl_campaign_count.get_theme_font("font")
	var cpx: int = lbl_campaign_count.get_theme_font_size("font_size")
	var bf: Font = btn_campaign.get_theme_font("font")
	var bpx: int = btn_campaign.get_theme_font_size("font_size")
	var tag_tw: float = tf.get_string_size(lbl_campaign_tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx).x if tf != null else 0.0
	var count_tw: float = cf.get_string_size(lbl_campaign_count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cpx).x if cf != null else 0.0
	var btn_tw: float = bf.get_string_size(btn_campaign.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bpx).x if bf != null else 0.0
	var tag_cy: float = tag_r.position.y + tag_r.size.y * 0.5
	var count_cy: float = count_r.position.y + count_r.size.y * 0.5
	var btn_cy: float = btn_r.position.y + btn_r.size.y * 0.5
	var tag_ink := Rect2(tag_r.position.x, tag_cy - 8.0, tag_tw, 16.0)
	var count_ink := Rect2(count_r.position.x + count_r.size.x - count_tw, count_cy - 8.0, count_tw, 16.0)
	var btn_ink := Rect2(btn_r.position.x + (btn_r.size.x - btn_tw) * 0.5, btn_cy - 8.0, btn_tw, 16.0)
	return {
		"panel": campaign_panel.get_global_rect(),
		"tag": tag_r, "count": count_r, "button": btn_r,
		"tag_ink": tag_ink, "count_ink": count_ink, "button_ink": btn_ink,
		"gap_tag_count_px": count_ink.position.x - tag_ink.end.x,
		"gap_count_button_px": btn_r.position.x - count_ink.end.x,
	}

func visible_controls() -> Array:
	var out: Array = []
	for n in [btn_fly, btn_brief, btn_campaign]:
		if n != null and is_instance_valid(n) and n.is_visible_in_tree():
			out.append(n)
	for pid in WORLD_IDS:
		var e: Dictionary = world_buttons.get(pid, {})
		if not e.is_empty() and (e["button"] as Button).is_visible_in_tree():
			out.append(e["button"])
	if top_bar != null:
		if top_bar.btn_back != null and top_bar.btn_back.is_visible_in_tree():
			out.append(top_bar.btn_back)
		if top_bar.btn_help != null and top_bar.btn_help.is_visible_in_tree():
			out.append(top_bar.btn_help)
	return out
