extends RefCounted
## Round 13 "First Light — Instrument Grade" hub screens: builds the shared-kit
## layers on Title, Mission Control, Campaign and Results while keeping the
## existing MenuController nodes and flows. Tokens come only from UITokens.
## Run: Godot --headless --path . --script tests/round13_ui_kit_checks.gd

const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const PlanetPortraitBadgeScript = preload("res://scripts/planet_portrait_badge.gd")

const VERSION_LABEL := "v0.3.0"

var menu = null
var tier: int = -1
var reduced: bool = false
var title: Dictionary = {}
var mc: Dictionary = {}
var camp: Dictionary = {}
var res: Dictionary = {}
var step_index_open: bool = false
var _next_sweep_played: bool = false
var _resume_prev_visible: bool = false
var _hover_rims: Array = []
var _diagrams: Array = []
var _sparklines: Array = []
var _panels: Array = []
var _chips: Array = []
var _diamonds: Array = []
var _pucks: Array = []

func _init(menu_ref) -> void:
	menu = menu_ref
	tier = int(QualityTier.current_tier)

func refresh_flags() -> void:
	reduced = UITokens.is_reduced_motion()
	var flags := UITokens.tier_flags(tier)
	for rim in _hover_rims:
		if is_instance_valid(rim):
			rim.set_tier(tier)
			rim.visible = bool(flags.get("hover_rim", false))
	for d in _diagrams:
		if is_instance_valid(d):
			var animate: bool = bool(d.get_meta("hero_anim", false))
			d.set_animated(animate)
	for s in _sparklines:
		if is_instance_valid(s):
			var need := str(s.get_meta("spark_kind", "alt"))
			var show: bool = bool(flags.get("sparkline", false))
			if need == "speed":
				show = show and tier == QualityTier.Tier.HIGH
			s.visible = show
	for p in _panels:
		if is_instance_valid(p):
			if p.has_method("set_tier"):
				p.set_tier(tier)
			if p.has_method("refresh_tier"):
				p.refresh_tier(tier)
	for ch in _chips:
		if is_instance_valid(ch):
			ch.queue_redraw()
	for dd in _diamonds:
		if is_instance_valid(dd):
			if dd.has_method("set_tier"):
				dd.set_tier(tier)
			else:
				dd.queue_redraw()
	for pk in _pucks:
		if is_instance_valid(pk):
			pk.queue_redraw()

func apply_tier(new_tier: int) -> void:
	tier = int(new_tier)
	refresh_flags()
	if not title.is_empty():
		refresh_title()
	if not mc.is_empty():
		refresh_mission_control()
	if not camp.is_empty():
		refresh_campaign()
	if not res.is_empty():
		refresh_results_last()

# ============================================================ TITLE

func build_title() -> void:
	if menu == null:
		return
	var screen := menu.get_node_or_null("TitleScreen") as Control
	var vbox := menu.get_node_or_null("TitleScreen/Panel/VBox") as VBoxContainer
	if screen == null or vbox == null:
		return
	for p in ["Eyebrow", "Title", "Subtitle", "LblActiveMission", "LblActivePlanet", "LblMissionInfo", "LblRocketInfo", "LblProgress", "Brief"]:
		var n := vbox.get_node_or_null(p) as Control
		if n != null:
			n.visible = false
	if menu.mission_cards != null:
		menu.mission_cards.visible = false
	# Lockup: emblem + wordmark + subtitle + solar rule.
	var lockup := TitleLockup.new()
	lockup.name = "R13TitleLockup"
	lockup.custom_minimum_size = Vector2(0, 112)
	vbox.add_child(lockup)
	vbox.move_child(lockup, 0)
	title["lockup"] = lockup
	# Continue card art over the primary button.
	if menu.btn_launch != null:
		_style_primary_card(menu.btn_launch, 96.0)
		menu.btn_launch.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		menu.btn_launch.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
		menu.btn_launch.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
		var art := ContinueCardArt.new()
		art.name = "R13ContinueArt"
		art.menu_ref = menu
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		menu.btn_launch.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		title["continue_art"] = art
		var rim := KitHoverRim.new()
		rim.name = "R13ContinueRim"
		menu.btn_launch.add_child(rim)
		rim.bind(menu.btn_launch)
		_hover_rims.append(rim)
	# Resume card becomes the primary card when a saved flight exists.
	if menu._resume_btn_title != null:
		_style_resume_card(menu._resume_btn_title)
		var rart := ResumeCardArt.new()
		rart.name = "R13ResumeArt"
		rart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		menu._resume_btn_title.add_child(rart)
		rart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		title["resume_art"] = rart
		var rrim := KitHoverRim.new()
		rrim.name = "R13ResumeRim"
		menu._resume_btn_title.add_child(rrim)
		rrim.bind(menu._resume_btn_title)
		_hover_rims.append(rrim)
	# Secondary rows: icon + label + chevron, HoverRim on pointer (High only).
	var rows := [
		[menu.btn_new, "play"],
		[menu.btn_campaign_title, "orbit"],
		[menu.btn_mission_control_title, "planet"],
		[menu.btn_rocket_builder_title, "rocket"],
		[menu.btn_controls_title, "help"],
	]
	for item in rows:
		_style_row_button(item[0], str(item[1]))
	# Secondary row 2: Tech Tree, Free Flight, Settings.
	var row1 := vbox.get_node_or_null("SecondaryRow") as HBoxContainer
	if row1 != null and vbox.get_node_or_null("SecondaryRow2") == null:
		var row2 := HBoxContainer.new()
		row2.name = "SecondaryRow2"
		row2.add_theme_constant_override("separation", 6)
		vbox.add_child(row2)
		vbox.move_child(row2, row1.get_index() + 1)
		var mk := func(node_name: String, label: String, glyph: String) -> Button:
			var b := Button.new()
			b.name = node_name
			b.text = label
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row2.add_child(b)
			_style_row_button(b, glyph)
			return b
		var b_tree := mk.call("BtnTechTreeTitle", "TECH TREE", "symmetry") as Button
		var b_free := mk.call("BtnFreeFlightTitle", "FREE FLIGHT", "rocket") as Button
		var b_set := mk.call("BtnSettingsTitle", "SETTINGS", "settings") as Button
		b_tree.pressed.connect(func() -> void: menu._play_ui("ui.tap"); menu._open_tech_tree())
		b_free.pressed.connect(func() -> void: menu._play_ui("ui.tap"); menu._open_mission_control())
		b_set.pressed.connect(func() -> void: menu._on_settings_pressed())
		title["row2"] = row2
		title["btn_tree"] = b_tree
		title["btn_free"] = b_free
		title["btn_settings"] = b_set
		# Desktop third row: Builder + Controls (compact folds them into row 1).
		var row3 := HBoxContainer.new()
		row3.name = "SecondaryRow3"
		row3.add_theme_constant_override("separation", 6)
		vbox.add_child(row3)
		vbox.move_child(row3, row1.get_index() + 2)
		title["row1"] = row1
		title["row3"] = row3
		for bmove in [menu.btn_rocket_builder_title, menu.btn_controls_title]:
			if bmove != null and bmove.get_parent() != null:
				bmove.get_parent().remove_child(bmove)
				row3.add_child(bmove)
	# Telemetry strip (compact at phone) + 40 px XP BarGauge + status line.
	var strip := KitTelemetryStrip.new([], false)
	strip.name = "R13TitleTelemetry"
	vbox.add_child(strip)
	title["strip"] = strip
	var xpbar := KitBarGauge.new(0.0, UITokens.SOLAR, "")
	xpbar.name = "R13TitleXPBar"
	xpbar.show_value = false
	xpbar.custom_minimum_size = Vector2(40.0, 8.0)
	xpbar.size = Vector2(40.0, 8.0)
	xpbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(xpbar)
	title["xpbar"] = xpbar
	var status := StatusLine.new()
	status.name = "R13TitleStatus"
	status.custom_minimum_size = Vector2(0, 20)
	vbox.add_child(status)
	title["status"] = status
	refresh_title()

func _style_primary_card(btn: Button, min_height: float) -> void:
	if btn == null:
		return
	btn.set_meta("primary", true)
	var normal := UITokens.box(UITokens.SOLAR, UITokens.SOLAR_BRIGHT, UITokens.RADIUS_CHIP, 1, 14.0)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_color = Color(0, 0, 0, UITokens.SHADOW_REST_ALPHA)
	normal.shadow_offset = Vector2(0, 4)
	normal.shadow_size = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = UITokens.SOLAR_BRIGHT
	hover.border_color = UITokens.IVORY
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = UITokens.SOLAR.darkened(0.12)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = UITokens.SOLAR_BRIGHT
	focus.set_border_width_all(2)
	focus.shadow_size = 0
	focus.expand_margin_left = -UITokens.FOCUS_OFFSET
	focus.expand_margin_right = -UITokens.FOCUS_OFFSET
	focus.expand_margin_top = -UITokens.FOCUS_OFFSET
	focus.expand_margin_bottom = -UITokens.FOCUS_OFFSET
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = UITokens.PANEL_RAISED
	disabled.border_color = UITokens.HAIRLINE
	disabled.shadow_size = 0
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_font_override("font", UITokens.mono_font(UITokens.WEIGHT_SEMIBOLD))
	btn.add_theme_font_size_override("font_size", UITokens.TYPE_VALUE)
	btn.add_theme_color_override("font_color", UITokens.BG_DEEP)
	btn.add_theme_color_override("font_hover_color", UITokens.BG_DEEP)
	btn.add_theme_color_override("font_pressed_color", UITokens.BG_DEEP)
	btn.custom_minimum_size = Vector2(btn.custom_minimum_size.x, min_height)

func _style_resume_card(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := UITokens.box(UITokens.PANEL_RAISED.lerp(UITokens.SOLAR_TINT, 0.4), UITokens.SOLAR, int(UITokens.RADIUS_CHIP), int(UITokens.STROKE_SELECTED), 12.0)
	normal.content_margin_left = 32.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_color = Color(0, 0, 0, UITokens.SHADOW_REST_ALPHA)
	normal.shadow_offset = UITokens.SHADOW_REST_OFFSET
	normal.shadow_size = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UITokens.SOLAR_BRIGHT
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = UITokens.PANEL_INSET
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", UITokens.mono_font(UITokens.WEIGHT_MEDIUM))
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", UITokens.IVORY)
	btn.add_theme_color_override("font_hover_color", UITokens.IVORY)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(btn.custom_minimum_size.x, UITokens.TOUCH_MIN)

func _style_row_button(btn: Button, glyph: String) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := UITokens.box(UITokens.PANEL_RAISED, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), int(UITokens.STROKE), 0.0)
	normal.content_margin_left = 34.0
	normal.content_margin_right = 22.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UITokens.STROKE_STRONG
	hover.bg_color = UITokens.PANEL_RAISED.lightened(0.04)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_color = UITokens.SOLAR
	pressed.bg_color = UITokens.PANEL_INSET
	var focus := normal.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = UITokens.SOLAR
	focus.set_border_width_all(2)
	focus.expand_margin_left = -UITokens.FOCUS_OFFSET
	focus.expand_margin_right = -UITokens.FOCUS_OFFSET
	focus.expand_margin_top = -UITokens.FOCUS_OFFSET
	focus.expand_margin_bottom = -UITokens.FOCUS_OFFSET
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_font_override("font", UITokens.body_font(UITokens.WEIGHT_SEMIBOLD))
	btn.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
	btn.add_theme_color_override("font_color", UITokens.SAND)
	btn.add_theme_color_override("font_hover_color", UITokens.IVORY)
	btn.add_theme_color_override("font_pressed_color", UITokens.SOLAR)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(88.0, UITokens.TOUCH_MIN)
	btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	btn.clip_text = true
	if btn.get_node_or_null("R13RowArt") == null:
		var art := RowArt.new(glyph)
		art.name = "R13RowArt"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if btn.get_node_or_null("R13RowRim") == null:
		var rim := KitHoverRim.new()
		rim.name = "R13RowRim"
		btn.add_child(rim)
		rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rim.bind(btn)
		_hover_rims.append(rim)

func refresh_title() -> void:
	if menu == null or title.is_empty():
		return
	var flags := UITokens.tier_flags(tier)
	var next_view := {}
	var nxt := ProgressionScript.next_step()
	if nxt is Dictionary and not (nxt as Dictionary).is_empty():
		next_view = ProgressionScript.step_view(int((nxt as Dictionary).get("step", 0)))
	var step_label := str(next_view.get("label", "S%02d" % int(next_view.get("step", 1))))
	var step_title := str(next_view.get("title", "Free Flight"))
	var next_mid := str(next_view.get("mission_id", ""))
	var planet_id := "earth"
	if next_mid != "":
		planet_id = str(MissionCatalogScript.get_mission(next_mid).get("planet_id", "earth"))
	var art = title.get("continue_art")
	if art != null and is_instance_valid(art):
		art.step_label = step_label
		art.step_title = step_title
		art.planet_id = planet_id
		art.tier = tier
		art.queue_redraw()
	var strip = title.get("strip")
	if strip != null and is_instance_valid(strip):
		var summary := ProgressionScript.campaign_summary()
		var completed := int(summary.get("completed", 0))
		var total := int(summary.get("total", CampaignLadderScript.total_steps()))
		var xp := int(summary.get("xp_total", 0))
		var best_dv := _design_total_dv()
		strip.set_cells([
			{"label": "Rank", "value": str(ProfileScript.get_rank())},
			{"label": "XP", "value": UITokens.format_int(xp), "unit": "xp", "ratio": clampf(float(xp) / float(XpRulesScript.total_step_xp()), 0.0, 1.0), "state": ""},
			{"label": "Ladder", "value": "%d/%d" % [completed, total]},
			{"label": "Best dv", "value": str(int(round(best_dv))), "unit": "m/s"},
		])
	var xpbar = title.get("xpbar")
	if xpbar != null and is_instance_valid(xpbar):
		var xpv := int(ProgressionScript.campaign_summary().get("xp_total", 0))
		xpbar.set_ratio(clampf(float(xpv) / 7500.0, 0.0, 1.0), true)
	var status = title.get("status")
	if status != null and is_instance_valid(status):
		status.tier_label = QualityTier.tier_label(tier).to_upper()
		status.version = VERSION_LABEL
		status.save_text = _save_state_text()
		status.saved = SaveStoreScript.has_flight() or FileAccess.file_exists("user://save.cfg")
		status.queue_redraw()
	var resume_visible: bool = menu._resume_btn_title != null and menu._resume_btn_title.visible
	if menu.btn_launch != null:
		menu.btn_launch.visible = not resume_visible
	if menu.mission_cards != null:
		menu.mission_cards.visible = false
	refresh_flags()

func _design_total_dv() -> float:
	if menu == null or not is_instance_valid(menu.game_manager):
		return 0.0
	var d = menu._current_design_safe()
	if d == null or not d.is_complete():
		return 0.0
	var ev: Dictionary = RocketMathScript.evaluate(d, RocketMathScript.world_index("earth"), RocketMathScript.PAYLOAD_DEFAULT)
	return float(ev.get("dv1_ideal", 0.0)) + float(ev.get("dv2_ideal", 0.0))

func _save_state_text() -> String:
	var slot: Dictionary = SaveStoreScript.get_flight_slot()
	if not slot.is_empty():
		var saved_at := float(slot.get("saved_at", 0.0))
		if saved_at > 0.0:
			var age := int(maxf(0.0, float(Time.get_unix_time_from_system()) - saved_at))
			if age <= 1:
				return "Saved now"
			if age < 3600:
				return "Saved %d s ago" % age
			return "Saved %d min ago" % int(age / 60)
		return "Saved"
	if FileAccess.file_exists("user://save.cfg"):
		return "Saved"
	return "Not saved yet"

func title_resume_became_visible() -> void:
	refresh_title()
	var vis: bool = menu != null and menu._resume_btn_title != null and menu._resume_btn_title.visible
	if vis and not _resume_prev_visible:
		var art = title.get("resume_art")
		if art != null and is_instance_valid(art):
			art.play_entry()
	_resume_prev_visible = vis

# ============================================================ MISSION CONTROL

func build_mission_control(mc_node: Control) -> void:
	if menu == null or mc_node == null:
		return
	mc["node"] = mc_node
	var root := mc_node.find_child("MainPanel", true, false) as PanelContainer
	if root != null:
		root.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1, UITokens.PAD_PANEL))
	var header := mc_node.find_child("Header", true, false) as HBoxContainer
	if header != null:
		var ring := KitRingGauge.new(72.0, UITokens.VIOLET)
		ring.name = "R13MCXPRing"
		ring.custom_minimum_size = Vector2(72.0, 88.0)
		ring.size = Vector2(72.0, 88.0)
		header.add_child(ring)
		var vchip := VersionChip.new()
		vchip.name = "R13MCVersion"
		header.add_child(vchip)
		var idx := header.get_child_count() - 2
		header.move_child(ring, idx)
		header.move_child(vchip, idx)
		mc["ring"] = ring
		mc["version"] = vchip
	var progress_lbl := mc_node.find_child("LblProgress", true, false) as Label
	if progress_lbl != null:
		progress_lbl.visible = false
	var help_btn := mc_node.find_child("BtnMissionControlHelp", true, false) as Button
	if help_btn != null:
		help_btn.custom_minimum_size = Vector2(UITokens.TOUCH_MIN, UITokens.TOUCH_MIN)
	var back_btn := mc_node.find_child("BtnMissionControlBack", true, false) as Button
	if back_btn != null:
		back_btn.custom_minimum_size = Vector2(120.0, UITokens.TOUCH_MIN)
	# Hero: ActiveMissionCard with PanelV2 background + kit content.
	var hero := mc_node.find_child("ActiveMissionCard", true, false) as PanelContainer
	if hero != null:
		hero.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var pv2 := KitPanelV2.new("next", true, "rest")
		pv2.name = "R13HeroPanelV2"
		hero.add_child(pv2)
		hero.move_child(pv2, 0)
		_panels.append(pv2)
		var active_vbox := hero.find_child("ActiveVBox", true, false) as VBoxContainer
		if active_vbox != null:
			for legacy_name in ["LblActiveTag", "LblActiveTarget", "LblActiveVehicle", "LblActiveBest", "LblActiveLocked"]:
				var ll := active_vbox.get_node_or_null(legacy_name) as Control
				if ll != null:
					ll.visible = false
			var top := HBoxContainer.new()
			top.name = "R13HeroTop"
			top.add_theme_constant_override("separation", 10)
			active_vbox.add_child(top)
			var badge := PlanetPortraitBadgeScript.new("earth", 40.0, false)
			badge.name = "R13HeroBadge"
			top.add_child(badge)
			var tv := VBoxContainer.new()
			tv.name = "R13HeroText"
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tv.add_theme_constant_override("separation", 2)
			top.add_child(tv)
			var lbl_step := Label.new()
			lbl_step.name = "LblR13HeroStep"
			UITokens.style_label(lbl_step, "micro", UITokens.SOLAR, UITokens.TRACKING_LABEL)
			tv.add_child(lbl_step)
			var lbl_title := Label.new()
			lbl_title.name = "LblR13HeroTitle"
			UITokens.style_label(lbl_title, "h2", UITokens.IVORY)
			tv.add_child(lbl_title)
			var lbl_learn := Label.new()
			lbl_learn.name = "LblR13HeroLearn"
			UITokens.style_label(lbl_learn, "body", UITokens.SAND)
			lbl_learn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl_learn.custom_minimum_size = Vector2(240.0, 0.0)
			tv.add_child(lbl_learn)
			var chip := KitStateChip.new("next", "Next")
			chip.name = "R13HeroChip"
			top.add_child(chip)
			_chips.append(chip)
			var mid_row := HBoxContainer.new()
			mid_row.name = "R13HeroMid"
			mid_row.add_theme_constant_override("separation", 10)
			active_vbox.add_child(mid_row)
			var strip := KitTelemetryStrip.new([], false)
			strip.name = "R13HeroStrip"
			strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid_row.add_child(strip)
			var diag := KitOrbitDiagram.new()
			diag.name = "R13HeroDiagram"
			diag.custom_minimum_size = Vector2(120.0, 72.0)
			diag.size = Vector2(120.0, 72.0)
			diag.set_meta("hero_anim", true)
			mid_row.add_child(diag)
			_diagrams.append(diag)
			mc["hero_badge"] = badge
			mc["hero_step"] = lbl_step
			mc["hero_title"] = lbl_title
			mc["hero_learn"] = lbl_learn
			mc["hero_chip"] = chip
			mc["hero_strip"] = strip
			mc["hero_diag"] = diag
	# Resume card (existing) restyled under hero.
	if menu._resume_btn_mc != null:
		_style_resume_card(menu._resume_btn_mc)
		var rart := ResumeCardArt.new()
		rart.name = "R13ResumeMCA"
		rart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		menu._resume_btn_mc.add_child(rart)
		rart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var rrim := KitHoverRim.new()
		rrim.name = "R13ResumeMCRim"
		menu._resume_btn_mc.add_child(rrim)
		rrim.bind(menu._resume_btn_mc)
		_hover_rims.append(rrim)
		mc["resume_art"] = rart
	var right := mc_node.find_child("RightColumn", true, false) as VBoxContainer
	var actions := mc_node.find_child("Actions", true, false) as HBoxContainer
	var active_vbox2 := mc_node.find_child("ActiveVBox", true, false) as VBoxContainer
	if actions != null and active_vbox2 != null:
		actions.get_parent().remove_child(actions)
		active_vbox2.add_child(actions)
		for b in [actions.get_node_or_null("BtnBuildRocket"), actions.get_node_or_null("BtnLaunchSelected")]:
			if b != null:
				(b as Button).custom_minimum_size = Vector2(88.0, UITokens.TOUCH_MIN)
		var btn_brief := Button.new()
		btn_brief.name = "BtnBriefMC"
		btn_brief.text = "BRIEF"
		btn_brief.focus_mode = Control.FOCUS_NONE
		btn_brief.custom_minimum_size = Vector2(88.0, UITokens.TOUCH_MIN)
		actions.add_child(btn_brief)
		_style_row_button(btn_brief, "info")
		_style_muted_secondary(btn_brief)
		btn_brief.pressed.connect(func() -> void: menu.show_help_article("campaign_ladder"))
	if right != null:
		# Campaign progress section header + 15 pips.
		var sec := KitSectionHeader.new("Campaign progress", "")
		sec.name = "R13MCSection"
		right.add_child(sec)
		_diamonds.append(sec)
		var pips := CampaignPips.new()
		pips.name = "R13MCPips"
		pips.custom_minimum_size = Vector2(0, 16)
		right.add_child(pips)
		mc["section"] = sec
		mc["pips"] = pips
		# Hub grid: 4 PanelV2-style cards.
		var grid := GridContainer.new()
		grid.name = "R13HubGrid"
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		right.add_child(grid)
		right.move_child(grid, pips.get_index() + 1)
		mc["hub_grid"] = grid
		var specs := [
			["BtnCampaignMC", "CAMPAIGN", "orbit", "campaign"],
			["BtnTechTreeMC", "TREE", "symmetry", "tech"],
			["BtnInterplanetary", "FLEET", "planet", "interplanetary"],
			["BtnFreeFlightMC", "FREE FLIGHT", "rocket", "free"],
		]
		# Reparent existing three action buttons; create Free Flight.
		for spec in specs:
			var bname := str(spec[0])
			var b := mc_node.find_child(bname, true, false) as Button
			if b == null and bname == "BtnFreeFlightMC":
				b = Button.new()
				b.name = "BtnFreeFlightMC"
				b.text = "FREE FLIGHT"
				b.focus_mode = Control.FOCUS_NONE
				b.pressed.connect(func() -> void: menu._play_ui("ui.tap"); menu._on_planet_pressed("earth"))
				right.add_child(b)
			if b == null:
				continue
			if b.get_parent() != null:
				b.get_parent().remove_child(b)
			grid.add_child(b)
			b.text = str(spec[1])
			_style_hub_card(b, str(spec[2]))
			var art := HubCardArt.new(str(spec[2]), str(spec[3]))
			art.name = "R13HubArt"
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(art)
			art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var rim := KitHoverRim.new()
			rim.name = "R13HubRim"
			b.add_child(rim)
			rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			rim.bind(b)
			_hover_rims.append(rim)
			mc["hub_" + str(spec[3])] = art
		# Hide the legacy rocket compatibility card (text kept for tests).
		var rocket_panel := mc_node.find_child("RocketPanel", true, false) as Control
		if rocket_panel != null:
			rocket_panel.visible = false
		var missions_panel := mc_node.find_child("MissionsPanel", true, false) as Control
		if missions_panel != null:
			missions_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Left: world strip (9 badges in a scroll row).
	var map_panel := mc_node.find_child("MapPanel", true, false) as PanelContainer
	if map_panel != null:
		map_panel.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1, 10.0))
		var grid := mc_node.find_child("PlanetGrid", true, false) as GridContainer
		if grid != null and grid.get_parent() != null:
			var parent := grid.get_parent()
			var scroll := ScrollContainer.new()
			scroll.name = "WorldStripScroll"
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.custom_minimum_size = Vector2(0, 96)
			var idx := grid.get_index()
			parent.remove_child(grid)
			parent.add_child(scroll)
			parent.move_child(scroll, idx)
			scroll.add_child(grid)
			grid.columns = 9
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 0)
			for pid in menu._planet_buttons.keys():
				var pb: Button = menu._planet_buttons[pid]
				if pb == null:
					continue
				pb.custom_minimum_size = Vector2(88.0, 88.0)
				pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				var badge := PlanetPortraitBadgeScript.new(str(pid), 32.0, false)
				badge.name = "R13WorldBadge"
				pb.add_child(badge)
				badge.position = Vector2(28.0, 6.0)
				badge.size = Vector2(32.0, 32.0)
				mc["world_badge_" + str(pid)] = badge
	var detail_panel := mc_node.find_child("PlanetDetailPanel", true, false) as PanelContainer
	if detail_panel != null:
		detail_panel.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1, 10.0))
	refresh_mission_control()

func _style_muted_secondary(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := UITokens.box(UITokens.PANEL_RAISED, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1, 8.0)
	normal.content_margin_left = 30.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UITokens.STROKE_STRONG
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", UITokens.body_font(UITokens.WEIGHT_SEMIBOLD))
	btn.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
	btn.add_theme_color_override("font_color", UITokens.SAND)
	btn.add_theme_color_override("font_hover_color", UITokens.IVORY)
	if btn.get_node_or_null("R13RowArt") == null:
		var art := RowArt.new("info")
		art.name = "R13RowArt"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.show_chevron = false
		btn.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _style_hub_card(btn: Button, glyph: String) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := UITokens.box(UITokens.PANEL_RAISED, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1, 0.0)
	normal.content_margin_left = 60.0
	normal.content_margin_right = 22.0
	normal.content_margin_top = 16.0
	normal.content_margin_bottom = 28.0
	normal.shadow_color = Color(0, 0, 0, UITokens.SHADOW_REST_ALPHA)
	normal.shadow_offset = Vector2(0, 3)
	normal.shadow_size = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UITokens.STROKE_STRONG
	hover.bg_color = UITokens.PANEL_RAISED.lightened(0.04)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_color = UITokens.SOLAR
	pressed.bg_color = UITokens.PANEL_INSET
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_override("font", UITokens.body_font(UITokens.WEIGHT_SEMIBOLD))
	btn.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
	btn.add_theme_color_override("font_color", UITokens.IVORY)
	btn.add_theme_color_override("font_hover_color", UITokens.IVORY)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(88.0, UITokens.TOUCH_MIN)

func refresh_mission_control() -> void:
	if menu == null or mc.is_empty():
		return
	var ring = mc.get("ring")
	var summary := ProgressionScript.campaign_summary()
	var xp_total := int(summary.get("xp_total", 0))
	if ring != null and is_instance_valid(ring):
		ring.max_value = 3000.0
		# Keep the unit as the caption only; inline "XP" made 4 digits spill out of the ring.
		ring.unit = ""
		ring.caption = "XP"
		ring.accent = UITokens.VIOLET
		var rr := clampf(float(xp_total) / 3000.0, 0.0, 1.0)
		if not bool(UITokens.tier_flags(tier).get("value_roll", false)) or reduced:
			ring.value = float(xp_total)
			ring.display_ratio = rr
		else:
			ring.set_value(float(xp_total))
		ring.queue_redraw()
	var vchip = mc.get("version")
	if vchip != null and is_instance_valid(vchip):
		vchip.queue_redraw()
	var title_lbl := mc["node"].find_child("LblTitle", true, false) as Label
	if title_lbl != null:
		title_lbl.text = str(ProfileScript.get_rank()).to_upper()
		var mc_vp: Vector2 = menu.get_viewport_rect().size if menu.is_inside_tree() else Vector2(1280, 720)
		var mc_compact: bool = mc_vp.x <= 900.0 or mc_vp.y <= 480.0
		UITokens.style_label(title_lbl, "h2" if mc_compact else "h1", UITokens.IVORY)
	var mid := str(menu._mc_selected_mission_id)
	var mission := MissionCatalogScript.get_mission(mid)
	var planet_id := str(mission.get("planet_id", menu._mc_planet_id))
	var planet := PlanetCatalogScript.get_planet(planet_id)
	var step_num := CampaignLadderScript.step_number_for_mission(mid)
	var view := ProgressionScript.step_view(step_num) if step_num > 0 else {}
	var label := str(view.get("label", "S%02d" % maxi(1, step_num)))
	var hero_title := str(view.get("title", mission.get("name", mid)))
	var learn := str(view.get("learn", ""))
	if learn == "":
		var nxt := ProgressionScript.next_step()
		var nv := ProgressionScript.step_view(int((nxt as Dictionary).get("step", 0))) if nxt is Dictionary and not (nxt as Dictionary).is_empty() else {}
		label = str(nv.get("label", label))
		hero_title = str(nv.get("title", hero_title))
		learn = str(nv.get("learn", learn))
	var badge = mc.get("hero_badge")
	if badge != null and is_instance_valid(badge):
		badge.set_planet(planet_id)
	var step_lbl = mc.get("hero_step")
	if step_lbl != null and is_instance_valid(step_lbl):
		step_lbl.text = ("NEXT MISSION · %s" % label) if step_num <= 0 else ("STEP %d · %s" % [step_num, label])
	var title_lbl_h = mc.get("hero_title")
	if title_lbl_h != null and is_instance_valid(title_lbl_h):
		title_lbl_h.text = "%s" % str(mission.get("name", hero_title))
	var learn_lbl = mc.get("hero_learn")
	if learn_lbl != null and is_instance_valid(learn_lbl):
		learn_lbl.text = learn if learn != "" else "Free Flight across nine worlds."
	var lock: Dictionary = menu._mission_lock_info(mission)
	var chip = mc.get("hero_chip")
	if chip != null and is_instance_valid(chip):
		var locked := bool(lock.get("locked", false))
		chip.set_state("locked" if locked else "next", "Locked" if locked else "Next")
	var strip = mc.get("hero_strip")
	if strip != null and is_instance_valid(strip):
		var design = menu._current_design_safe()
		var wi: int = RocketMathScript.world_index(planet_id)
		if wi < 0:
			wi = 2
		var dv_done := 0.0
		if design != null and design.is_complete():
			var ev: Dictionary = RocketMathScript.evaluate(design, wi, RocketMathScript.PAYLOAD_DEFAULT)
			dv_done = float(ev.get("orbit_required", 0.0))
			if dv_done <= 0.0:
				dv_done = float(ev.get("dv2_ideal", 0.0))
		var rec_twr := float(planet.get("recommended_twr", 1.2))
		var mdef: Dictionary = MissionDefsScript.get_def(mid)
		var limit_s := float(mdef.get("time_limit_s", mission.get("recovery_timeout", 0.0)))
		strip.set_cells([
			{"label": "Delta-v needed", "value": str(int(round(dv_done))) if dv_done > 0.0 else "--", "unit": "m/s", "state": ""},
			{"label": "TWR needed", "value": "%.2f" % rec_twr, "unit": "min"},
			{"label": "Time", "value": UITokens.format_clock(limit_s) if limit_s > 0.0 else "--", "unit": ""},
		])
	var diag = mc.get("hero_diag")
	if diag != null and is_instance_valid(diag):
		var accent: Color = planet.get("accent", UITokens.ICE)
		diag.set_colors(accent, UITokens.ICE, UITokens.SOLAR)
	var pips = mc.get("pips")
	if pips != null and is_instance_valid(pips):
		pips.set_states(_ladder_pip_states())
		pips.queue_redraw()
	var sec = mc.get("section")
	if sec != null and is_instance_valid(sec):
		sec.set_text("Campaign progress", "%d / %d" % [int(summary.get("completed", 0)), int(summary.get("total", CampaignLadderScript.total_steps()))])
	var hub_campaign = mc.get("hub_campaign")
	if hub_campaign != null and is_instance_valid(hub_campaign):
		hub_campaign.status_text = "%d / %d done" % [int(summary.get("completed", 0)), int(summary.get("total", CampaignLadderScript.total_steps()))]
		hub_campaign.queue_redraw()
	var hub_tech = mc.get("hub_tech")
	if hub_tech != null and is_instance_valid(hub_tech):
		hub_tech.status_text = "%d nodes available" % _nodes_available()
		hub_tech.queue_redraw()
	var hub_inter = mc.get("hub_interplanetary")
	if hub_inter != null and is_instance_valid(hub_inter):
		hub_inter.status_text = "M01 free" if not Entitlements.is_full_unlocked() else "12 missions"
		hub_inter.queue_redraw()
	var hub_free = mc.get("hub_free")
	if hub_free != null and is_instance_valid(hub_free):
		hub_free.status_text = "%d worlds" % PlanetCatalogScript.get_ids().size()
		hub_free.queue_redraw()
	for pid in menu._planet_buttons.keys():
		var bdg = mc.get("world_badge_" + str(pid))
		if bdg != null and is_instance_valid(bdg):
			bdg.set_ring(str(pid) == menu._mc_planet_id)
			bdg.set_planet(str(pid))
		var pbtn: Button = menu._planet_buttons[pid]
		if pbtn != null:
			for sname in ["normal", "hover", "pressed"]:
				var sb := pbtn.get_theme_stylebox(sname)
				if sb is StyleBoxFlat:
					var dup := sb.duplicate() as StyleBoxFlat
					dup.content_margin_top = 42.0
					dup.content_margin_bottom = 6.0
					dup.content_margin_left = 4.0
					dup.content_margin_right = 4.0
					pbtn.add_theme_stylebox_override(sname, dup)
	refresh_flags()

func _nodes_available() -> int:
	var out := 0
	for nid in XpRulesScript.all_node_ids():
		if str(ProgressionScript.node_state(str(nid))) == "can_unlock":
			out += 1
	return out

func _ladder_pip_states() -> Array:
	var out: Array = []
	for raw in ProgressionScript.campaign_steps():
		var st := str((raw as Dictionary).get("state", "locked"))
		out.append(UITokens.step_state_to_accent(st))
	return out

# ============================================================ CAMPAIGN

func build_campaign(cv: Control) -> void:
	if menu == null or cv == null:
		return
	camp["node"] = cv
	var header := cv.find_child("CampaignHeader", true, false) as HBoxContainer
	var root := cv.find_child("CampaignRoot", true, false) as VBoxContainer
	var panel := cv.find_child("CampaignPanel", true, false) as PanelContainer
	if panel != null:
		panel.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1, UITokens.PAD_PANEL))
	var hint := cv.find_child("LblCampaignHint", true, false) as Label
	if hint != null:
		hint.visible = false
		hint.text = ""
	var summary_lbl := cv.find_child("LblCampaignSummary", true, false) as Control
	if summary_lbl != null:
		summary_lbl.visible = false
	var title_lbl_c := cv.find_child("LblCampaignTitle", true, false) as Control
	if title_lbl_c != null:
		title_lbl_c.visible = false
	if header != null:
		if header.get_node_or_null("CampaignHeaderSpacer") == null:
			var spacer := Control.new()
			spacer.name = "CampaignHeaderSpacer"
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			header.add_child(spacer)
			header.move_child(spacer, 0)
		for bname in ["BtnCampaignHelp", "BtnCampaignBack"]:
			var b := header.find_child(bname, true, false) as Button
			if b != null:
				b.custom_minimum_size = Vector2(maxf(b.custom_minimum_size.x, 88.0), UITokens.TOUCH_MIN)
		var idx_btn := Button.new()
		idx_btn.name = "BtnStepIndex"
		idx_btn.text = "STEP INDEX"
		idx_btn.focus_mode = Control.FOCUS_NONE
		idx_btn.custom_minimum_size = Vector2(120.0, UITokens.TOUCH_MIN)
		header.add_child(idx_btn)
		header.move_child(idx_btn, header.get_child_count() - 3)
		_style_muted_secondary(idx_btn)
		idx_btn.pressed.connect(toggle_step_index)
		camp["step_index_btn"] = idx_btn
	if root != null:
		var progress := CampaignProgress.new()
		progress.name = "R13CampaignProgress"
		progress.custom_minimum_size = Vector2(0, 56)
		root.add_child(progress)
		root.move_child(progress, 1)
		camp["progress"] = progress
	# Step index overlay panel (scroll only, never unlocks).
	var idx_panel := PanelContainer.new()
	idx_panel.name = "StepIndexPanel"
	idx_panel.visible = false
	idx_panel.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_RAISED, UITokens.STROKE_STRONG, int(UITokens.RADIUS_CARD), 1, UITokens.PAD_PANEL))
	idx_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	cv.add_child(idx_panel)
	camp["step_index_panel"] = idx_panel
	var idx_scroll := ScrollContainer.new()
	idx_scroll.name = "StepIndexScroll"
	idx_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	idx_panel.add_child(idx_scroll)
	var idx_list := VBoxContainer.new()
	idx_list.name = "StepIndexList"
	idx_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	idx_scroll.add_child(idx_list)
	camp["step_index_list"] = idx_list
	refresh_campaign()

func post_build_campaign() -> void:
	if menu == null or camp.is_empty():
		return
	var list := menu._campaign_list as VBoxContainer
	if list == null:
		return
	var old_children := list.get_children()
	if old_children.is_empty():
		return
	var ordered: Array = []
	var group_idx := 0
	var pending_head := false
	var group_planet := "earth"
	var first_in_group := false
	for ch in old_children:
		if ch.name.begins_with("CampaignWorldRow_"):
			group_idx += 1
			var head := ch as HBoxContainer
			var wl := head.get_node_or_null("CampaignWorldGroup_%d" % (group_idx - 1)) as Label
			if wl != null:
				group_planet = str(wl.get_meta("world", "Earth")).to_lower()
				UITokens.style_label(wl, "label", UITokens.ICE, UITokens.TRACKING_LABEL)
			if head.get_node_or_null("R13WorldBadge") == null:
				var badge := PlanetPortraitBadgeScript.new(group_planet, 24.0, false)
				badge.name = "R13WorldBadge"
				head.add_child(badge)
				head.move_child(badge, 0)
			first_in_group = true
			ordered.append(head)
		elif ch is Button:
			var btn := ch as Button
			var view := ProgressionScript.step_view(int(btn.get_meta("step", 0)))
			if view.is_empty():
				ordered.append(btn)
				continue
			var row := HBoxContainer.new()
			row.name = "CampaignRow_%d" % int(view.get("step", 0))
			row.add_theme_constant_override("separation", 6)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var spine := CampaignSpineCell.new(group_planet, first_in_group, str(view.get("state", "locked")))
			spine.name = "Spine_%d" % int(view.get("step", 0))
			spine.custom_minimum_size = Vector2(18.0, 0.0)
			row.add_child(spine)
			first_in_group = false
			if btn.get_parent() != null:
				btn.get_parent().remove_child(btn)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(btn)
			_style_campaign_card(btn, view)
			var vp_sz: Vector2 = menu.get_viewport_rect().size
			var compact: bool = vp_sz.x <= 900.0 or vp_sz.y <= 480.0
			var art = btn.get_node_or_null("R13CampaignArt")
			if art != null:
				art.set_data(view, tier, compact)
			if str(view.get("state", "")) == ProgressionScript.STEP_FULL_GAME_LOCKED:
				var info := Button.new()
				info.name = "BtnCampaignLockHelp_%d" % int(view.get("step", 0))
				info.focus_mode = Control.FOCUS_NONE
				info.flat = true
				info.custom_minimum_size = Vector2(UITokens.TOUCH_MIN, UITokens.TOUCH_MIN)
				info.mouse_filter = Control.MOUSE_FILTER_STOP
				info.add_theme_stylebox_override("normal", UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1, 0.0))
				info.add_theme_stylebox_override("hover", UITokens.box(UITokens.PANEL_INSET, UITokens.SOLAR, int(UITokens.RADIUS_CHIP), 1, 0.0))
				info.add_theme_stylebox_override("pressed", UITokens.box(UITokens.PANEL_INSET, UITokens.SOLAR, int(UITokens.RADIUS_CHIP), 1, 0.0))
				info.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
				var ia := RowArt.new("info")
				ia.name = "InfoArt"
				ia.show_chevron = false
				ia.mouse_filter = Control.MOUSE_FILTER_IGNORE
				info.add_child(ia)
				ia.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				info.pressed.connect(func() -> void: menu.show_help_article("campaign_ladder"))
				info.set_meta("step", int(view.get("step", 0)))
				row.add_child(info)
				camp["lock_info_%d" % int(view.get("step", 0))] = info
			ordered.append(row)
		else:
			ordered.append(ch)
	for ch in old_children:
		if ch.get_parent() == list:
			list.remove_child(ch)
	for ch in ordered:
		list.add_child(ch)
	# One T_SWEEP on entry on High for the Next card.
	if not _next_sweep_played:
		var flags := UITokens.tier_flags(tier)
		if bool(flags.get("sweep", false)) and not reduced:
			for ch in ordered:
				if ch is HBoxContainer:
					for sub in (ch as HBoxContainer).get_children():
						if sub is Button and str((sub as Button).get_meta("state", "")) == ProgressionScript.STEP_NEXT:
							var art2 = (sub as Button).get_node_or_null("R13CampaignArt")
							if art2 != null:
								art2.play_sweep()
								_next_sweep_played = true
	refresh_campaign()

func _style_campaign_card(btn: Button, view: Dictionary) -> void:
	var state := str(view.get("state", "locked"))
	var playable := bool(view.get("playable", false))
	var accent := UITokens.state_accent(UITokens.step_state_to_accent(state))
	var bg := UITokens.PANEL_BASE
	var border := UITokens.HAIRLINE
	var bw := 1
	if state == ProgressionScript.STEP_NEXT:
		bg = UITokens.PANEL_RAISED
		border = UITokens.SOLAR
		bw = 2
	elif state == ProgressionScript.STEP_DONE:
		border = Color(UITokens.PHOSPHOR.r, UITokens.PHOSPHOR.g, UITokens.PHOSPHOR.b, 0.45)
	elif state == ProgressionScript.STEP_LOCKED or state == ProgressionScript.STEP_FULL_GAME_LOCKED:
		bg = UITokens.PANEL_INSET
	var normal := UITokens.box(bg, border, int(UITokens.RADIUS_CHIP), bw, 12.0)
	normal.content_margin_left = 56.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 10.0
	normal.content_margin_bottom = 10.0
	if state == ProgressionScript.STEP_NEXT:
		normal.shadow_color = Color(0, 0, 0, UITokens.SHADOW_REST_ALPHA)
		normal.shadow_offset = Vector2(0, 4)
		normal.shadow_size = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = UITokens.PANEL_RAISED.lightened(0.04) if playable else bg
	hover.border_color = UITokens.SOLAR if playable else border
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var disabled_sb := normal.duplicate() as StyleBoxFlat
	disabled_sb.bg_color = bg
	disabled_sb.border_color = border
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	# The overlay draws the visible content; legacy .text stays intact for tests.
	for col_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		btn.add_theme_color_override(col_key, Color(0, 0, 0, 0))
	var vp_sz: Vector2 = menu.get_viewport_rect().size
	var compact: bool = vp_sz.x <= 900.0 or vp_sz.y <= 480.0
	var art = btn.get_node_or_null("R13CampaignArt")
	if art == null:
		art = CampaignCardArt.new()
		art.name = "R13CampaignArt"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.set_data(view, tier, compact)
	var h := 104.0
	if compact:
		h = 96.0
	btn.custom_minimum_size = Vector2(88.0, h)

func refresh_campaign() -> void:
	if menu == null or camp.is_empty():
		return
	var prog = camp.get("progress")
	if prog != null and is_instance_valid(prog):
		var summary := ProgressionScript.campaign_summary()
		prog.set_data(int(summary.get("completed", 0)), int(summary.get("total", CampaignLadderScript.total_steps())), int(summary.get("xp_total", 0)), tier)
		prog.queue_redraw()
	var idx_list = camp.get("step_index_list")
	if idx_list != null and is_instance_valid(idx_list):
		for ch in idx_list.get_children():
			idx_list.remove_child(ch)
			ch.queue_free()
		for raw in ProgressionScript.campaign_steps():
			var view: Dictionary = raw
			var lbl := Label.new()
			lbl.name = "StepIndexRow_%d" % int(view.get("step", 0))
			var mark := "✓" if str(view.get("state", "")) == ProgressionScript.STEP_DONE else ("›" if str(view.get("state", "")) == ProgressionScript.STEP_NEXT else "·")
			lbl.text = "%s  Step %02d · %s · %s" % [mark, int(view.get("step", 0)), str(view.get("world", "")), str(view.get("title", ""))]
			UITokens.style_label(lbl, "value", UITokens.SAND if str(view.get("state", "")) != ProgressionScript.STEP_NEXT else UITokens.IVORY)
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			idx_list.add_child(lbl)
	var btn = camp.get("step_index_btn")
	if btn != null and is_instance_valid(btn):
		btn.text = "STEP INDEX"
	refresh_flags()

func toggle_step_index() -> void:
	if camp.is_empty():
		return
	step_index_open = not step_index_open
	var panel = camp.get("step_index_panel")
	if panel != null and is_instance_valid(panel):
		panel.visible = step_index_open
		layout_step_index()

func layout_step_index() -> void:
	if camp.is_empty():
		return
	var panel = camp.get("step_index_panel")
	if panel == null or not is_instance_valid(panel):
		return
	var cv: Control = camp.get("node")
	if cv == null:
		return
	var vp: Vector2 = menu.get_viewport_rect().size if menu != null else Vector2(1280, 720)
	var w := minf(420.0, vp.x - 48.0)
	var h := minf(520.0, vp.y - 80.0)
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	if compact:
		h = minf(320.0, vp.y - 48.0)
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(vp.x - w - 24.0, 72.0)
	panel.size = Vector2(w, h)

# ============================================================ RESULTS

func build_results() -> void:
	if menu == null:
		return
	var screen := menu.get_node_or_null("ResultsScreen") as Control
	if screen == null:
		return
	res["screen"] = screen
	var panel := screen.get_node_or_null("Panel") as PanelContainer
	if panel != null:
		panel.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1, UITokens.PAD_PANEL))
	var vbox := screen.get_node_or_null("Panel/VBox") as VBoxContainer
	if vbox == null:
		return
	vbox.add_theme_constant_override("separation", 4)
	for p in ["LblResultTitle", "LblResultMission", "LblResultXP", "LblResultCause", "LblResultDetails"]:
		var n := vbox.get_node_or_null(p) as Control
		if n != null:
			n.visible = false
	if menu.stats_row != null:
		menu.stats_row.visible = false
	# Legacy outcome card: compact calm row (test requires visible + fade).
	if menu.outcome_card != null:
		menu.outcome_card.add_theme_stylebox_override("panel", UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1, 2.0))
		menu.outcome_card.custom_minimum_size = Vector2(0, 22)
		if menu.lbl_outcome_tag != null:
			menu.lbl_outcome_tag.visible = false
		if menu.lbl_outcome_headline != null:
			UITokens.style_label(menu.lbl_outcome_headline, "micro", UITokens.SAND)
			menu.lbl_outcome_headline.clip_text = true
	# Verdict banner with sheet shadow + PanelV2.
	var banner := ResultVerdictBanner.new()
	banner.name = "R13VerdictBanner"
	banner.menu_ref = menu
	banner.custom_minimum_size = Vector2(0, 64)
	vbox.add_child(banner)
	vbox.move_child(banner, 0)
	_panels.append(banner)
	res["banner"] = banner
	# Headline stat.
	var head := ResultHeadline.new()
	head.name = "R13Headline"
	head.custom_minimum_size = Vector2(0, 44)
	vbox.add_child(head)
	vbox.move_child(head, banner.get_index() + 1)
	res["headline"] = head
	# Telemetry strip with 4 BarGauges.
	var tele := ResultTelemetry.new()
	tele.name = "R13Telemetry"
	tele.custom_minimum_size = Vector2(0, 78)
	vbox.add_child(tele)
	vbox.move_child(tele, banner.get_index() + 2)
	_panels.append(tele)
	res["telemetry"] = tele
	# Sparkline row.
	var spark := HBoxContainer.new()
	spark.name = "R13SparkRow"
	spark.add_theme_constant_override("separation", 12)
	spark.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(spark)
	vbox.move_child(spark, banner.get_index() + 3)
	var sp_alt := KitSparkline.new()
	sp_alt.name = "R13SparkAltitude"
	sp_alt.color = UITokens.ICE
	sp_alt.set_meta("spark_kind", "alt")
	spark.add_child(sp_alt)
	var sp_spd := KitSparkline.new()
	sp_spd.name = "R13SparkSpeed"
	sp_spd.color = UITokens.SOLAR
	sp_spd.set_meta("spark_kind", "speed")
	spark.add_child(sp_spd)
	_sparklines.append(sp_alt)
	_sparklines.append(sp_spd)
	res["spark_row"] = spark
	res["spark_alt"] = sp_alt
	res["spark_speed"] = sp_spd
	# XP / rank row.
	var xp_row := ResultXpRow.new()
	xp_row.name = "R13XpRow"
	xp_row.custom_minimum_size = Vector2(0, 34)
	vbox.add_child(xp_row)
	vbox.move_child(xp_row, banner.get_index() + 4)
	_panels.append(xp_row)
	res["xp_row"] = xp_row
	# Mastery medals placeholder.
	var medals := ResultMedals.new()
	medals.name = "R13Medals"
	medals.custom_minimum_size = Vector2(0, 18)
	vbox.add_child(medals)
	vbox.move_child(medals, banner.get_index() + 5)
	res["medals"] = medals
	# Result nav: secondary buttons + BRIEF + SHARE (soon).
	if menu.btn_next_step != null:
		_style_primary_card(menu.btn_next_step, UITokens.TOUCH_MIN)
		menu.btn_next_step.add_theme_color_override("font_color", UITokens.BG_DEEP)
		menu.btn_next_step.add_theme_color_override("font_hover_color", UITokens.BG_DEEP)
		menu.btn_next_step.add_theme_color_override("font_pressed_color", UITokens.BG_DEEP)
		menu.btn_next_step.add_theme_color_override("font_disabled_color", UITokens.MUTED)
		menu.btn_next_step.custom_minimum_size.y = UITokens.TOUCH_MIN
	var nav := vbox.get_node_or_null("ResultNav") as HBoxContainer
	if nav != null:
		for b in [menu.btn_restart_results, menu.btn_results_mission_control, menu.btn_results_title]:
			if b != null:
				_style_secondary_tokens(b as Button)
				(b as Button).custom_minimum_size = Vector2(104.0, UITokens.TOUCH_MIN)
		if nav.get_node_or_null("BtnResultBrief") == null:
			var bb := Button.new()
			bb.name = "BtnResultBrief"
			bb.text = "BRIEF"
			bb.focus_mode = Control.FOCUS_NONE
			bb.custom_minimum_size = Vector2(104.0, UITokens.TOUCH_MIN)
			nav.add_child(bb)
			_style_secondary_tokens(bb)
			bb.pressed.connect(func() -> void: menu.show_help_article("campaign_ladder"))
		if nav.get_node_or_null("BtnResultShare") == null:
			var sh := Button.new()
			sh.name = "BtnResultShare"
			sh.text = "SHARE · soon"
			sh.focus_mode = Control.FOCUS_NONE
			sh.disabled = true
			sh.tooltip_text = "Coming soon"
			sh.custom_minimum_size = Vector2(120.0, UITokens.TOUCH_MIN)
			nav.add_child(sh)
			_style_secondary_tokens(sh)
			sh.add_theme_color_override("font_disabled_color", UITokens.MUTED)
		res["btn_brief"] = nav.get_node_or_null("BtnResultBrief")
		res["btn_share"] = nav.get_node_or_null("BtnResultShare")
	if menu.lbl_result_next != null:
		UITokens.style_label(menu.lbl_result_next, "body", UITokens.ICE)
	if menu._lbl_debrief_numbers != null:
		UITokens.style_label(menu._lbl_debrief_numbers, "value", UITokens.IVORY)
	if menu._lbl_debrief_hint != null:
		UITokens.style_label(menu._lbl_debrief_hint, "label", UITokens.SAND)
	if menu._lbl_debrief_offer != null:
		UITokens.style_label(menu._lbl_debrief_offer, "label", UITokens.ICE)
	if menu._btn_offer_assist != null:
		_style_secondary_tokens(menu._btn_offer_assist)
	refresh_flags()

func _style_secondary_tokens(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("primary", false)
	var normal := UITokens.box(UITokens.PANEL_RAISED, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1, 8.0)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = UITokens.STROKE_STRONG
	hover.bg_color = UITokens.PANEL_RAISED.lightened(0.04)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_color = UITokens.SOLAR
	var focus := normal.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = UITokens.SOLAR
	focus.set_border_width_all(2)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = UITokens.PANEL_INSET
	disabled.border_color = UITokens.HAIRLINE
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_font_override("font", UITokens.body_font(UITokens.WEIGHT_SEMIBOLD))
	btn.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
	btn.add_theme_color_override("font_color", UITokens.SAND)
	btn.add_theme_color_override("font_hover_color", UITokens.IVORY)
	btn.add_theme_color_override("font_pressed_color", UITokens.SOLAR)
	btn.add_theme_color_override("font_disabled_color", UITokens.MUTED)
	btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 88.0), UITokens.TOUCH_MIN)

func refresh_results(full_success: bool, elapsed: float, booster_fuel: float, ship_fuel: float, b_success: bool, s_success: bool) -> void:
	if menu == null or res.is_empty():
		return
	res["last"] = [full_success, elapsed, booster_fuel, ship_fuel, b_success, s_success]
	var ctx: Dictionary = menu._result_context if menu._result_context is Dictionary else {}
	var mission: Dictionary = menu._selected_mission_safe()
	var mission_id := str(ctx.get("mission_id", mission.get("id", "")))
	var planet_id := str(mission.get("planet_id", "earth"))
	var mission_name := str(ctx.get("mission_name", mission.get("name", "Mission")))
	var planet_name := str(ctx.get("planet_name", ""))
	if planet_name == "":
		planet_name = str(PlanetCatalogScript.get_planet(planet_id).get("name", ""))
	var orbit_profile := str(ctx.get("flight_profile", mission.get("flight_profile", ""))) == "orbit"
	var ship_state := str(ctx.get("ship_state", ""))
	var verdict := "FIRM LANDING"
	if not full_success:
		verdict = "MISSION FAILED"
	elif orbit_profile and (ship_state == "STABLE_ORBIT" or ship_state == "" or CampaignLadderScript.is_ladder_mission(mission_id)):
		verdict = "ORBIT REACHED"
	var cause := str(menu.lbl_result_cause.text) if menu.lbl_result_cause != null else ""
	var debrief: Dictionary = ctx.get("failure_debrief", {}) if ctx.get("failure_debrief", {}) is Dictionary else {}
	var banner = res.get("banner")
	if banner != null and is_instance_valid(banner):
		banner.set_data(verdict, cause, planet_id, mission_name, planet_name, full_success, tier)
		if bool(UITokens.tier_flags(tier).get("sweep", false)) and not reduced:
			banner.play_sweep()
	var rec: Dictionary = menu._result_record()
	var head = res.get("headline")
	if head != null and is_instance_valid(head):
		var hv := _headline_values(full_success, elapsed, ctx, debrief, mission, rec)
		head.set_data(hv[0], hv[1], hv[2], full_success)
		head.queue_redraw()
	var tele = res.get("telemetry")
	if tele != null and is_instance_valid(tele):
		var metrics := _result_metrics(full_success, elapsed, booster_fuel, ship_fuel, b_success, s_success, ctx, debrief, mission, mission_id)
		tele.set_metrics(metrics, tier, reduced)
	var sp_alt = res.get("spark_alt")
	var sp_spd = res.get("spark_speed")
	if sp_alt != null and is_instance_valid(sp_alt):
		var series := _spark_series(full_success, elapsed, mission, ctx)
		sp_alt.set_samples(series[0])
		if sp_spd != null and is_instance_valid(sp_spd):
			sp_spd.set_samples(series[1])
	var xp_gained := int(ctx.get("xp_gained", 0))
	var xp_after := int(ctx.get("xp_after", ProfileScript.get_total_xp()))
	var xp_row = res.get("xp_row")
	if xp_row != null and is_instance_valid(xp_row):
		var rank_info := _rank_info(xp_after)
		xp_row.set_data(xp_gained, xp_after, str(rank_info[0]), str(rank_info[1]), clampf(float(rank_info[2]), 0.0, 1.0), tier, reduced)
	res["xp_after"] = xp_after
	res["verdict"] = verdict
	refresh_flags()

func refresh_results_last() -> void:
	if res.has("last"):
		var l: Array = res["last"]
		refresh_results(bool(l[0]), float(l[1]), float(l[2]), float(l[3]), bool(l[4]), bool(l[5]))

func _headline_values(full_success: bool, elapsed: float, ctx: Dictionary, debrief: Dictionary, mission: Dictionary, rec: Dictionary) -> Array:
	if full_success:
		var mission_id := str(ctx.get("mission_id", mission.get("id", "")))
		if MissionCatalogScript.is_orbit_mission(mission) or str(ctx.get("flight_profile", "")) == "orbit":
			var alt := float(mission.get("orbit_altitude_km", 100.0))
			return [str(int(round(alt))), "km", "ACHIEVED ORBIT"]
		var b_err := float(ctx.get("booster_error", rec.get("best_booster_error", -1.0)))
		var s_err := float(ctx.get("ship_error", rec.get("best_ship_error", -1.0)))
		var err := maxf(b_err, s_err)
		if err >= 0.0:
			return ["%.1f" % err, "m", "LANDING ERROR"]
		return ["%.0f" % elapsed, "s", "FLIGHT TIME"]
	# Failure: impact speed from debrief numbers when present.
	var nums: Array = debrief.get("numbers", []) if debrief.get("numbers", []) is Array else []
	for n in nums:
		var s := str(n)
		if s.begins_with("Speed at impact") or s.contains("impact"):
			var parts := s.split(" ", false)
			for p in parts:
				if str(p).is_valid_float():
					return [str(p), "m/s", "IMPACT SPEED"]
	if str(debrief.get("cause_id", "")) == "time_limit":
		return ["%.0f" % elapsed, "s", "FLIGHT TIME"]
	return ["%.1f" % elapsed, "s", "FLIGHT TIME"]

func _result_metrics(full_success: bool, elapsed: float, booster_fuel: float, ship_fuel: float, b_success: bool, s_success: bool, ctx: Dictionary, debrief: Dictionary, mission: Dictionary, mission_id: String) -> Array:
	# 1. Delta-v margin %.
	var margin_pct := float(ctx.get("delta_v_margin", NAN))
	if is_nan(margin_pct):
		margin_pct = _dv_margin_pct(mission, mission_id)
	# 2. Propellant left %.
	var prop_pct := float(ctx.get("propellant_left_pct", NAN))
	if is_nan(prop_pct):
		var remain := maxf(0.0, booster_fuel) + maxf(0.0, ship_fuel)
		var cap := remain
		if is_instance_valid(menu.game_manager):
			for body in [menu.game_manager.current_booster, menu.game_manager.current_ship]:
				if is_instance_valid(body):
					var pmax = body.get("propellant_max")
					if pmax != null and float(pmax) > 0.0:
						cap += float(pmax)
		if cap <= 0.0:
			prop_pct = 0.0 if not full_success else 100.0
		else:
			prop_pct = clampf(remain / cap * 100.0, 0.0, 100.0)
	# 3. Landing speed vs limit.
	var speed := float(ctx.get("landing_speed", NAN))
	var limit := float(ctx.get("landing_limit", NAN))
	var nums: Array = debrief.get("numbers", []) if debrief.get("numbers", []) is Array else []
	for n in nums:
		var s := str(n)
		var low := s.to_lower()
		if low.contains("speed at impact") or low.contains("impact"):
			var v := _first_number(s)
			if not is_nan(v):
				speed = v
		elif low.contains("landing limit"):
			var v2 := _first_number(s)
			if not is_nan(v2):
				limit = v2
	if is_nan(limit):
		limit = 8.0
	if is_nan(speed):
		speed = absf(float(ctx.get("booster_vert_speed", 0.0)))
		if speed <= 0.0 and full_success:
			speed = 0.0
	# 4. Time vs limit.
	var t_limit := float(ctx.get("time_limit_s", mission.get("recovery_timeout", 900.0)))
	if t_limit <= 0.0:
		t_limit = 900.0
	var speed_state := "done" if speed <= limit + 0.001 else "fail"
	var time_state := "done" if elapsed <= t_limit + 0.001 else "fail"
	var dv_state := "done" if margin_pct >= 0.0 else "fail"
	var prop_state := "done" if prop_pct > 0.5 else "fail"
	return [
		{"label": "Delta-v margin", "value": "%+.0f" % margin_pct, "unit": "%", "state": dv_state, "ratio": clampf((margin_pct + 40.0) / 80.0, 0.0, 1.0)},
		{"label": "Propellant left", "value": "%d" % int(round(prop_pct)), "unit": "%", "state": prop_state, "ratio": clampf(prop_pct / 100.0, 0.0, 1.0)},
		{"label": "Landing speed", "value": "%.1f" % speed, "unit": "m/s", "state": speed_state, "ratio": clampf(1.0 - speed / maxf(limit, 0.1), 0.0, 1.0) if speed <= limit else clampf(limit / maxf(speed, 0.1), 0.0, 1.0)},
		{"label": "Time", "value": UITokens.format_clock(elapsed), "unit": "/ " + UITokens.format_clock(t_limit), "state": time_state, "ratio": clampf(elapsed / t_limit, 0.0, 1.0)},
	]

func _dv_margin_pct(mission: Dictionary, _mission_id: String) -> float:
	if not is_instance_valid(menu.game_manager):
		return 0.0
	var design = menu._current_design_safe()
	if design == null or not design.is_complete():
		return 0.0
	var wi: int = RocketMathScript.world_index(str(mission.get("planet_id", "earth")))
	if wi < 0:
		wi = 2
	var ev: Dictionary = RocketMathScript.evaluate(design, wi, RocketMathScript.PAYLOAD_DEFAULT)
	var avail := float(ev.get("orbit_available", 0.0))
	var req := float(ev.get("orbit_required", 0.0))
	if req > 0.0:
		return (avail - req) / req * 100.0
	return 0.0

func _first_number(s: String) -> float:
	var cleaned := ""
	var in_num := false
	for i in s.length():
		var ch := s.substr(i, 1)
		if (ch >= "0" and ch <= "9") or ch == "." or ch == "-":
			cleaned += ch
			in_num = true
		elif in_num:
			break
	return cleaned.to_float() if cleaned != "" else NAN

func _spark_series(full_success: bool, elapsed: float, mission: Dictionary, _ctx: Dictionary) -> Array:
	var alt := PackedFloat32Array()
	var spd := PackedFloat32Array()
	var peak_km := float(mission.get("orbit_altitude_km", float(mission.get("ship_apogee", 60000.0)) / 1000.0))
	if peak_km <= 0.0:
		peak_km = 100.0
	var n := KitSparkline.MAX_SAMPLES
	for i in n:
		var t := float(i) / float(n - 1)
		var frac := t if full_success else clampf(t * 0.72, 0.0, 1.0)
		var a := sin(frac * PI) if not full_success else (sin(minf(frac / 0.45, 1.0) * PI * 0.5) if frac < 0.45 else 1.0)
		var v := peak_km * a
		alt.append(v)
		spd.append(a * (2.4 if full_success else 1.8))
	return [alt, spd]

func _rank_info(xp: int) -> Array:
	var thresholds: Array = ProfileScript.RANK_THRESHOLDS
	var current := "Cadet"
	var next_name := "Top rank"
	var ratio := 1.0
	for i in thresholds.size():
		var row: Dictionary = thresholds[i]
		var need := int(row.get("xp", 0))
		if xp >= need:
			current = str(row.get("rank", current))
		else:
			next_name = str(row.get("rank", next_name))
			var prev := int((thresholds[i - 1] as Dictionary).get("xp", 0)) if i > 0 else 0
			ratio = clampf(float(xp - prev) / float(maxi(1, need - prev)), 0.0, 1.0)
			break
	return [current, next_name, ratio]

func apply_results_sequence(progress: float) -> void:
	if res.is_empty():
		return
	var items := [
		[res.get("banner"), 0.0],
		[res.get("headline"), 0.24],
		[res.get("telemetry"), 0.32],
		[res.get("spark_row"), 0.42],
		[res.get("xp_row"), 0.50],
		[res.get("medals"), 0.58],
	]
	for it in items:
		var ctrl := it[0] as Control
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var start := float(it[1])
		var span := maxf(0.001, 1.0 - start)
		ctrl.modulate.a = clampf((progress - start) / span, 0.0, 1.0)

# ============================================================ layout & proxy

func apply_layout(vp: Vector2, compact: bool) -> void:
	var phone: bool = vp.x <= 900.0
	# Title.
	if not title.is_empty():
		var lockup = title.get("lockup")
		if lockup != null and is_instance_valid(lockup):
			lockup.compact = compact
			lockup.custom_minimum_size = Vector2(0, 44 if compact else 92)
			lockup.queue_redraw()
		# Desktop 3+3+2 rows; compact folds Builder + Controls into row 1 (5+3).
		var title_row1 = title.get("row1")
		var title_row3 = title.get("row3")
		if title_row1 != null and title_row3 != null and is_instance_valid(title_row1) and is_instance_valid(title_row3):
			for bmove in [menu.btn_rocket_builder_title, menu.btn_controls_title]:
				if bmove == null:
					continue
				var target: Node = title_row1 if compact else title_row3
				if bmove.get_parent() != target:
					if bmove.get_parent() != null:
						bmove.get_parent().remove_child(bmove)
					target.add_child(bmove)
		for brow in [menu.btn_new, menu.btn_campaign_title, menu.btn_mission_control_title, menu.btn_rocket_builder_title, menu.btn_controls_title]:
			if brow == null:
				continue
			(brow as Button).add_theme_font_size_override("font_size", 10 if compact else 12)
			(brow as Button).autowrap_mode = TextServer.AUTOWRAP_OFF
			(brow as Button).clip_text = true
			for sty_name in ["normal", "hover", "pressed"]:
				var sb_row := (brow as Button).get_theme_stylebox(sty_name)
				if sb_row is StyleBoxFlat:
					var dup_row := (sb_row as StyleBoxFlat).duplicate() as StyleBoxFlat
					dup_row.content_margin_left = 28.0 if compact else 34.0
					dup_row.content_margin_right = 20.0 if compact else 22.0
					(brow as Button).add_theme_stylebox_override(sty_name, dup_row)
		if menu.btn_launch != null:
			menu.btn_launch.custom_minimum_size = Vector2(0, 88.0)
			menu.btn_launch.visible = not (menu._resume_btn_title != null and menu._resume_btn_title.visible)
			if compact:
				for col_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					menu.btn_launch.add_theme_color_override(col_key, Color(0, 0, 0, 0))
		var status_node = title.get("status")
		if status_node != null and is_instance_valid(status_node):
			status_node.custom_minimum_size = Vector2(0, 12 if compact else 20)
		var tbox := menu.get_node_or_null("TitleScreen/Panel/VBox") as VBoxContainer
		if tbox != null:
			tbox.add_theme_constant_override("separation", 2 if compact else 6)
		var strip = title.get("strip")
		if strip != null and is_instance_valid(strip):
			strip.set_phone(compact)
			strip.custom_minimum_size = Vector2(0, 48 if compact else 64)
			var xpbar = title.get("xpbar")
			if xpbar != null and is_instance_valid(xpbar):
				xpbar.position = Vector2(strip.size.x * 0.25 + 84.0, strip.size.y - 16.0)
				xpbar.size = Vector2(40.0, 8.0)
				xpbar.custom_minimum_size = Vector2(40.0, 8.0)
		if menu.mission_cards != null:
			menu.mission_cards.visible = false
		for p in ["Eyebrow", "Title", "Subtitle", "LblActiveMission", "LblActivePlanet", "LblMissionInfo", "LblRocketInfo", "LblProgress", "Brief"]:
			var n := menu.get_node_or_null("TitleScreen/Panel/VBox/" + p) as Control
			if n != null:
				n.visible = false
		if title.get("continue_art") != null:
			title["continue_art"].queue_redraw()
	# Results.
	if not res.is_empty():
		var banner = res.get("banner")
		if banner != null and is_instance_valid(banner):
			banner.custom_minimum_size = Vector2(0, 36 if compact else 64)
			banner.layout_now()
		var head = res.get("headline")
		if head != null and is_instance_valid(head):
			head.custom_minimum_size = Vector2(0, 30 if compact else 44)
		var tele = res.get("telemetry")
		if tele != null and is_instance_valid(tele):
			tele.set_phone(compact)
			tele.custom_minimum_size = Vector2(0, 62 if compact else 78)
			tele.layout_now()
		var spark_row := res.get("spark_row") as Control
		if spark_row != null and is_instance_valid(spark_row):
			spark_row.custom_minimum_size = Vector2(0, 24)
			spark_row.visible = true
		var xp_row = res.get("xp_row")
		if xp_row != null and is_instance_valid(xp_row):
			xp_row.compact = compact
			xp_row.custom_minimum_size = Vector2(0, 22 if compact else 34)
			xp_row.layout_now()
		var medals = res.get("medals")
		if medals != null and is_instance_valid(medals):
			medals.custom_minimum_size = Vector2(0, 16)
			medals.visible = false
		var details := menu.get_node_or_null("ResultsScreen/Panel/VBox/LblResultDetails") as Control
		if details != null:
			details.visible = false
		if menu.btn_next_step != null:
			menu.btn_next_step.custom_minimum_size = Vector2(menu.btn_next_step.custom_minimum_size.x, UITokens.TOUCH_MIN)
		if menu.btn_restart_results != null:
			menu.btn_restart_results.custom_minimum_size = Vector2(maxf(104.0, menu.btn_restart_results.custom_minimum_size.x), UITokens.TOUCH_MIN)
		if menu.outcome_card != null:
			menu.outcome_card.visible = not compact
			menu.outcome_card.custom_minimum_size = Vector2(0, 22)
		var res_next := menu.get_node_or_null("ResultsScreen/Panel/VBox/LblResultNext") as Control
		if res_next != null:
			res_next.visible = not compact
		for p in ["LblResultTitle", "LblResultMission", "LblResultXP", "LblResultCause", "LblResultDetails"]:
			var n2 := menu.get_node_or_null("ResultsScreen/Panel/VBox/" + p) as Control
			if n2 != null:
				n2.visible = false
		if menu.stats_row != null:
			menu.stats_row.visible = false
	# Mission Control.
	if not mc.is_empty():
		var mc_node = mc["node"] as Control
		var hub_grid = mc.get("hub_grid")
		if hub_grid != null and is_instance_valid(hub_grid):
			hub_grid.columns = 2 if compact else 4
		var ring = mc.get("ring")
		if ring != null and is_instance_valid(ring):
			ring.custom_minimum_size = Vector2(72.0, 88.0)
		var hero = mc_node.find_child("ActiveMissionCard", true, false) as PanelContainer
		var active_vbox := mc_node.find_child("ActiveVBox", true, false) as VBoxContainer
		var left := mc_node.find_child("LeftColumn", true, false) as VBoxContainer
		var right := mc_node.find_child("RightColumn", true, false) as VBoxContainer
		var actions := mc_node.find_child("Actions", true, false) as HBoxContainer
		var map_panel := mc_node.find_child("MapPanel", true, false) as Control
		var detail_panel := mc_node.find_child("PlanetDetailPanel", true, false) as Control
		var summary_lbl := mc_node.find_child("LblActiveSummary", true, false) as Control
		var missions_panel := mc_node.find_child("MissionsPanel", true, false) as Control
		var section := mc_node.find_child("R13MCSection", true, false) as Control
		var pips := mc_node.find_child("R13MCPips", true, false) as Control
		var hero_learn := mc_node.find_child("LblR13HeroLearn", true, false) as Control
		var hero_mid := mc_node.find_child("R13HeroMid", true, false) as Control
		if summary_lbl != null:
			summary_lbl.visible = false
		if missions_panel != null:
			missions_panel.visible = false
		if hero != null:
			hero.add_theme_stylebox_override("panel", UITokens.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), int(UITokens.RADIUS_CARD), 0, 14.0))
		if actions != null:
			actions.add_theme_constant_override("separation", 6)
			for act_name in ["BtnBuildRocket", "BtnLaunchSelected", "BtnBriefMC"]:
				var ab := actions.get_node_or_null(act_name) as Button
				if ab != null:
					ab.custom_minimum_size = Vector2(maxf(108.0, ab.custom_minimum_size.x), 88.0)
		var world_scroll := mc_node.find_child("WorldStripScroll", true, false) as ScrollContainer
		var world_grid := mc_node.find_child("PlanetGrid", true, false) as GridContainer
		if world_grid != null:
			world_grid.columns = 9 if compact else 4
		if world_scroll != null:
			world_scroll.custom_minimum_size = Vector2(0.0, 96.0 if compact else 276.0)
			world_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if compact else ScrollContainer.SCROLL_MODE_DISABLED
			world_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		if compact:
			if detail_panel != null:
				detail_panel.visible = false
			if section != null:
				section.visible = false
			if pips != null:
				pips.visible = false
			if hero_learn != null:
				hero_learn.visible = false
			if hero_mid != null:
				hero_mid.visible = false
			if hero != null:
				hero.custom_minimum_size = Vector2(0, 72)
			if left != null:
				left.custom_minimum_size = Vector2(280, 0)
				left.add_theme_constant_override("separation", 4)
			if right != null:
				right.add_theme_constant_override("separation", 4)
			if map_panel != null:
				map_panel.size_flags_vertical = Control.SIZE_FILL
			if actions != null and left != null:
				if actions.get_parent() != left:
					if actions.get_parent() != null:
						actions.get_parent().remove_child(actions)
					left.add_child(actions)
				left.move_child(actions, 1)
				actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				actions.custom_minimum_size = Vector2(0, 88)
		else:
			if detail_panel != null:
				detail_panel.visible = true
			if section != null:
				section.visible = true
			if pips != null:
				pips.visible = true
			if hero_learn != null:
				hero_learn.visible = true
			if hero_mid != null:
				hero_mid.visible = true
			if hero != null:
				hero.custom_minimum_size = Vector2(0, 0)
			if left != null:
				left.custom_minimum_size = Vector2(430, 0)
				left.add_theme_constant_override("separation", 8)
			if right != null:
				right.add_theme_constant_override("separation", 8)
			if map_panel != null:
				map_panel.size_flags_vertical = Control.SIZE_FILL
			if actions != null and active_vbox != null:
				if actions.get_parent() != active_vbox:
					if actions.get_parent() != null:
						actions.get_parent().remove_child(actions)
					active_vbox.add_child(actions)
				actions.size_flags_vertical = Control.SIZE_FILL
				actions.size_flags_horizontal = Control.SIZE_FILL
				actions.custom_minimum_size = Vector2(0, 88)
			var facts_btn := mc_node.find_child("BtnPlanetFacts", true, false) as Button
			if facts_btn != null:
				facts_btn.custom_minimum_size = Vector2(maxf(88.0, facts_btn.custom_minimum_size.x), 88.0)
		for pid in menu._planet_buttons.keys():
			var pb: Button = menu._planet_buttons[pid]
			if pb != null:
				pb.custom_minimum_size = Vector2(88.0, 88.0)
				pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				pb.add_theme_font_size_override("font_size", 10)
				var bd = mc.get("world_badge_" + str(pid))
				if bd != null and is_instance_valid(bd):
					bd.position = Vector2(28.0, 6.0)
					bd.size = Vector2(32.0, 32.0)
		var diag = mc.get("hero_diag")
		if diag != null and is_instance_valid(diag):
			diag.custom_minimum_size = Vector2(96.0, 60.0) if compact else Vector2(120.0, 72.0)
			diag.size = diag.custom_minimum_size
	# Campaign.
	if not camp.is_empty():
		if step_index_open:
			layout_step_index()
	refresh_flags()

## Headless proxy: visible ColorRects + TextureRects + kit nodes + backdrop draw calls.
func draw_proxy(screen_root: Control, backdrop = null) -> Dictionary:
	var kit_nodes := 0
	var rects := 0
	var verts := 0
	if screen_root != null:
		for n in screen_root.find_children("*", "Control", true, false):
			var c := n as Control
			if c == null or not c.is_visible_in_tree():
				continue
			if c is ColorRect or c is TextureRect:
				rects += 1
			if c.has_method("estimated_draw_calls") and not c.has_method("apply_quality"):
				kit_nodes += 1
				verts += int(c.estimated_draw_calls()) * 24
	var bd_calls := 0
	if backdrop != null and backdrop.has_method("estimated_draw_calls"):
		bd_calls = int(backdrop.estimated_draw_calls())
		verts += bd_calls * 64
	var total := kit_nodes + rects + bd_calls
	return {"draw_calls": total, "kit_nodes": kit_nodes, "rects": rects, "backdrop_draw_calls": bd_calls, "verts": verts}

func tier_report() -> Dictionary:
	var flags := UITokens.tier_flags(tier)
	var rim_on := 0
	for rim in _hover_rims:
		if is_instance_valid(rim) and rim.enabled and rim.visible:
			rim_on += 1
	return {
		"tier": QualityTier.tier_label(tier),
		"hover_rims_created": _hover_rims.size(),
		"hover_rims_enabled": rim_on,
		"grain_panels": _panels.size() if bool(flags.get("grain", false)) else 0,
		"sweep_enabled": bool(flags.get("sweep", false)),
		"sparkline_visible": bool(flags.get("sparkline", false)),
		"diagram_anim": bool(flags.get("diagram_anim", false)),
		"flat_panels": bool(flags.get("flat_panels", false)),
		"reduced_motion": reduced,
	}

# ============================================================ inner widgets

class TitleLockup extends Control:
	var compact: bool = false
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
	func _draw() -> void:
		draw_count += 1
		var flags := UITokens.tier_flags()
		var emb := 30.0 if compact else 64.0
		var ex := 4.0
		var ey := (size.y - emb) * 0.5
		var c := Vector2(ex + emb * 0.5, ey + emb * 0.5)
		if bool(flags.get("emblem_shadow", false)):
			draw_circle(c + Vector2(0, 3.0), emb * 0.5, Color(0, 0, 0, UITokens.SHADOW_REST_ALPHA))
		# Orbital ellipse + planet dot + craft dot.
		var rx := emb * 0.46
		var ry := emb * 0.20
		var rot := deg_to_rad(-22.0)
		var pts := PackedVector2Array()
		for i in 33:
			var a := TAU * float(i) / 32.0
			var p := Vector2(cos(a) * rx, sin(a) * ry).rotated(rot)
			pts.append(c + p)
		draw_polyline(pts, UITokens.SOLAR, 2.0, true)
		draw_circle(c, emb * 0.20, UITokens.ICE)
		draw_circle(c + Vector2(emb * 0.09, emb * 0.06), emb * 0.15, Color(UITokens.BG_DEEP.r, UITokens.BG_DEEP.g, UITokens.BG_DEEP.b, 0.35))
		var craft := c + Vector2(cos(0.35) * rx, sin(0.35) * ry).rotated(rot)
		draw_circle(craft, 3.0 if not compact else 2.2, UITokens.SOLAR_BRIGHT)
		# Wordmark + subtitle.
		var tx := ex + emb + 14.0
		if compact:
			UITokens.draw_text(self, Vector2(tx, 20.0), "AETHER", "body", UITokens.IVORY)
			UITokens.draw_text(self, Vector2(tx, 35.0), "AETHER SPACE PROGRAM", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_SUBTITLE)
			draw_line(Vector2(tx, 41.0), Vector2(minf(size.x - 4.0, tx + 150.0), 41.0), UITokens.SOLAR, 1.0, true)
		else:
			UITokens.draw_text(self, Vector2(tx, 30.0), "AETHER", "h1", UITokens.IVORY)
			UITokens.draw_text(self, Vector2(tx, 50.0), "AETHER SPACE PROGRAM", "label", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_SUBTITLE)
			UITokens.draw_text(self, Vector2(tx, 68.0), "FIRST LIGHT · INSTRUMENT GRADE", "micro", UITokens.MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
			draw_line(Vector2(tx, 80.0), Vector2(minf(size.x - 4.0, tx + 220.0), 80.0), UITokens.SOLAR, 1.5, true)

class ContinueCardArt extends Control:
	var menu_ref = null
	var step_label: String = "M01"
	var step_title: String = "Coastal Flight"
	var planet_id: String = "earth"
	var tier: int = -1
	var draw_count: int = 0
	func _draw() -> void:
		draw_count += 1
		var h := size.y
		var badge := 32.0 if h < 100.0 else 40.0
		KitPlanetBadge.draw_badge(self, planet_id, Rect2(14.0, (h - badge) * 0.5, badge, badge))
		var tx := 14.0 + badge + 10.0
		var small := h < 100.0
		UITokens.draw_text(self, Vector2(tx, h * 0.5 - (6.0 if not small else 8.0)), "NEXT: %s — %s" % [step_label, step_title], "value" if not small else "label", UITokens.BG_DEEP)
		UITokens.draw_text(self, Vector2(tx, h * 0.5 + (14.0 if not small else 10.0)), "CONTINUE", "micro", Color(UITokens.BG_DEEP.r, UITokens.BG_DEEP.g, UITokens.BG_DEEP.b, 0.72), HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
		# Small OrbitDiagram on the right (static points, craft dot static on Low).
		var dw := 112.0 if small else 150.0
		var dh := h - 20.0
		var dr := Rect2(size.x - dw - 12.0, 10.0, dw, dh)
		if dr.position.x > tx + 120.0:
			var body := Vector2(dr.position.x + dr.size.x * 0.2, dr.position.y + dr.size.y * 0.62)
			var rx := minf(dr.size.x * 0.42, dr.size.y * 0.78)
			var ry := dr.size.y * 0.32
			var pts := PackedVector2Array()
			for i in 25:
				var a := TAU * float(i) / 24.0
				pts.append(body + Vector2(cos(a) * rx, sin(a) * ry))
			draw_polyline(pts, Color(UITokens.BG_DEEP.r, UITokens.BG_DEEP.g, UITokens.BG_DEEP.b, 0.55), 1.4, true)
			var rr := minf(dr.size.x, dr.size.y) * 0.14
			draw_circle(body, rr, UITokens.BG_DEEP)
			var craft := body + Vector2(cos(-0.5) * rx, sin(-0.5) * ry)
			draw_circle(craft, 3.0, UITokens.BG_DEEP)

class ResumeCardArt extends Control:
	var dot_alpha: float = 1.0
	var entry_tween: Tween = null
	var entry_runs: int = 0
	var draw_count: int = 0
	func play_entry() -> void:
		entry_runs += 1
		var flags := UITokens.tier_flags()
		if not bool(flags.get("value_roll", false)) or UITokens.is_reduced_motion() or not is_inside_tree():
			dot_alpha = 1.0
			queue_redraw()
			return
		if entry_tween != null and entry_tween.is_valid():
			entry_tween.kill()
		dot_alpha = 0.0
		entry_tween = create_tween()
		entry_tween.tween_method(func(a: float) -> void:
			dot_alpha = a
			queue_redraw(), 0.0, 1.0, float(UITokens.T_MED) / 1000.0)
	func _draw() -> void:
		draw_count += 1
		var c := Vector2(16.0, size.y * 0.5)
		draw_circle(c, 6.0, Color(UITokens.PHOSPHOR.r, UITokens.PHOSPHOR.g, UITokens.PHOSPHOR.b, 0.25 * dot_alpha))
		draw_circle(c, 3.2, Color(UITokens.PHOSPHOR.r, UITokens.PHOSPHOR.g, UITokens.PHOSPHOR.b, dot_alpha))

class RowArt extends Control:
	var glyph: String = "rocket"
	var show_chevron: bool = true
	var color: Color = UITokens.SAND
	var draw_count: int = 0
	func _init(p_glyph: String = "rocket") -> void:
		glyph = p_glyph
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_count += 1
		if glyph != "":
			var gx := 8.0
			KitIcon.draw_glyph(self, glyph, Rect2(gx, size.y * 0.5 - 9.0, 18.0, 18.0), color, 1.8)
		if show_chevron and size.x > 40.0:
			KitIcon.draw_glyph(self, "chevron_right", Rect2(size.x - 24.0, size.y * 0.5 - 8.0, 16.0, 16.0), UITokens.MUTED, 1.8)

class StatusLine extends Control:
	var version: String = "v0.3.0"
	var save_text: String = "Not saved yet"
	var saved: bool = false
	var tier_label: String = "HIGH"
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_count += 1
		var y := size.y - 5.0
		UITokens.draw_text(self, Vector2(0.0, y), version, "micro", UITokens.MUTED)
		var sx := UITokens.text_width(version, "micro") + 14.0
		var dot_col := UITokens.PHOSPHOR if saved else UITokens.MUTED
		draw_circle(Vector2(sx + 4.0, y - 4.0), 3.0, dot_col)
		UITokens.draw_text(self, Vector2(sx + 12.0, y), save_text, "micro", UITokens.SAND)
		UITokens.draw_text(self, Vector2(size.x, y), "TIER " + tier_label, "micro", UITokens.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

class VersionChip extends Control:
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(64.0, 24.0)
		size = Vector2(64.0, 24.0)
	func _draw() -> void:
		draw_count += 1
		var r := Rect2(0, 0, maxf(size.x, 64.0), 24.0)
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_PILL), 1), r)
		UITokens.draw_text(self, Vector2(r.position.x, 16.0), VERSION_LABEL, "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

class HubCardArt extends Control:
	var glyph: String = "orbit"
	var hub_key: String = "campaign"
	var status_text: String = ""
	var tier: int = -1
	var draw_count: int = 0
	func _init(p_glyph: String = "orbit", p_key: String = "campaign") -> void:
		glyph = p_glyph
		hub_key = p_key
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_count += 1
		# 40 px inset icon tile.
		var tile := Rect2(10.0, (size.y - 40.0) * 0.5, 40.0, 40.0)
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 10, 1), tile)
		KitIcon.draw_glyph(self, glyph, Rect2(tile.position.x + 9.0, tile.position.y + 9.0, 22.0, 22.0), UITokens.SOLAR, 1.8)
		# Status line + chevron.
		UITokens.draw_text(self, Vector2(60.0, size.y - 10.0), status_text, "micro", UITokens.SAND)
		if size.x > 40.0:
			KitIcon.draw_glyph(self, "chevron_right", Rect2(size.x - 24.0, size.y * 0.5 - 8.0, 16.0, 16.0), UITokens.MUTED, 1.8)

class CampaignPips extends Control:
	var states: Array = []
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_states(s: Array) -> void:
		states = s.duplicate()
		queue_redraw()
	func _draw() -> void:
		draw_count += 1
		if states.is_empty():
			return
		var n := states.size()
		var gap := 6.0
		var w := maxf(4.0, (size.x - gap * float(n - 1)) / float(n))
		for i in n:
			var st := str(states[i])
			var col := UITokens.state_accent(st)
			var r := Rect2(float(i) * (w + gap), 4.0, w, 8.0)
			var sb := UITokens.box(Color(col.r, col.g, col.b, 0.85 if st != "locked" else 0.45), Color(col.r, col.g, col.b, 0.9 if st != "locked" else 0.5), 3, 1)
			draw_style_box(sb, r)

class CampaignProgress extends Control:
	var completed: int = 0
	var total: int = 15
	var xp_earned: int = 0
	var tier: int = -1
	var bar: KitBarGauge = null
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar = KitBarGauge.new(0.0, UITokens.SOLAR, "")
		bar.name = "R13CampaignBar"
		bar.show_value = false
		bar.custom_minimum_size = Vector2(80.0, 8.0)
		bar.size = Vector2(80.0, 8.0)
		add_child(bar)
	func set_data(done: int, tot: int, xp: int, p_tier: int) -> void:
		completed = done
		total = tot
		xp_earned = xp
		tier = p_tier
		bar.set_ratio(clampf(float(done) / float(maxi(1, tot)), 0.0, 1.0), true)
	func _draw() -> void:
		draw_count += 1
		var big := str(completed)
		UITokens.draw_text(self, Vector2(0.0, 10.0), "CAMPAIGN", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
		UITokens.draw_text(self, Vector2(0.0, 46.0), big, "h1", UITokens.IVORY)
		var bw := UITokens.text_width(big, "h1")
		UITokens.draw_text(self, Vector2(bw + 8.0, 46.0), "/ %d" % total, "h2", UITokens.MUTED)
		UITokens.draw_text(self, Vector2(size.x, 22.0), "XP earned %s" % UITokens.format_int(xp_earned), "value", UITokens.VIOLET, HORIZONTAL_ALIGNMENT_RIGHT)
		if bar != null:
			bar.position = Vector2(0.0, 49.0)
			bar.size = Vector2(maxf(80.0, size.x - 2.0), 6.0)

class CampaignSpineCell extends Control:
	var planet_id: String = "earth"
	var group_start: bool = false
	var state: String = "locked"
	var draw_count: int = 0
	func _init(p_planet: String = "earth", p_group_start: bool = false, p_state: String = "locked") -> void:
		planet_id = p_planet
		group_start = p_group_start
		state = p_state
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_count += 1
		var cx := size.x * 0.5
		draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), UITokens.HAIRLINE, 1.0, true)
		if group_start:
			PlanetPortraitBadgeScript.draw_portrait(self, planet_id, Rect2(cx - 6.0, 12.0, 12.0, 12.0))
		var col := UITokens.state_accent(UITokens.step_state_to_accent(state))
		draw_circle(Vector2(cx, size.y * 0.5), 3.0, col)

class CampaignCardArt extends Control:
	var view: Dictionary = {}
	var tier: int = -1
	var compact: bool = false
	var sweep_progress: float = 1.0
	var sweep_count: int = 0
	var _sweep_tween: Tween = null
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_data(p_view: Dictionary, p_tier: int, p_compact: bool) -> void:
		view = p_view
		tier = p_tier
		compact = p_compact
		queue_redraw()
	func play_sweep() -> void:
		var flags := UITokens.tier_flags(tier)
		if not bool(flags.get("sweep", false)) or UITokens.is_reduced_motion() or not is_inside_tree():
			sweep_progress = 1.0
			queue_redraw()
			return
		if _sweep_tween != null and _sweep_tween.is_valid():
			_sweep_tween.kill()
		sweep_count += 1
		sweep_progress = 0.0
		_sweep_tween = create_tween()
		_sweep_tween.tween_method(func(p: float) -> void:
			sweep_progress = p
			queue_redraw(), 0.0, 1.0, float(UITokens.T_SWEEP) / 1000.0)
	static func _planet_for_world(world: String) -> String:
		var w := world.to_lower()
		for pid in ["mercury", "venus", "earth", "moon", "mars", "jupiter", "saturn", "uranus", "neptune"]:
			if w.contains(pid):
				return pid
		return "earth"
	static func _wrap(text: String, font: Font, px: int, maxw: float, max_lines: int) -> Array:
		var out: Array = []
		var words := text.split(" ", false)
		var cur := ""
		for w in words:
			var trial := str(w) if cur == "" else cur + " " + str(w)
			if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= maxw or cur == "":
				cur = trial
			else:
				out.append(cur)
				cur = str(w)
				if out.size() >= max_lines:
					break
		if out.size() < max_lines and cur != "":
			out.append(cur)
		return out
	func _draw() -> void:
		draw_count += 1
		if view.is_empty() or size.x < 10.0:
			return
		var state := str(view.get("state", "locked"))
		var token_state := UITokens.step_state_to_accent(state)
		var accent := UITokens.state_accent(token_state)
		var w := size.x
		var h := size.y
		var playable := bool(view.get("playable", false))
		# Left accent bar (2 px) on every state.
		draw_rect(Rect2(1.0, 8.0, 3.0, h - 16.0), accent)
		# 40 px number block.
		var num_r := Rect2(12.0, 10.0, 40.0, 40.0)
		draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 10, 1), num_r)
		UITokens.draw_text(self, Vector2(num_r.position.x, num_r.position.y + 27.0), "%02d" % int(view.get("step", 0)), "h2", UITokens.IVORY if playable else UITokens.MUTED, HORIZONTAL_ALIGNMENT_CENTER, num_r.size.x)
		var tx := 60.0
		var right_pad := 12.0
		var maxw := maxf(80.0, w - tx - right_pad)
		# State chip at top right.
		var chip_text := str(view.get("state_label", "Locked"))
		var chip_state := "locked"
		match state:
			ProgressionScript.STEP_DONE:
				chip_state = "done"
				chip_text = "Done"
			ProgressionScript.STEP_NEXT:
				chip_state = "next"
				chip_text = "Next"
			ProgressionScript.STEP_OPEN:
				chip_state = "next"
				chip_text = "Open"
			ProgressionScript.STEP_FULL_GAME_LOCKED:
				chip_state = "locked"
				chip_text = "Full game locked"
			_:
				chip_state = "locked"
				chip_text = "Locked"
		var chip_w := 14.0 + 16.0 + 4.0 + UITokens.text_width(chip_text, "micro") + 12.0 + (18.0 if state == ProgressionScript.STEP_FULL_GAME_LOCKED else 0.0)
		KitStateChip.draw_chip(self, Rect2(w - right_pad - chip_w, 8.0, chip_w, 24.0), chip_state, chip_text, state == ProgressionScript.STEP_FULL_GAME_LOCKED)
		var title_font := UITokens.body_font(UITokens.WEIGHT_SEMIBOLD)
		var learn_font := UITokens.body_font(UITokens.WEIGHT_REGULAR)
		var title_maxw := maxf(80.0, w - tx - right_pad - (chip_w + 8.0 if w > 360.0 else 0.0))
		var title_col := UITokens.IVORY if playable else UITokens.MUTED
		UITokens.draw_text(self, Vector2(tx, 26.0), "Step %d · %s" % [int(view.get("step", 0)), str(view.get("title", ""))], "value", title_col, HORIZONTAL_ALIGNMENT_LEFT, title_maxw)
		var title_px := 17
		if title_font.get_string_size("Step %d · %s" % [int(view.get("step", 0)), str(view.get("title", ""))], HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x > title_maxw:
			UITokens.draw_text(self, Vector2(tx, 25.0), "Step %d · %s" % [int(view.get("step", 0)), str(view.get("title", ""))], "body", title_col, HORIZONTAL_ALIGNMENT_LEFT, title_maxw)
		var learn := str(view.get("learn", ""))
		if state == ProgressionScript.STEP_DONE:
			# 3-cell best-result strip with small bars.
			var entry: Dictionary = SaveStoreScript.ladder_entry(str(view.get("mission_id", "")))
			var margin_txt := "--"
			var margin_r := 0.0
			var best := str(view.get("best_result", ""))
			if best.contains("%"):
				var pct := best.substr(0, best.find("%")).strip_edges()
				if pct.is_valid_float():
					margin_txt = "%+.0f%%" % pct.to_float()
					margin_r = clampf((pct.to_float() + 40.0) / 80.0, 0.0, 1.0)
			var t_elapsed := float(entry.get("best_elapsed", -1.0))
			var time_txt := UITokens.format_clock(t_elapsed) if t_elapsed >= 0.0 else "--"
			var prop_txt := "--"
			var cells := [["Margin", margin_txt, margin_r, UITokens.PHOSPHOR], ["Time", time_txt, clampf((t_elapsed if t_elapsed >= 0.0 else 0.0) / 600.0, 0.0, 1.0), UITokens.ICE], ["Propellant", prop_txt, 0.0, UITokens.SOLAR]]
			var cw := maxf(48.0, (w - tx - right_pad - 12.0) / 3.0)
			var strip_y := h - 34.0
			for i in 3:
				var cx := tx + float(i) * (cw + 6.0)
				draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 6, 1), Rect2(cx, strip_y, cw, 26.0))
				UITokens.draw_text(self, Vector2(cx + 6.0, strip_y + 12.0), str(cells[i][0]).to_upper(), "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0)
				UITokens.draw_text(self, Vector2(cx + cw - 6.0, strip_y + 12.0), str(cells[i][1]), "micro", UITokens.IVORY, HORIZONTAL_ALIGNMENT_RIGHT)
				var bar_r := Rect2(cx + 5.0, strip_y + 18.0, cw - 10.0, 3.0)
				draw_rect(bar_r, UITokens.HAIRLINE)
				draw_rect(Rect2(bar_r.position, Vector2(bar_r.size.x * float(cells[i][2]), bar_r.size.y)), cells[i][3])
			var lines_d := _wrap(learn, learn_font, UITokens.TYPE_BODY, maxw, 1)
			if not lines_d.is_empty():
				UITokens.draw_text(self, Vector2(tx, 44.0), str(lines_d[0]), "body", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, maxw)
		else:
			var lines := _wrap(learn, learn_font, UITokens.TYPE_BODY, maxw, 2 if not compact else 1)
			for i in lines.size():
				UITokens.draw_text(self, Vector2(tx, 44.0 + float(i) * 17.0), str(lines[i]), "body", UITokens.SAND if playable else UITokens.MUTED, HORIZONTAL_ALIGNMENT_LEFT, maxw)
			if state == ProgressionScript.STEP_LOCKED or state == ProgressionScript.STEP_FULL_GAME_LOCKED:
				var reason := str(view.get("lock_reason", "Locked"))
				if reason == "":
					reason = "Locked"
				var ry := h - 11.0
				KitIcon.draw_glyph(self, "lock", Rect2(tx, ry - 10.0, 12.0, 12.0), UITokens.MUTED, 1.5)
				UITokens.draw_text(self, Vector2(tx + 16.0, ry), reason, "micro", UITokens.MUTED, HORIZONTAL_ALIGNMENT_LEFT, maxw - 16.0)
		# One T_SWEEP light band on the Next card (High only, once on entry).
		if state == ProgressionScript.STEP_NEXT and sweep_count > 0 and sweep_progress > 0.0 and sweep_progress < 1.0:
			var band_w := 90.0
			var bx := -band_w + (w + band_w * 2.0) * sweep_progress
			var a := sin(sweep_progress * PI) * 0.14
			draw_polygon(
				PackedVector2Array([Vector2(bx, 2.0), Vector2(bx + band_w, 2.0), Vector2(bx + band_w - 28.0, h - 2.0), Vector2(bx - 28.0, h - 2.0)]),
				PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, a), Color(1, 1, 1, a), Color(1, 1, 1, 0.0)]))

class ResultVerdictBanner extends Control:
	var menu_ref = null
	var verdict: String = "FIRM LANDING"
	var cause: String = ""
	var planet_id: String = "earth"
	var mission_name: String = ""
	var planet_name: String = ""
	var success: bool = true
	var tier: int = -1
	var pv2: KitPanelV2 = null
	var sweep_progress: float = 1.0
	var sweep_count: int = 0
	var _sweep_tween: Tween = null
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv2 = KitPanelV2.new("next", false, "sheet")
		pv2.name = "R13VerdictPanelV2"
		pv2.radius = float(UITokens.RADIUS_CARD)
		add_child(pv2)
		pv2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func refresh_tier(p_tier: int) -> void:
		tier = p_tier
		if pv2 != null:
			pv2.set_tier(p_tier)
		queue_redraw()
	func set_data(p_verdict: String, p_cause: String, p_planet: String, p_mission_name: String, p_planet_name: String, p_success: bool, p_tier: int) -> void:
		verdict = p_verdict
		cause = p_cause
		planet_id = p_planet
		mission_name = p_mission_name
		planet_name = p_planet_name
		success = p_success
		tier = p_tier
		if pv2 != null:
			pv2.set_state("next" if success else "fail")
			pv2.set_tier(p_tier)
		queue_redraw()
	func play_sweep() -> void:
		var flags := UITokens.tier_flags(tier)
		if not bool(flags.get("sweep", false)) or UITokens.is_reduced_motion() or not is_inside_tree():
			sweep_progress = 1.0
			queue_redraw()
			return
		if _sweep_tween != null and _sweep_tween.is_valid():
			_sweep_tween.kill()
		sweep_count += 1
		sweep_progress = 0.0
		_sweep_tween = create_tween()
		_sweep_tween.tween_method(func(p: float) -> void:
			sweep_progress = p
			queue_redraw(), 0.0, 1.0, float(UITokens.T_SWEEP) / 1000.0)
	func layout_now() -> void:
		if pv2 != null:
			pv2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		draw_count += 1
		var h := size.y
		var small := h < 52.0
		var accent := UITokens.PHOSPHOR if success else UITokens.ALERT
		var bs := 28.0 if small else 48.0
		PlanetPortraitBadgeScript.draw_portrait(self, planet_id, Rect2(18.0 if not small else 10.0, (h - bs) * 0.5, bs, bs))
		var tx := (18.0 if not small else 10.0) + bs + (14.0 if not small else 8.0)
		UITokens.draw_text(self, Vector2(tx, h * 0.5 - (4.0 if not small else 0.0)), verdict, "h1" if not small else "h2", accent)
		UITokens.draw_text(self, Vector2(tx, h * 0.5 + (16.0 if not small else 12.0)), "%s · %s" % [mission_name, planet_name], "label" if not small else "micro", UITokens.SAND)
		if cause != "" and size.x > tx + 240.0:
			var cause_max := maxf(80.0, size.x - 18.0 - tx - 300.0)
			UITokens.draw_text(self, Vector2(size.x - 18.0, h * 0.5 + 5.0), UITokens.fit_text(cause, "micro", cause_max), "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_RIGHT)
		# One T_SWEEP light band on entry (High only).
		if success and sweep_count > 0 and sweep_progress > 0.0 and sweep_progress < 1.0:
			var band_w := 120.0
			var bx := -band_w + (size.x + band_w * 2.0) * sweep_progress
			var a := sin(sweep_progress * PI) * 0.18
			draw_polygon(
				PackedVector2Array([Vector2(bx, 2.0), Vector2(bx + band_w, 2.0), Vector2(bx + band_w - 36.0, h - 2.0), Vector2(bx - 36.0, h - 2.0)]),
				PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, a), Color(1, 1, 1, a), Color(1, 1, 1, 0.0)]))

class ResultHeadline extends Control:
	var value_text: String = "--"
	var unit_text: String = ""
	var caption: String = ""
	var success: bool = true
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_data(p_value: String, p_unit: String, p_caption: String, p_success: bool) -> void:
		value_text = p_value
		unit_text = p_unit
		caption = p_caption
		success = p_success
	func _draw() -> void:
		draw_count += 1
		var value_col := UITokens.IVORY if success else UITokens.SAND
		var small := size.y < 40.0
		var base_y := size.y - (4.0 if small else 8.0)
		var role := "h1" if small else "display"
		var vw := UITokens.text_width(value_text, role)
		UITokens.draw_text(self, Vector2(0.0, base_y), value_text, role, value_col)
		if unit_text != "":
			UITokens.draw_text(self, Vector2(vw + 6.0, base_y), unit_text, "h2", UITokens.MUTED)
		var cap_x := vw + (UITokens.text_width(unit_text, "h2") + 14.0 if unit_text != "" else 12.0)
		UITokens.draw_text(self, Vector2(cap_x, base_y - 4.0), caption, "label", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)

class ResultTelemetry extends Control:
	var strip: KitTelemetryStrip = null
	var bars: Array = []
	var phone: bool = false
	var tier: int = -1
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip = KitTelemetryStrip.new([], false)
		strip.name = "R13TelemetryStrip"
		add_child(strip)
		for i in 4:
			var b := KitBarGauge.new(0.0, UITokens.PHOSPHOR, "")
			b.name = "R13TelemetryBar_%d" % i
			b.show_value = false
			b.animate_ms = UITokens.T_GAUGE
			b.custom_minimum_size = Vector2(40.0, 8.0)
			add_child(b)
			bars.append(b)
	func set_phone(value: bool) -> void:
		phone = value
		strip.set_phone(value)
	func set_metrics(metrics: Array, p_tier: int, p_reduced: bool) -> void:
		tier = p_tier
		var cells: Array = []
		for m in metrics:
			var md: Dictionary = m
			cells.append({"label": str(md.get("label", "")), "value": str(md.get("value", "")), "unit": str(md.get("unit", "")), "state": str(md.get("state", ""))})
		strip.set_cells(cells)
		for i in mini(metrics.size(), bars.size()):
			var md2: Dictionary = metrics[i]
			var b := bars[i] as KitBarGauge
			b.set_color(UITokens.PHOSPHOR if str(md2.get("state", "")) == "done" else UITokens.ALERT)
			b.set_ratio(float(md2.get("ratio", 0.0)), p_reduced or not is_inside_tree(), not p_reduced)
		layout_now()
	func layout_now() -> void:
		var sh := 48.0 if phone else 64.0
		strip.position = Vector2.ZERO
		strip.size = Vector2(size.x, sh)
		var pad := 12.0 if phone else 16.0
		var n := maxi(1, bars.size())
		var cw := (size.x - pad * 2.0) / float(n)
		for i in bars.size():
			var b := bars[i] as KitBarGauge
			b.position = Vector2(pad + cw * float(i) + 8.0, sh + 6.0)
			b.size = Vector2(maxf(12.0, cw - 22.0), 8.0)
			b.custom_minimum_size = Vector2(12.0, 8.0)
	func _draw() -> void:
		draw_count += 1

class ResultXpRow extends Control:
	var roll: KitValueRoll = null
	var bar: KitBarGauge = null
	var rank_name: String = "Cadet"
	var next_name: String = "Top rank"
	var compact: bool = false
	var tier: int = -1
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		roll = KitValueRoll.new(0.0, "+", " XP")
		roll.name = "R13XpRoll"
		roll.color = UITokens.IVORY
		roll.custom_minimum_size = Vector2(96.0, 24.0)
		roll.size = Vector2(96.0, 24.0)
		add_child(roll)
		bar = KitBarGauge.new(0.0, UITokens.VIOLET, "")
		bar.name = "R13XpBar"
		bar.show_value = false
		bar.animate_ms = UITokens.T_LONG
		bar.custom_minimum_size = Vector2(64.0, 8.0)
		add_child(bar)
	func set_data(xp_gained: int, _xp_after: int, p_rank: String, p_next: String, ratio: float, p_tier: int, p_reduced: bool) -> void:
		tier = p_tier
		rank_name = p_rank
		next_name = p_next
		if roll != null:
			var flags := UITokens.tier_flags(p_tier)
			if not bool(flags.get("value_roll", false)) or p_reduced:
				roll.set_value_instant(0.0)
				roll.set_value_instant(float(xp_gained))
			else:
				roll.set_value_instant(0.0)
				roll.set_value(float(xp_gained))
		if bar != null:
			bar.set_ratio(0.0, true)
			bar.set_ratio(ratio, false, true)
		layout_now()
	func layout_now() -> void:
		if roll != null:
			roll.position = Vector2(0.0, 4.0)
			roll.size = Vector2(120.0, 26.0)
		if bar != null:
			bar.position = Vector2(128.0, size.y - 16.0)
			bar.size = Vector2(maxf(64.0, size.x - 256.0), 8.0)
			bar.custom_minimum_size = Vector2(64.0, 8.0)
	func _draw() -> void:
		draw_count += 1
		UITokens.draw_text(self, Vector2(0.0, size.y - 18.0), "XP", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
		UITokens.draw_text(self, Vector2(size.x, size.y - 18.0), "Next: %s" % next_name, "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_RIGHT)
		UITokens.draw_text(self, Vector2(0.0, 12.0), rank_name, "label", UITokens.VIOLET, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)

class ResultMedals extends Control:
	var draw_count: int = 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_count += 1
		var cy := size.y * 0.5
		for i in 3:
			var c := Vector2(14.0 + float(i) * 26.0, cy)
			draw_arc(c, 9.0, 0.0, TAU, 20, UITokens.MUTED, 1.5, true)
		UITokens.draw_text(self, Vector2(size.x, cy + 4.0), "MASTERY", "micro", UITokens.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, -1.0, UITokens.TRACKING_LABEL)

