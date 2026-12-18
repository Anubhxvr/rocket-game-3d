extends RefCounted
## Round 14 menu side: Tech Tree, Preflight + Hangar, Pause and Help overlays
## built on UITokens and the Round 13 kit. Legacy nodes, ids and callbacks stay.
## No hex literals live here; all colours come from UITokens.

const ProgressionScript = preload("res://scripts/progression.gd")
const XpRulesScript = preload("res://scripts/xp_rules.gd")
const TechTreeScript = preload("res://scripts/tech_tree.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")
const MissionDefsScript = preload("res://scripts/mission_defs.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const RocketMathScript = preload("res://scripts/rocket_math.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")
const HelpContentScript = preload("res://scripts/help_content.gd")
const HapticsScript = preload("res://scripts/haptics.gd")

const ROMAN := ["I", "II", "III", "IV", "V"]
const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]

static func attach_tech_tree(tree):
	var o = TechTreeArt.new()
	o.tree = tree
	o.name = "R14TechTreeArt"
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree.add_child(o)
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return o

static func attach_help(help):
	var o = HelpArt.new()
	o.help = help
	o.name = "R14HelpArt"
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_child(o)
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return o

static func attach_pause(menu):
	var o = PauseArt.new()
	o.menu = menu
	o.name = "R14PauseArt"
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var host = menu.get_node_or_null("PauseMenu")
	if host == null:
		host = menu
	menu.set_meta("r14_pause_host", host)
	host.add_child(o)
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	return o

static func attach_hangar(builder):
	var o = HangarArt.new()
	o.builder = builder
	o.name = "R14HangarArt"
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.visible = false
	o.z_index = 2
	builder.add_child(o)
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return o

static func attach_preflight(builder):
	var o = PreflightArt.new()
	o.builder = builder
	o.name = "R14Preflight"
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.visible = false
	o.z_index = 3
	builder.add_child(o)
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return o

static func _rel_rect(overlay: Control, c: Control) -> Rect2:
	if c == null or not is_instance_valid(c):
		return Rect2()
	var o := overlay.get_global_rect().position
	return Rect2(c.get_global_rect().position - o, c.get_global_rect().size)

static func _compact_for(vp: Vector2) -> bool:
	return vp.x <= 900.0 or vp.y <= 480.0

# ============================================================ TECH TREE

class TapAction extends Control:
	signal pressed
	var text: String = ""
	var disabled: bool = false
	var primary: bool = false
	var hovered: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(88.0, 88.0)
		mouse_entered.connect(_on_hover.bind(true))
		mouse_exited.connect(_on_hover.bind(false))

	func _on_hover(on: bool) -> void:
		hovered = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if disabled:
			return
		var fire := false
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			fire = true
		elif event is InputEventScreenTouch and event.pressed:
			fire = true
		if fire:
			accept_event()
			pressed.emit()

	func _draw() -> void:
		var bg: Color = UITokens.PANEL_INSET
		var border: Color = UITokens.HAIRLINE
		var fg: Color = UITokens.SAND
		if disabled:
			fg = UITokens.MUTED
		elif primary:
			bg = UITokens.SOLAR_BRIGHT if hovered else UITokens.SOLAR
			border = bg
			fg = UITokens.BG_DEEP
		else:
			if hovered:
				bg = UITokens.PANEL_RAISED
				border = UITokens.STROKE_STRONG
				fg = UITokens.IVORY
		draw_style_box(UITokens.box(bg, border, int(UITokens.RADIUS_CHIP), 1), Rect2(Vector2.ZERO, size))
		UITokens.draw_text(self, Vector2(0, size.y * 0.5 + 5.0), text, "label", fg, HORIZONTAL_ALIGNMENT_CENTER, size.x, UITokens.TRACKING_LABEL)

class TechTreeArt extends Control:
	func _r14_rect(c: Control) -> Rect2:
		if c == null or not is_instance_valid(c):
			return Rect2()
		var o := get_global_rect().position
		return Rect2(c.get_global_rect().position - o, c.get_global_rect().size)
	var tree = null
	var tier: int = -1
	var flags: Dictionary = {}
	var reduced: bool = false
	var compact: bool = false
	var xp_ring: KitRingGauge = null
	var tier_section: KitSectionHeader = null
	var detail_panel: KitPanelV2 = null
	var detail_art: DetailCanvas = null
	var unlock_button: TapAction = null
	var detail_help_button: TapAction = null
	var hover_rims: Array = []
	var tier_bars: Array = []
	var tier_headers: Array = []
	var node_rects: Dictionary = {}
	var node_states: Dictionary = {}
	var tier_panel_rects: Dictionary = {}
	var selected_node_id: String = "xl_1000"
	var hover_node_id: String = ""
	var connector_count: int = 0
	var unlocked_connector_count: int = 0
	var detail_rect: Rect2 = Rect2()
	var celebration_active: bool = false
	var celebration_node_id: String = ""
	var celebration_t: float = 0.0
	var celebration_count: int = 0
	var sweep_active: bool = false
	var sweep_t: float = 0.0
	var sweep_count: int = 0
	var haptic_calls: int = 0
	var _synced: bool = false
	var _sync_deferred: bool = false
	var _known_states: Dictionary = {}
	var draw_count: int = 0
	var roman_tiles: Array = []

	func _init() -> void:
		tier = int(QualityTier.current_tier)
		refresh_flags()

	func refresh_flags() -> void:
		flags = UITokens.tier_flags(tier)
		reduced = UITokens.is_reduced_motion()
		if xp_ring != null:
			xp_ring.queue_redraw()
		for r in hover_rims:
			if is_instance_valid(r):
				r.set_tier(tier)
				r.visible = bool(flags.get("hover_rim", false))
		if detail_panel != null:
			detail_panel.set_tier(tier)
		if detail_art != null:
			detail_art.queue_redraw()
		queue_redraw()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()

	func schedule_sync() -> void:
		if _sync_deferred:
			return
		_sync_deferred = true
		call_deferred("sync")

	func ensure_nodes() -> void:
		if xp_ring == null:
			xp_ring = KitRingGauge.new(72.0, UITokens.VIOLET)
			xp_ring.name = "R14TreeXPRing"
			xp_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(xp_ring)
			tier_section = KitSectionHeader.new("Tiers", "")
			tier_section.name = "R14TreeTiersHeader"
			add_child(tier_section)
			detail_panel = KitPanelV2.new("open", false, "rest")
			detail_panel.name = "R14TreeDetailPanel"
			add_child(detail_panel)
			detail_art = DetailCanvas.new()
			detail_art.art = self
			detail_art.name = "R14TreeDetailCanvas"
			detail_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(detail_art)
			unlock_button = _make_action_button("R14TreeUnlock", "UNLOCK", true)
			add_child(unlock_button)
			unlock_button.pressed.connect(_on_unlock_pressed)
			detail_help_button = _make_action_button("R14TreeDetailHelp", "?", false)
			add_child(detail_help_button)
			detail_help_button.pressed.connect(_on_detail_help)

	func _make_action_button(node_name: String, label: String, primary: bool) -> TapAction:
		var b := TapAction.new()
		b.name = node_name
		b.text = label
		b.primary = primary
		b.custom_minimum_size = Vector2(88.0, 88.0)
		return b

	func sync() -> void:
		_sync_deferred = false
		if tree == null or not is_instance_valid(tree):
			return
		if tree._node_buttons.is_empty():
			return
		ensure_nodes()
		if tree._lbl_xp != null:
			tree._lbl_xp.visible = false
		var title_lbl := tree.find_child("LblTitle", true, false) as Control
		if title_lbl != null:
			title_lbl.visible = false
		var status_lbl := tree.find_child("LblTechStatus", true, false) as Control
		if status_lbl != null:
			status_lbl.visible = false
		for i in ProgressionScript.tree_tiers().size():
			var sub_lbl := tree.find_child("LblTechTierSub_%d" % (i + 1), true, false) as Control
			if sub_lbl != null:
				sub_lbl.visible = false
		# The legacy header row is a spacer sized by tech_tree_ui.apply_layout.
		# Move the two header buttons into the R14 art layer.
		for bname in ["BtnTechHelp", "BtnTechBack"]:
			var hb := tree.find_child(bname, true, false) as Button
			if hb != null and hb.get_parent() != self:
				if hb.get_parent() != null:
					hb.get_parent().remove_child(hb)
				add_child(hb)
				hb.set_anchors_preset(Control.PRESET_TOP_LEFT)
				hb.focus_mode = Control.FOCUS_NONE
				hb.custom_minimum_size = Vector2(88.0, 88.0)
				hb.add_theme_font_size_override("font_size", 13)
		# Tier headers + bars (kit BarGauge per tier).
		tier_headers = ProgressionScript.tree_tiers()
		while tier_bars.size() < tier_headers.size():
			var bar := KitBarGauge.new(0.0, UITokens.VIOLET, "")
			bar.name = "R14TierBar_%d" % tier_bars.size()
			bar.show_value = false
			add_child(bar)
			move_child(bar, 0)
			tier_bars.append(bar)
		for i in tier_headers.size():
			var th: Dictionary = tier_headers[i]
			var total := maxf(1.0, float(th.get("total_count", 1)))
			var unlocked := float(th.get("unlocked_count", 0))
			var bar: KitBarGauge = tier_bars[i]
			bar.set_color(UITokens.PHOSPHOR if unlocked >= total else UITokens.VIOLET)
			bar.set_ratio(unlocked / total, true, false)
		# Node connections + hover rims (rebuild clears stale rims from earlier node buttons).
		for old_rim in hover_rims:
			if is_instance_valid(old_rim):
				old_rim.queue_free()
		hover_rims.clear()
		for raw in tree._node_buttons.keys():
			var raw_btn: Button = tree._node_buttons[raw]
			if raw_btn != null and is_instance_valid(raw_btn) and raw_btn.has_meta("r14_rim"):
				raw_btn.remove_meta("r14_rim")
		for raw in tree._node_buttons.keys():
			var nid := str(raw)
			var btn: Button = tree._node_buttons[raw]
			if btn == null or not is_instance_valid(btn):
				continue
			node_states[nid] = str(btn.get_meta("state", ""))
			for lbl_name in ["NodeName", "NodeCost", "NodeState"]:
				var lbl := btn.find_child(lbl_name, true, false) as Control
				if lbl != null:
					lbl.visible = false
			var thumb := btn.find_child("NodeThumb", true, false) as Control
			if thumb != null:
				thumb.visible = false
			if not bool(btn.get_meta("r14_connected", false)):
				btn.set_meta("r14_connected", true)
				btn.pressed.connect(_on_node_pressed.bind(nid))
				btn.mouse_entered.connect(_on_node_hover.bind(nid, true))
				btn.mouse_exited.connect(_on_node_hover.bind(nid, false))
			var rim := KitHoverRim.new(bool(flags.get("hover_rim", false)))
			rim.name = "R14HoverRim_%s_%d" % [nid, hover_rims.size()]
			add_child(rim)
			rim.bind(btn)
			rim.visible = bool(flags.get("hover_rim", false))
			hover_rims.append(rim)
			btn.set_meta("r14_rim", rim)
		_known_states = node_states.duplicate()
		if not ProgressionScript.is_node_known(selected_node_id):
			selected_node_id = ""
			for raw2 in tree._node_buttons.keys():
				var nid2 := str(raw2)
				if str(node_states.get(nid2, "")) == ProgressionScript.STATE_CAN_UNLOCK:
					selected_node_id = nid2
					break
			if selected_node_id == "" and not tree._node_buttons.is_empty():
				selected_node_id = str(tree._node_buttons.keys()[0])
		layout_now()
		_synced = true
		call_deferred("_relayout_after_frame")
		queue_redraw()

	func _relayout_after_frame() -> void:
		if _synced and is_visible_in_tree():
			layout_now()

	func layout_now() -> void:
		if not _synced or tree == null:
			return
		var vp := size
		if vp.x < 10.0 or vp.y < 10.0:
			vp = tree.size if tree.size.x > 10.0 else Vector2(1280, 720)
		compact = vp.x <= 900.0 or vp.y <= 480.0
		var avail := ProgressionScript.available_xp()
		var max_ring := maxf(1.0, float(XpRulesScript.paid_cost_total()))
		xp_ring.position = Vector2(26.0, 8.0)
		xp_ring.custom_minimum_size = Vector2(72.0, 88.0)
		xp_ring.size = Vector2(72.0, 88.0)
		xp_ring.setup(float(avail), max_ring, "XP", "", UITokens.VIOLET, true)
		tier_section.position = Vector2(220.0, 30.0)
		tier_section.size = Vector2(minf(240.0, maxf(90.0, vp.x - 480.0)), 24.0)
		# Header buttons docked top-right in the R14 art layer.
		var help_btn := find_child("BtnTechHelp", true, false) as Button
		var back_btn := find_child("BtnTechBack", true, false) as Button
		if compact:
			if help_btn != null:
				help_btn.position = Vector2(vp.x - 208.0, 8.0)
				help_btn.size = Vector2(88.0, 88.0)
			if back_btn != null:
				back_btn.position = Vector2(vp.x - 112.0, 8.0)
				back_btn.size = Vector2(100.0, 88.0)
		else:
			if help_btn != null:
				help_btn.position = Vector2(vp.x - 212.0, 4.0)
				help_btn.size = Vector2(88.0, 88.0)
			if back_btn != null:
				back_btn.position = Vector2(vp.x - 116.0, 4.0)
				back_btn.size = Vector2(100.0, 88.0)
		# Node rects + rims.
		for raw in tree._node_buttons.keys():
			var nid := str(raw)
			var btn: Button = tree._node_buttons[raw]
			if btn == null or not is_instance_valid(btn):
				continue
			var r := _r14_rect(btn)
			node_rects[nid] = r
			if btn.has_meta("r14_rim"):
				var rim: KitHoverRim = btn.get_meta("r14_rim") as KitHoverRim
				if rim != null and is_instance_valid(rim):
					rim.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
					rim.position = r.position
					rim.size = r.size
		# Tier panels + bars.
		tier_panel_rects.clear()
		roman_tiles.clear()
		for i in tier_headers.size():
			var tp := tree.find_child("TechTierPanel_%d" % (i + 1), true, false) as Control
			if tp == null:
				continue
			var pr := _r14_rect(tp)
			tier_panel_rects[i] = pr
			roman_tiles.append(ROMAN[i % ROMAN.size()])
			var leg_t := tp.find_child("LblTechTier_%d" % (i + 1), true, false) as Control
			if leg_t != null:
				leg_t.visible = false
			var leg_p := tp.find_child("LblTechTierProgress_%d" % (i + 1), true, false) as Control
			if leg_p != null:
				leg_p.visible = false
			if i < tier_bars.size():
				var bar: KitBarGauge = tier_bars[i]
				bar.position = Vector2(pr.position.x + 46.0, pr.position.y + 8.0 + 27.0)
				bar.size = Vector2(minf(140.0, maxf(60.0, pr.size.x * 0.24)), 8.0)
		# Detail panel rect: desktop right column 280 px; compact bottom sheet 116 px.
		if compact:
			detail_rect = Rect2(12.0, vp.y - 124.0, vp.x - 24.0, 116.0)
		else:
			detail_rect = Rect2(vp.x - 296.0, 96.0, 280.0, maxf(180.0, vp.y - 112.0))
		detail_panel.position = detail_rect.position
		detail_panel.size = detail_rect.size
		detail_art.position = detail_rect.position
		detail_art.size = detail_rect.size
		var btn_h := 88.0
		var btn_w := 88.0 if compact else minf(164.0, detail_rect.size.x - 116.0)
		unlock_button.position = Vector2(detail_rect.position.x + 12.0, detail_rect.end.y - btn_h - 10.0)
		unlock_button.size = Vector2(maxf(88.0, btn_w), btn_h)
		detail_help_button.position = Vector2(detail_rect.end.x - 96.0, detail_rect.end.y - 88.0 - 10.0)
		detail_help_button.size = Vector2(88.0, 88.0)
		refresh_detail()

	func refresh_detail() -> void:
		if unlock_button == null:
			return
		var st: Dictionary = ProgressionScript.node_status(selected_node_id)
		if st.is_empty():
			unlock_button.text = "UNLOCK"
			unlock_button.disabled = true
			return
		var state := str(st.get("state", ""))
		var cost := int(st.get("cost", 0))
		if state == ProgressionScript.STATE_UNLOCKED:
			unlock_button.text = "Unlocked"
			unlock_button.disabled = true
		elif state == ProgressionScript.STATE_CAN_UNLOCK:
			unlock_button.text = "UNLOCK (%d XP)" % cost
			unlock_button.disabled = false
		elif state == ProgressionScript.STATE_NOT_ENOUGH_XP:
			unlock_button.text = "UNLOCK (%d XP)" % cost
			unlock_button.disabled = true
		else:
			unlock_button.text = "LOCKED"
			unlock_button.disabled = true
		detail_art.queue_redraw()

	func _on_node_hover(nid: String, entered: bool) -> void:
		hover_node_id = nid if entered else ""
		queue_redraw()

	func _on_node_pressed(nid: String) -> void:
		var prev := str(_known_states.get(nid, ""))
		selected_node_id = nid
		if ProgressionScript.is_node_unlocked(nid) and prev == ProgressionScript.STATE_CAN_UNLOCK:
			celebrate(nid)
		schedule_sync()

	func _on_unlock_pressed() -> void:
		if selected_node_id == "":
			return
		var st: Dictionary = ProgressionScript.node_status(selected_node_id)
		if str(st.get("state", "")) != ProgressionScript.STATE_CAN_UNLOCK:
			return
		var nid := selected_node_id
		tree.press_node(nid)
		if ProgressionScript.is_node_unlocked(nid):
			celebrate(nid)
		schedule_sync()

	func _on_detail_help() -> void:
		if tree != null and tree.has_signal("help_requested"):
			tree.emit_signal("help_requested")

	func celebrate(nid: String) -> void:
		celebration_node_id = nid
		celebration_active = true
		celebration_t = 0.0 if not reduced else 1.0
		celebration_count += 1
		sweep_active = bool(flags.get("sweep", false)) and not reduced
		sweep_t = 0.0
		if sweep_active:
			sweep_count += 1
		haptic_calls += 1
		HapticsScript.tap()
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if _synced and tree != null and is_instance_valid(tree):
			var want_compact := size.x <= 900.0 or size.y <= 480.0
			if want_compact != compact:
				layout_now()
		var dirty := false
		if celebration_active:
			celebration_t = minf(1.0, celebration_t + delta / 0.28)
			if celebration_t >= 1.0:
				celebration_active = false
			dirty = true
		if sweep_active:
			sweep_t = minf(1.0, sweep_t + delta / 0.6)
			if sweep_t >= 1.0:
				sweep_active = false
			dirty = true
		if dirty:
			queue_redraw()

	func _ring_color(state: String) -> Color:
		match state:
			ProgressionScript.STATE_UNLOCKED:
				return UITokens.PHOSPHOR
			ProgressionScript.STATE_CAN_UNLOCK:
				return UITokens.SOLAR
			ProgressionScript.STATE_FULL_GAME_LOCKED:
				return UITokens.MUTED
		return UITokens.HAIRLINE

	func estimated_draw_calls() -> int:
		var n := 1
		for c in [xp_ring, tier_section, detail_panel]:
			if c != null and is_instance_valid(c) and (c as Control).visible and c.has_method("estimated_draw_calls"):
				n += int(c.estimated_draw_calls())
		for b in tier_bars:
			if b != null and is_instance_valid(b) and (b as Control).visible:
				n += 1
		return n

	func get_detail_deltas() -> Array:
		var st: Dictionary = ProgressionScript.node_status(selected_node_id)
		if st.is_empty():
			return []
		var cat := str(st.get("category", ""))
		var part: Dictionary = PartCatalogScript.get_part(cat, selected_node_id)
		var parts: Array = PartCatalogScript.get_parts(cat)
		if parts.is_empty() or part.is_empty():
			return []
		var base: Dictionary = parts[0]
		var out: Array = []
		for key in ["mass_kg", "thrust_n", "isp_s", "propellant_kg", "length_m"]:
			if out.size() >= 3:
				break
			if part.has(key) and base.has(key):
				var d := float(part.get(key, 0.0)) - float(base.get(key, 0.0))
				out.append({"label": str(key).replace("_kg", " kg").replace("_n", " N").replace("_s", " s").replace("_m", " m"), "delta": d, "unit": ""})
		return out

	func _draw() -> void:
		draw_count += 1
		if not _synced:
			return
		var vp := size
		if vp.x < 10.0:
			vp = Vector2(1280, 720)
		# Header ring gauge sits left; ring drawn by KitRingGauge node; add XP text here.
		UITokens.draw_text(self, Vector2(106.0, 22.0), "SPENDABLE XP", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		UITokens.draw_text(self, Vector2(106.0, 46.0), UITokens.format_int(ProgressionScript.available_xp()), "h2", UITokens.IVORY)
		# Connectors between adjacent nodes in each tier (2 px violet when both ends unlocked).
		connector_count = 0
		unlocked_connector_count = 0
		for i in tier_headers.size():
			var grid := tree.find_child("TierGrid_%d" % (i + 1), true, false) as GridContainer
			if grid == null:
				continue
			var kids: Array = []
			for ch in grid.get_children():
				if ch is Button and (ch as Button).is_visible_in_tree():
					kids.append(ch)
			for k in range(kids.size() - 1):
				var ra := _r14_rect(kids[k] as Control)
				var rb := _r14_rect(kids[k + 1] as Control)
				if absf(ra.position.y - rb.position.y) > 8.0:
					continue
				var a := Vector2(ra.end.x, ra.position.y + ra.size.y * 0.5)
				var b := Vector2(rb.position.x, rb.position.y + rb.size.y * 0.5)
				var nid_a := str((kids[k] as Button).get_meta("node_id", (kids[k] as Button).name.replace("TechNode_", "")))
				var nid_b := str((kids[k + 1] as Button).get_meta("node_id", (kids[k + 1] as Button).name.replace("TechNode_", "")))
				var both := ProgressionScript.is_node_unlocked(nid_a) and ProgressionScript.is_node_unlocked(nid_b)
				connector_count += 1
				if both:
					unlocked_connector_count += 1
				draw_line(a, b, UITokens.VIOLET if both else UITokens.HAIRLINE, 2.0 if both else 1.0, true)
		# Tier headers: roman tile + name + "n / m unlocked" + BarGauge node behind text.
		for i in tier_headers.size():
			if not tier_panel_rects.has(i):
				continue
			var pr: Rect2 = tier_panel_rects[i]
			var th: Dictionary = tier_headers[i]
			var top := pr.position.y + 8.0
			var tile := Rect2(pr.position.x + 10.0, top + 4.0, 28.0, 28.0)
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.VIOLET, 7, 1), tile)
			UITokens.draw_text(self, Vector2(tile.position.x, tile.position.y + 19.0), str(ROMAN[i % ROMAN.size()]), "label", UITokens.VIOLET, HORIZONTAL_ALIGNMENT_CENTER, tile.size.x)
			UITokens.draw_text(self, Vector2(pr.position.x + 46.0, top + 22.0), str(th.get("name", "")), "label", UITokens.IVORY, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
			UITokens.draw_text(self, Vector2(pr.end.x - 12.0, top + 22.0), str(th.get("progress_label", "")), "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_RIGHT)
		# Node cards.
		for raw in tree._node_buttons.keys():
			var nid := str(raw)
			if not node_rects.has(nid):
				continue
			var r: Rect2 = node_rects[nid]
			var btn: Button = tree._node_buttons[raw]
			var state := str(btn.get_meta("state", "")) if btn != null and is_instance_valid(btn) else str(node_states.get(nid, ""))
			var hovered := nid == hover_node_id and bool(flags.get("hover_rim", false))
			var lift := -2.0 if hovered else 0.0
			var rr := Rect2(r.position + Vector2(0.0, lift), r.size)
			var pad := Rect2(rr.position.x + 8.0, rr.position.y + (rr.size.y - 72.0) * 0.5, 72.0, 72.0)
			draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.STROKE_STRONG if state == ProgressionScript.STATE_CAN_UNLOCK else UITokens.HAIRLINE, int(UITokens.RADIUS_THUMBNAIL_PAD), 1), pad)
			var tex: Texture2D = tree._thumb(nid) if tree.has_method("_thumb") else null
			if tex != null:
				draw_texture_rect(tex, Rect2(pad.position.x + 4.0, pad.position.y + 4.0, 64.0, 64.0), false)
			# 28 px state ring.
			var rc := Vector2(pad.end.x - 14.0, pad.position.y + 14.0)
			draw_circle(rc, 14.0, UITokens.PANEL_BASE)
			draw_arc(rc, 12.5, 0.0, TAU, 20, _ring_color(state), 2.0, true)
			if state == ProgressionScript.STATE_FULL_GAME_LOCKED:
				KitIcon.draw_glyph(self, "lock", Rect2(rc.x - 7.0, rc.y - 7.0, 14.0, 14.0), UITokens.MUTED, 1.6)
			elif state == ProgressionScript.STATE_UNLOCKED:
				KitIcon.draw_glyph(self, "check", Rect2(rc.x - 7.0, rc.y - 7.0, 14.0, 14.0), UITokens.PHOSPHOR, 1.6)
			# Celebration ring draws in over 280 ms.
			if celebration_active and celebration_node_id == nid:
				var p := clampf(celebration_t, 0.0, 1.0)
				var ctr := pad.get_center()
				draw_arc(ctr, 36.0, -PI * 0.5, -PI * 0.5 + TAU * p, 32, UITokens.VIOLET, 2.4, true)
			# Name (TYPE_LABEL) + cost chip / Unlocked check.
			var name_txt := str(ProgressionScript.node_status(nid).get("name", nid))
			UITokens.draw_text(self, Vector2(rr.position.x + 90.0, rr.position.y + rr.size.y * 0.44), name_txt, "label", UITokens.IVORY if state != ProgressionScript.STATE_FULL_GAME_LOCKED else UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.02)
			var cost := XpRulesScript.node_cost(nid)
			if state == ProgressionScript.STATE_UNLOCKED:
				KitIcon.draw_glyph(self, "check", Rect2(rr.position.x + 90.0, rr.position.y + rr.size.y * 0.44 + 8.0, 16.0, 16.0), UITokens.PHOSPHOR, 1.8)
				UITokens.draw_text(self, Vector2(rr.position.x + 112.0, rr.position.y + rr.size.y * 0.44 + 21.0), "Unlocked", "micro", UITokens.PHOSPHOR)
			elif state == ProgressionScript.STATE_FULL_GAME_LOCKED:
				KitIcon.draw_glyph(self, "lock", Rect2(rr.position.x + 90.0, rr.position.y + rr.size.y * 0.44 + 8.0, 16.0, 16.0), UITokens.MUTED, 1.8)
				UITokens.draw_text(self, Vector2(rr.position.x + 112.0, rr.position.y + rr.size.y * 0.44 + 21.0), "Full game", "micro", UITokens.MUTED)
			else:
				var ccol := UITokens.SOLAR if state == ProgressionScript.STATE_CAN_UNLOCK else UITokens.CAUTION
				var chip := Rect2(rr.position.x + 90.0, rr.position.y + rr.size.y * 0.44 + 8.0, 76.0, 22.0)
				draw_style_box(UITokens.box(UITokens.state_tint("can_unlock" if state == ProgressionScript.STATE_CAN_UNLOCK else "warning", 0.10), Color(ccol.r, ccol.g, ccol.b, 0.7), int(UITokens.RADIUS_PILL), 1), chip)
				KitIcon.draw_glyph(self, "delta_v", Rect2(chip.position.x + 4.0, chip.position.y + 3.0, 16.0, 16.0), ccol, 1.6)
				UITokens.draw_text(self, Vector2(chip.position.x + 24.0, chip.position.y + 15.0), "%d XP" % cost, "micro", ccol)
		# Detail panel sweep (High, not reduced motion).
		if sweep_active and bool(flags.get("sweep", false)) and not reduced:
			var band_x := detail_rect.position.x + (detail_rect.size.x + 60.0) * clampf(sweep_t, 0.0, 1.0) - 60.0
			draw_rect(Rect2(maxf(detail_rect.position.x + 1.0, band_x), detail_rect.position.y + 1.0, minf(60.0, detail_rect.end.x - band_x - 1.0), detail_rect.size.y - 2.0), Color(UITokens.VIOLET.r, UITokens.VIOLET.g, UITokens.VIOLET.b, 0.16), true)

	func draw_detail(canvas: CanvasItem) -> void:
		var st: Dictionary = ProgressionScript.node_status(selected_node_id)
		if st.is_empty():
			return
		# DetailCanvas is positioned at detail_rect.position, so draw in local coords.
		var r := Rect2(Vector2.ZERO, detail_rect.size)
		var pad := 12.0
		var thumb_size := 96.0 if not compact else 36.0
		# Compact sheet keeps the docked buttons at left/right; info sits between.
		var inset := Rect2(pad if not compact else 120.0, pad if not compact else 8.0, thumb_size, thumb_size)
		canvas.draw_style_box(UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, 10 if not compact else 7, 1), inset)
		var tex: Texture2D = tree._thumb(selected_node_id) if tree != null and tree.has_method("_thumb") else null
		if tex != null:
			canvas.draw_texture_rect(tex, inset.grow(-4.0 if not compact else -3.0), false)
		var tx := inset.end.x + (10.0 if not compact else 8.0)
		var cost := int(st.get("cost", 0))
		var state := str(st.get("state", ""))
		var chip_state := "done"
		if state == ProgressionScript.STATE_UNLOCKED:
			chip_state = "done"
		elif state == ProgressionScript.STATE_CAN_UNLOCK:
			chip_state = "can_unlock"
		elif state == ProgressionScript.STATE_FULL_GAME_LOCKED:
			chip_state = "locked"
		else:
			chip_state = "warning"
		var chip_txt := "START" if cost <= 0 else ("%d XP" % cost)
		if compact:
			UITokens.draw_text(canvas, Vector2(tx, 24.0), str(st.get("name", "")), "label", UITokens.IVORY)
			UITokens.draw_text(canvas, Vector2(tx, 40.0), str(st.get("role", "")), "micro", UITokens.SAND)
			KitStateChip.draw_chip(canvas, Rect2(tx, 48.0, 96.0, 22.0), chip_state, chip_txt, false, "delta_v")
			return
		UITokens.draw_text(canvas, Vector2(tx, 26.0), str(st.get("name", "")), "h2", UITokens.IVORY)
		UITokens.draw_text(canvas, Vector2(tx, 44.0), str(st.get("role", "")), "micro", UITokens.SAND)
		KitStateChip.draw_chip(canvas, Rect2(tx, 52.0, 96.0, 24.0), chip_state, chip_txt, false, "delta_v")
		# 3 stat deltas vs nearest base part.
		var deltas := get_detail_deltas()
		var dy := thumb_size + pad + 18.0
		var dx := pad
		for d in deltas:
			var dd: Dictionary = d
			var val := float(dd.get("delta", 0.0))
			var sign_txt := "+" if val > 0.0 else ""
			var txt := "%s %s%.2f" % [str(dd.get("label", "")).to_upper(), sign_txt, val]
			UITokens.draw_text(canvas, Vector2(dx, dy), txt, "micro", UITokens.PHOSPHOR if val > 0.0 else (UITokens.CAUTION if val < 0.0 else UITokens.SAND))
			dy += 18.0
		# Disabled reason above the docked buttons.
		var reason := ""
		if state == ProgressionScript.STATE_NOT_ENOUGH_XP:
			reason = "Need %d more XP" % maxi(0, cost - ProgressionScript.available_xp())
		elif state == ProgressionScript.STATE_FULL_GAME_LOCKED:
			reason = "Full game only"
		if reason != "":
			UITokens.draw_text(canvas, Vector2(pad, r.end.y - 124.0), reason, "micro", UITokens.CAUTION)
		UITokens.draw_text(canvas, Vector2(pad, r.end.y - 108.0), str(st.get("tier_name", "")).to_upper(), "micro", UITokens.MUTED)

class DetailCanvas extends Control:
	var art = null
	func _draw() -> void:
		if art != null:
			art.draw_detail(self)

# ============================================================ PAUSE

class PauseArt extends Control:
	var menu = null
	var flags: Dictionary = {}
	var tier: int = -1
	var reduced: bool = false
	var phase: float = 1.0
	var fade_alpha: float = 1.0
	var slide_px: float = 0.0
	var transition_mode: String = "fade"
	var scrim_alpha: float = 0.45
	var sheet_w: float = 360.0
	var sheet_rect: Rect2 = Rect2()
	var row_rects: Array = []
	var row_labels: Array = []
	var row_icons: Array = ["play", "check", "undo", "help", "settings"]
	var row_primary: bool = true
	var mode_chips: Array = []
	var mission_planet: String = "earth"
	var mission_phase: String = "PRE-LAUNCH"
	var mission_time: String = "T+00:00"
	var row_count: int = 5
	var slide_steps: int = 0
	var draw_count: int = 0
	var _showing: bool = false
	var _laid_size: Vector2 = Vector2.ZERO

	func _init() -> void:
		tier = int(QualityTier.current_tier)

	func refresh_flags() -> void:
		flags = UITokens.tier_flags(tier)
		reduced = UITokens.is_reduced_motion()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()
		queue_redraw()

	func on_pause(show_state: bool) -> void:
		reward_visibility(show_state)
		if show_state:
			apply_layout(size if size.x > 10.0 else Vector2(1280, 720))
			_laid_size = size
		refresh_data()
		if show_state and not _showing:
			_showing = true
			fade_alpha = 0.0 if is_inside_tree() else 1.0
			if reduced or bool(flags.get("flat_panels", false)):
				transition_mode = "fade"
				slide_px = 0.0
			else:
				transition_mode = "slide"
				slide_px = 16.0
				slide_steps += 1
		elif not show_state:
			_showing = false
			visible = false
		queue_redraw()

	func reward_visibility(show_state: bool) -> void:
		visible = show_state
		if show_state and menu != null and is_instance_valid(menu):
			var sp := menu.get_node_or_null("PauseMenu/SettingsPanel") as Control
			if sp != null:
				sp.z_index = 50

	func refresh_data() -> void:
		refresh_flags()
		var gm = null
		if menu != null and is_instance_valid(menu):
			gm = menu.game_manager if "game_manager" in menu else null
		row_labels = ["Resume", "Save and Exit", "Retry from launch", "Help", "Settings"]
		if menu != null and is_instance_valid(menu):
			if menu.btn_resume != null and str(menu.btn_resume.text) != "":
				row_labels[0] = str(menu.btn_resume.text)
			if menu.btn_pause_to_title != null and str(menu.btn_pause_to_title.text) != "":
				row_labels[1] = str(menu.btn_pause_to_title.text)
			if menu.btn_restart_pause != null and str(menu.btn_restart_pause.text) != "":
				row_labels[2] = str(menu.btn_restart_pause.text)
			if menu.btn_controls_pause != null and str(menu.btn_controls_pause.text) != "":
				row_labels[3] = str(menu.btn_controls_pause.text)
			if menu.btn_settings != null and str(menu.btn_settings.text) != "":
				row_labels[4] = str(menu.btn_settings.text)
		var mid := ""
		if gm != null and is_instance_valid(gm):
			if gm.has_method("get_selected_mission_id"):
				mid = str(gm.get_selected_mission_id())
			if gm.has_method("get_active_phase_name"):
				mission_phase = str(gm.get_active_phase_name()).to_upper()
			elif "_active_phase_name" in gm:
				mission_phase = str(gm.get("_active_phase_name")).to_upper()
		var mission: Dictionary = MissionCatalogScript.get_mission(mid) if mid != "" else {}
		if mission.is_empty():
			mission = MissionCatalogScript.get_mission(MissionCatalogScript.get_default_id())
		mission_planet = str(mission.get("planet_id", "earth"))
		if mission_phase == "":
			mission_phase = "PRE-LAUNCH"
		mission_time = "T+00:00"
		if gm != null and is_instance_valid(gm):
			if gm.has_method("get_mission_elapsed"):
				mission_time = UITokens.format_t_plus(float(gm.get_mission_elapsed()))
			elif "mission_elapsed" in gm:
				mission_time = UITokens.format_t_plus(float(gm.get("mission_elapsed")))
			elif gm.get("staging_manager") != null and is_instance_valid(gm.get("staging_manager")):
				var sm = gm.get("staging_manager")
				if "mission_time" in sm:
					mission_time = UITokens.format_t_plus(float(sm.get("mission_time")))
		var warp_txt := "WARP 1×"
		if gm != null and is_instance_valid(gm):
			var sess = gm.get_orbit_session() if gm.has_method("get_orbit_session") else null
			if sess != null:
				warp_txt = "WARP %d×" % int(round(float(sess.warp_multiplier)))
		mode_chips = [
			warp_txt,
			"TIER %s" % QualityTier.tier_label(int(QualityTier.current_tier)).to_upper(),
			"REDUCED MOTION %s" % ("ON" if reduced else "OFF"),
		]

	func apply_layout(vp: Vector2) -> void:
		var w := maxf(320.0, vp.x)
		var h := maxf(200.0, vp.y)
		var compact := vp.x <= 900.0 or vp.y <= 480.0
		sheet_w = minf(360.0, w - 24.0)
		var sh := minf(382.0, h - 8.0) if compact else minf(h - 24.0, 420.0)
		sheet_rect = Rect2((w - sheet_w) * 0.5, (h - sh) * 0.5, sheet_w, sh)
		row_rects.clear()
		var row_h := 88.0
		var gap := 6.0
		var header_h := 68.0 if compact else 84.0
		var x0 := sheet_rect.position.x + 12.0
		var inner_w := sheet_w - 24.0
		var y0 := sheet_rect.position.y + header_h
		# Row 0 full width; rows 1-4 in a 2x2 grid.
		row_rects.append(Rect2(x0, y0, inner_w, row_h))
		var cell_w := (inner_w - gap) * 0.5
		for k in 4:
			var col := k % 2
			var row := k / 2
			row_rects.append(Rect2(x0 + col * (cell_w + gap), y0 + row_h + gap + row * (row_h + gap), cell_w, row_h))
		# Keep the five legacy buttons as transparent 88 px hit targets on the rows.
		if menu != null and is_instance_valid(menu):
			var legacy := [menu.btn_resume, menu.btn_pause_to_title, menu.btn_restart_pause, menu.btn_controls_pause, menu.btn_settings]
			for i in legacy.size():
				var b: Button = legacy[i]
				if b == null or not is_instance_valid(b):
					continue
				if b.get_parent() != self:
					continue
				b.set_anchors_preset(Control.PRESET_TOP_LEFT)
				b.position = (row_rects[i] as Rect2).position
				b.size = (row_rects[i] as Rect2).size

	func _process(delta: float) -> void:
		if size != _laid_size and size.x > 10.0:
			_laid_size = size
			apply_layout(size)
		var pm_visible := false
		if menu != null and is_instance_valid(menu):
			var pm := menu.get_node_or_null("PauseMenu") as Control
			pm_visible = pm != null and pm.visible
		if pm_visible != _showing and (pm_visible or visible):
			on_pause(pm_visible)
		if not visible:
			return
		if fade_alpha < 1.0:
			fade_alpha = minf(1.0, fade_alpha + delta / 0.1)
			queue_redraw()
		if slide_px > 0.0:
			slide_px = maxf(0.0, slide_px - delta * 160.0)
			queue_redraw()

	func _draw() -> void:
		draw_count += 1
		var settings_open := false
		if menu != null and is_instance_valid(menu) and menu.get("settings_panel") != null and is_instance_valid(menu.get("settings_panel")):
			settings_open = (menu.get("settings_panel") as Control).visible
		# Dim scrim #000 @ 0.45 over the frozen scene.
		draw_rect(Rect2(Vector2.ZERO, size), UITokens.SCRIM, true)
		if settings_open:
			return
		var a := clampf(fade_alpha, 0.0, 1.0)
		var rect := sheet_rect
		rect.position.y += slide_px
		var shadow := UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1)
		shadow.shadow_color = Color(0.0, 0.0, 0.0, UITokens.SHADOW_SHEET_ALPHA)
		shadow.shadow_offset = UITokens.SHADOW_SHEET_OFFSET
		draw_style_box(shadow, rect)
		# Header: TYPE_H2 PAUSED + mission strip (badge + phase + T+).
		var compact := size.x <= 900.0 or size.y <= 480.0
		UITokens.draw_text(self, Vector2(rect.position.x + 16.0, rect.position.y + (26.0 if compact else 32.0)), "PAUSED", "h2", Color(UITokens.IVORY.r, UITokens.IVORY.g, UITokens.IVORY.b, a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, UITokens.TRACKING_LABEL)
		var strip_y := rect.position.y + (32.0 if compact else 42.0)
		var badge_s := 24.0 if compact else 28.0
		KitPlanetBadge.draw_badge(self, mission_planet, Rect2(rect.position.x + 16.0, strip_y, badge_s, badge_s))
		var mname := ""
		if menu != null and is_instance_valid(menu) and "game_manager" in menu and menu.game_manager != null and is_instance_valid(menu.game_manager) and menu.game_manager.has_method("get_selected_mission"):
			mname = str((menu.game_manager.get_selected_mission() as Dictionary).get("name", ""))
		if mname == "":
			mname = "MISSION"
		var tx := rect.position.x + (48.0 if compact else 52.0)
		UITokens.draw_text(self, Vector2(tx, strip_y + (11.0 if compact else 12.0)), mname.to_upper(), "label", UITokens.IVORY)
		UITokens.draw_text(self, Vector2(tx, strip_y + (24.0 if compact else 26.0)), "%s · %s" % [mission_phase, mission_time], "micro", UITokens.SAND)
		# 5 icon rows.
		for i in row_rects.size():
			var r: Rect2 = row_rects[i]
			r.position.y += slide_px
			var primary := i == 0
			var bg := UITokens.SOLAR_TINT if primary else UITokens.PANEL_INSET
			var border := Color(UITokens.SOLAR.r, UITokens.SOLAR.g, UITokens.SOLAR.b, 0.85 if primary else 0.4) if primary else UITokens.HAIRLINE
			draw_style_box(UITokens.box(bg, border, int(UITokens.RADIUS_CHIP), 2 if primary else 1), r)
			var icon_col := UITokens.SOLAR if primary else UITokens.SAND
			var icon_s := minf(24.0, r.size.y - 20.0)
			KitIcon.draw_glyph(self, str(row_icons[i]) if i < row_icons.size() else "info", Rect2(r.position.x + 10.0, r.position.y + (r.size.y - icon_s) * 0.5, icon_s, icon_s), icon_col, 1.8)
			var label := str(row_labels[i]) if i < row_labels.size() else ""
			UITokens.draw_text(self, Vector2(r.position.x + 40.0, r.position.y + r.size.y * 0.5 + 4.0), label, "label" if not primary else "body", UITokens.IVORY if primary else UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48.0, UITokens.TRACKING_LABEL if primary else 0.0)
		# Mode chips at the bottom (warp, tier, reduced motion state).
		var chip_y := rect.end.y - 30.0
		var cx := rect.position.x + 12.0
		for chip in mode_chips:
			var txt := str(chip)
			var cw := UITokens.text_width(txt, "micro") + 46.0
			if cx + cw > rect.end.x - 8.0:
				break
			KitStateChip.draw_chip(self, Rect2(cx, chip_y, cw, 22.0), "open", txt, false, "info")
			cx += cw + 4.0

# ============================================================ HELP

class HelpArt extends Control:
	var help = null
	var tier: int = -1
	var flags: Dictionary = {}
	var reduced: bool = false
	var pulse_active: bool = false
	var pulse_static: bool = false
	var pulse_t: float = 0.0
	var pulse_count: int = 0
	var pulse_duration: float = 1.5
	var rail_slide_enabled: bool = true
	var diagram_inset: Rect2 = Rect2()
	var active_rail_cat: String = ""
	var draw_count: int = 0
	var search_icon_drawn: bool = false
	var numbered_dots: int = 0

	func _init() -> void:
		tier = int(QualityTier.current_tier)
		refresh_flags()

	func refresh_flags() -> void:
		flags = UITokens.tier_flags(tier)
		reduced = UITokens.is_reduced_motion()
		rail_slide_enabled = not bool(flags.get("flat_panels", false)) and not reduced
		queue_redraw()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()

	func pulse_highlight() -> void:
		pulse_active = true
		pulse_t = 0.0
		pulse_count += 1
		var flat := bool(flags.get("flat_panels", false)) or reduced
		pulse_static = flat
		pulse_duration = 1.0 if flat else 1.5

	func _process(delta: float) -> void:
		if not pulse_active or not is_visible_in_tree():
			return
		pulse_t += delta
		if pulse_t >= pulse_duration:
			pulse_active = false
		queue_redraw()

	func _draw() -> void:
		draw_count += 1
		if help == null or not is_instance_valid(help):
			return
		var o := get_global_rect().position
		# Search field icon (left of the existing LineEdit).
		search_icon_drawn = false
		var se: Control = help.get("_search_edit")
		if se != null and is_instance_valid(se) and se.is_visible_in_tree():
			var sr := Rect2(se.get_global_rect().position - o, se.get_global_rect().size)
			KitIcon.draw_glyph(self, "search", Rect2(sr.position.x + 8.0, sr.position.y + (sr.size.y - 16.0) * 0.5, 16.0, 16.0), UITokens.MUTED, 1.6)
			search_icon_drawn = true
		# Left category rail: icon + label, active has 2 px solar left bar + 6 % tint. Low drops rail slide.
		var cat_buttons: Dictionary = help.get("_category_buttons") if help.get("_category_buttons") != null else {}
		var bar_buttons: Dictionary = help.get("_category_bar_buttons") if help.get("_category_bar_buttons") != null else {}
		var cats := HelpContentScript.CATEGORIES
		var cat_icons := {"Quick Start": "play", "Controls": "move", "Flight": "rocket", "Building": "tank", "Reference": "info"}
		for cat in cats:
			var b: Button = cat_buttons.get(cat) as Button
			if b != null and is_instance_valid(b) and b.is_visible_in_tree():
				var r := Rect2(b.get_global_rect().position - o, b.get_global_rect().size)
				var active := str(help.get("current_category")) == str(cat)
				if active:
					active_rail_cat = str(cat)
					draw_rect(Rect2(r.position.x, r.position.y, 2.0, r.size.y), UITokens.SOLAR, true)
					draw_rect(r, UITokens.SOLAR_TINT, true)
				var glyph := str(cat_icons.get(cat, "info"))
				var cat_col := UITokens.SOLAR if active else UITokens.SAND
				KitIcon.draw_glyph(self, glyph, Rect2(r.position.x + 6.0, r.position.y + (r.size.y - 16.0) * 0.5, 16.0, 16.0), cat_col, 1.6)
				UITokens.draw_text(self, Vector2(r.position.x + 28.0, r.position.y + r.size.y * 0.5 + 4.0), str(cat), "micro", cat_col, HORIZONTAL_ALIGNMENT_LEFT, maxf(20.0, r.size.x - 32.0))
			# Compact tab bar: draw icon + label over the hidden-text buttons.
			var bb: Button = bar_buttons.get(cat) as Button
			if bb != null and is_instance_valid(bb) and bb.is_visible_in_tree():
				var br := Rect2(bb.get_global_rect().position - o, bb.get_global_rect().size)
				var b_active := str(help.get("current_category")) == str(cat)
				var b_col := UITokens.SOLAR if b_active else UITokens.SAND
				var b_glyph := str(cat_icons.get(cat, "info"))
				KitIcon.draw_glyph(self, b_glyph, Rect2(br.position.x + 8.0, br.position.y + (br.size.y - 16.0) * 0.5, 16.0, 16.0), b_col, 1.6)
				UITokens.draw_text(self, Vector2(br.position.x + 28.0, br.position.y + br.size.y * 0.5 + 4.0), str(cat), "micro", b_col, HORIZONTAL_ALIGNMENT_LEFT, maxf(20.0, br.size.x - 32.0))
		# Diagram 96 px inset frame.
		var diag: Control = help.get("_diagram")
		if diag != null and is_instance_valid(diag) and diag.is_visible_in_tree():
			var dr := Rect2(diag.get_global_rect().position - o, diag.get_global_rect().size)
			diagram_inset = Rect2(dr.position.x, dr.position.y, dr.size.x, minf(96.0, dr.size.y))
			draw_style_box(UITokens.box(Color(0, 0, 0, 0), UITokens.HAIRLINE, 8, 1), dr.grow(-1.0))
		# Article step cards: numbered step dots + step chips.
		numbered_dots = 0
		var steps: VBoxContainer = help.get("_reader_steps")
		if steps != null and is_instance_valid(steps):
			for i in steps.get_child_count():
				var card := steps.get_child(i) as Control
				if card == null or not is_instance_valid(card) or not card.is_visible_in_tree():
					continue
				var cr := Rect2(card.get_global_rect().position - o, card.get_global_rect().size)
				# Only prose step cards have a Num label; table rows keep their cells.
				if card.find_child("Num", true, false) == null:
					continue
				var c := Vector2(cr.position.x + 20.0, cr.position.y + 18.0)
				draw_circle(c, 7.5, UITokens.PANEL_INSET)
				draw_arc(c, 7.5, 0.0, TAU, 18, UITokens.SOLAR, 1.2, true)
				UITokens.draw_text(self, Vector2(c.x - 7.5, c.y + 4.0), str(i + 1), "micro", UITokens.SOLAR, HORIZONTAL_ALIGNMENT_CENTER, 15.0)
				numbered_dots += 1
		# Deep-link pulse: solar outline around the target reader title/card.
		if pulse_active:
			var target: Control = help.get("_reader_title")
			if target == null or not is_instance_valid(target) or not target.is_visible_in_tree():
				target = help.get("_diagram")
			if target != null and is_instance_valid(target):
				var tr0 := Rect2(target.get_global_rect().position - o, target.get_global_rect().size)
				var tr := Rect2(tr0.position.x - 4.0, tr0.position.y - 2.0, tr0.size.x + 8.0, tr0.size.y + 4.0)
				var alpha := 0.85
				if not pulse_static:
					var prog := clampf(pulse_t / maxf(0.01, pulse_duration), 0.0, 1.0)
					alpha = 0.25 + 0.6 * (0.5 + 0.5 * sin(prog * TAU * 3.0)) * (1.0 - prog * 0.3)
				draw_style_box(UITokens.box(Color(0, 0, 0, 0), Color(UITokens.SOLAR.r, UITokens.SOLAR.g, UITokens.SOLAR.b, alpha), 10, 2), tr)
		# No-match category chips.
		var nm: Label = help.get("_lbl_no_match")
		var cats_lbl: Label = help.get("_lbl_categories")
		if nm != null and is_instance_valid(nm) and nm.visible:
			var base_r := Rect2(nm.get_global_rect().position - o, nm.get_global_rect().size)
			var cx := base_r.position.x
			var cy := base_r.end.y + 8.0
			if cats_lbl != null and is_instance_valid(cats_lbl) and cats_lbl.visible:
				cx = (cats_lbl.get_global_rect().position.x - o.x)
				cy = (cats_lbl.get_global_rect().end.y - o.y) + 6.0
			for cat in cats:
				var cw := UITokens.text_width(str(cat), "micro") + 18.0
				KitStateChip.draw_chip(self, Rect2(cx, cy, cw, 22.0), "open", str(cat), false, "info")
				cx += cw + 4.0

class HangarIconLayer extends Control:
	var art = null
	func _draw() -> void:
		if art != null and is_instance_valid(art):
			art.draw_icons(self)

class HangarArt extends Control:
	func _r14_rect(c: Control) -> Rect2:
		if c == null or not is_instance_valid(c):
			return Rect2()
		var o := get_global_rect().position
		return Rect2(c.get_global_rect().position - o, c.get_global_rect().size)
	var builder = null
	var tier: int = -1
	var flags: Dictionary = {}
	var reduced: bool = false
	var telemetry: KitTelemetryStrip = null
	var btn_enter_editor: Button = null
	var btn_mission_board: Button = null
	var btn_back: Button = null
	var flight_check_state: String = "done"
	var flight_check_text: String = "Ready"
	var flight_state: String = "done"
	var preview_rect: Rect2 = Rect2()
	var layout_done: bool = false
	var draw_count: int = 0
	var room_lights: int = 2
	var preflight = null
	var _stats_key: String = ""
	var _laid_size: Vector2 = Vector2.ZERO
	var icon_layer: Control = null

	func _init() -> void:
		tier = int(QualityTier.current_tier)
		refresh_flags()

	func refresh_flags() -> void:
		flags = UITokens.tier_flags(tier)
		reduced = UITokens.is_reduced_motion()
		if telemetry != null:
			telemetry.tier = tier
			telemetry.queue_redraw()
		room_lights = 1 if tier == QualityTier.Tier.LOW else 2
		queue_redraw()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()
		schedule_stats()
		layout_now()

	func ensure_nodes() -> void:
		if telemetry == null:
			telemetry = KitTelemetryStrip.new([{"label": "DELTA-V", "value": "--", "unit": "m/s"}, {"label": "TWR", "value": "--"}, {"label": "MASS", "value": "--", "unit": "t"}], false)
			telemetry.name = "R14HangarTelemetry"
			telemetry.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(telemetry)
			btn_enter_editor = _make_ghost_button("R14EnterEditor", "ENTER EDITOR")
			add_child(btn_enter_editor)
			btn_enter_editor.pressed.connect(_on_enter_editor)
			btn_mission_board = _make_ghost_button("R14MissionBoard", "MISSION")
			add_child(btn_mission_board)
			btn_mission_board.pressed.connect(_on_mission_board)
			btn_back = _make_ghost_button("R14HangarBack", "BACK")
			btn_back.custom_minimum_size = Vector2(88.0, 88.0)
			btn_back.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			for sty_name in ["normal", "hover", "pressed"]:
				var sb := btn_back.get_theme_stylebox(sty_name)
				if sb is StyleBoxFlat:
					var dup := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
					dup.content_margin_left = 36.0
					dup.content_margin_right = 10.0
					btn_back.add_theme_stylebox_override(sty_name, dup)
			add_child(btn_back)
			btn_back.pressed.connect(_on_back)
			icon_layer = HangarIconLayer.new()
			icon_layer.name = "R14HangarIcons"
			icon_layer.art = self
			icon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(icon_layer)
			icon_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _make_ghost_button(node_name: String, label: String) -> Button:
		var b := Button.new()
		b.name = node_name
		b.text = label
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.custom_minimum_size = Vector2(120.0, 88.0)
		b.clip_text = true
		b.add_theme_font_override("font", UITokens.role_font("label", UITokens.TRACKING_LABEL))
		b.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
		b.add_theme_color_override("font_color", UITokens.IVORY)
		b.add_theme_stylebox_override("normal", UITokens.box(Color(UITokens.PANEL_BASE.r, UITokens.PANEL_BASE.g, UITokens.PANEL_BASE.b, 0.86), UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1))
		b.add_theme_stylebox_override("hover", UITokens.box(UITokens.PANEL_RAISED, UITokens.STROKE_STRONG, int(UITokens.RADIUS_CHIP), 1))
		b.add_theme_stylebox_override("pressed", UITokens.box(UITokens.PANEL_RAISED, UITokens.SOLAR, int(UITokens.RADIUS_CHIP), 2))
		return b

	func _on_back() -> void:
		if builder != null and is_instance_valid(builder) and builder.has_method("close_builder"):
			builder.close_builder()

	func _on_enter_editor() -> void:
		if builder == null or not is_instance_valid(builder):
			return
		if builder.has_method("close_hangar"):
			builder.close_hangar()
		if not builder.has_method("open_slot_palette"):
			return
		var cat := "booster_engine"
		var d = builder.get_current_design() if builder.has_method("get_current_design") else null
		if d != null:
			for c in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
				if str(d.get_slot_id(c)) == "":
					cat = c
					break
		builder.open_slot_palette(cat)

	func _on_mission_board() -> void:
		if preflight != null and is_instance_valid(preflight):
			if preflight.visible:
				preflight.close()
			else:
				preflight.open()

	func schedule_stats() -> void:
		call_deferred("refresh_stats")

	func refresh_stats() -> void:
		ensure_nodes()
		if builder == null or not is_instance_valid(builder):
			return
		var ev: Dictionary = builder.get("_last_eval") if builder.get("_last_eval") != null else {}
		var design: RocketDesign = builder.get_current_design() as RocketDesign if builder.has_method("get_current_design") else null
		var dv: float = float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else (design.stack_delta_v() if design != null else 0.0)
		var twr: float = float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else (design.twr(9.80665) if design != null else 0.0)
		var mass: float = float(ev.get("wet_mass_kg", 0.0)) if not ev.is_empty() else (design.stack_wet_mass_kg() if design != null else 0.0)
		var key := "%.0f:%.2f:%.0f" % [dv, twr, mass]
		if key != _stats_key:
			_stats_key = key
			telemetry.set_cells([
				{"label": "DELTA-V", "value": UITokens.format_int(int(round(dv))), "unit": "m/s", "state": ""},
				{"label": "TWR", "value": "%.2f" % twr, "state": "done" if twr >= 1.05 else "warning"},
				{"label": "MASS", "value": "%.0f" % (mass / 1000.0), "unit": "t", "state": ""},
			])
		compute_flight_check()
		layout_now()
		queue_redraw()

	func compute_flight_check() -> Dictionary:
		var rows: Array = []
		if builder != null and is_instance_valid(builder) and builder.has_method("flight_check_rows"):
			rows = builder.flight_check_rows()
		var warnings := 0
		var blocked := false
		for raw in rows:
			var row: Dictionary = raw
			if str(row.get("state", "pass")) == "fail":
				blocked = true
			elif str(row.get("state", "pass")) == "warn":
				warnings += 1
		if blocked:
			flight_state = "fail"
			flight_check_state = "fail"
			flight_check_text = "Blocked"
		elif warnings > 0:
			flight_state = "warning"
			flight_check_state = "warning"
			flight_check_text = "%d warning%s" % [warnings, "" if warnings == 1 else "s"]
		else:
			flight_state = "done"
			flight_check_state = "done"
			flight_check_text = "Ready"
		return {"state": flight_check_state, "text": flight_check_text, "rows": rows, "blocked": blocked, "warnings": warnings}

	func layout_now() -> void:
		ensure_nodes()
		if builder == null or not is_instance_valid(builder):
			return
		var vp := size
		if vp.x < 10.0 or vp.y < 10.0:
			vp = Vector2(1280, 720)
		var compact := vp.x <= 900.0 or vp.y <= 480.0
		if compact:
			preview_rect = Rect2(24.0, 96.0, vp.x - 48.0, vp.y - 196.0)
		else:
			preview_rect = Rect2(120.0, 100.0, vp.x - 240.0, vp.y - 216.0)
		telemetry.set_phone(compact)
		if compact:
			telemetry.position = Vector2(24.0, vp.y - 56.0)
			telemetry.size = Vector2(320.0, 48.0)
		else:
			telemetry.position = Vector2(120.0, vp.y - 100.0)
			telemetry.size = Vector2(320.0, 64.0)
		if btn_back != null:
			btn_back.position = Vector2(8.0, 8.0) if compact else Vector2(12.0, 12.0)
			btn_back.size = Vector2(88.0, 88.0)
		if btn_mission_board != null:
			btn_mission_board.position = Vector2(108.0, 8.0) if compact else Vector2(112.0, 12.0)
			btn_mission_board.size = Vector2(128.0, 88.0)
		if btn_enter_editor != null:
			btn_enter_editor.position = Vector2(vp.x - 152.0, vp.y - 96.0) if compact else Vector2(vp.x - 168.0, vp.y - 114.0)
			btn_enter_editor.size = Vector2(128.0, 88.0)
		var prev = builder.get("_preview")
		if prev != null and is_instance_valid(prev) and prev.get_parent() == self:
			prev.set_anchors_preset(Control.PRESET_TOP_LEFT)
			prev.position = preview_rect.position
			prev.size = preview_rect.size
			prev.visible = true
		if icon_layer != null and is_instance_valid(icon_layer):
			icon_layer.queue_redraw()
		layout_done = true
		queue_redraw()

	func _process(_delta: float) -> void:
		if visible and (not layout_done or size != _laid_size):
			_laid_size = size
			layout_now()

	func _draw() -> void:
		draw_count += 1
		if preview_rect.size.x < 40.0:
			return
		# Opaque hangar sheet: hides the legacy builder panels underneath.
		draw_rect(Rect2(Vector2.ZERO, size), UITokens.PANEL_BASE, true)
		var r := preview_rect
		draw_style_box(UITokens.box(Color(0, 0, 0, 0), UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1), r.grow(4.0))
		if bool(flags.get("flat_panels", false)):
			# Low: baked interior plate instead of a full room, one light.
			draw_rect(r, UITokens.PANEL_INSET, true)
		else:
			# Framed stand: floor ring + gantry around the 3D preview.
			var c := Vector2(r.position.x + r.size.x * 0.5, r.end.y - 22.0)
			var rx := minf(r.size.x * 0.34, 120.0)
			var ry := minf(16.0, r.size.y * 0.08)
			var ring_pts := PackedVector2Array()
			for i in 33:
				var a := TAU * float(i) / 32.0
				ring_pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
			draw_polyline(ring_pts, UITokens.SAND, 1.4, true)
			draw_arc(c, rx * 0.82, 0.0, TAU, 28, Color(UITokens.HAIRLINE.r, UITokens.HAIRLINE.g, UITokens.HAIRLINE.b, 0.8), 1.0, true)
			# Gantry: two verticals + top crossbeam + diagonal braces.
			var gx0 := r.position.x + 8.0
			var gx1 := r.end.x - 8.0
			var gy0 := r.position.y + 6.0
			draw_line(Vector2(gx0, gy0), Vector2(gx0, r.end.y - 10.0), UITokens.HAIRLINE, 1.0, true)
			draw_line(Vector2(gx1, gy0), Vector2(gx1, r.end.y - 10.0), UITokens.HAIRLINE, 1.0, true)
			draw_line(Vector2(gx0, gy0), Vector2(gx1, gy0), UITokens.HAIRLINE, 1.0, true)
			draw_line(Vector2(gx0, gy0 + 18.0), Vector2(gx0 + 22.0, gy0), UITokens.HAIRLINE, 1.0, true)
			draw_line(Vector2(gx1, gy0 + 18.0), Vector2(gx1 - 22.0, gy0), UITokens.HAIRLINE, 1.0, true)
		# Flight check chip top-right (clear of Back / Mission / Enter Editor).
		KitStateChip.draw_chip(self, Rect2(size.x - 180.0, 12.0, 160.0, 24.0), flight_state, "Flight: " + flight_check_text, false)

	func draw_icons(canvas: CanvasItem) -> void:
		if btn_mission_board != null:
			var mb := Rect2(btn_mission_board.position, btn_mission_board.size)
			KitIcon.draw_glyph(canvas, "planet", Rect2(mb.position.x + 10.0, mb.position.y + 35.0, 18.0, 18.0), UITokens.SOLAR, 1.6)
		if btn_back != null:
			KitIcon.draw_glyph(canvas, "undo", Rect2(btn_back.position.x + 10.0, btn_back.position.y + 35.0, 18.0, 18.0), UITokens.SOLAR, 1.6)

	func estimated_draw_calls() -> int:
		var n := 1
		if telemetry != null and telemetry.visible:
			n += int(telemetry.estimated_draw_calls())
		return n

static func attach_hangar_preflight(builder):
	var h = attach_hangar(builder)
	var p = attach_preflight(builder)
	h.preflight = p
	return {"hangar": h, "preflight": p}

# ============================================================ PREFLIGHT

class PreflightContent extends Control:
	var art = null
	func _draw() -> void:
		if art != null:
			art.draw_content(self)

class PreflightArt extends Control:
	var builder = null
	var tier: int = -1
	var flags: Dictionary = {}
	var reduced: bool = false
	var compact: bool = false
	var planet_badge: KitPlanetBadge = null
	var orbit_diagram: KitOrbitDiagram = null
	var telemetry: KitTelemetryStrip = null
	var dv_bar: KitBarGauge = null
	var twr_bar: KitBarGauge = null
	var check_panels: Array = []
	var content: PreflightContent = null
	var launch_btn: Button = null
	var edit_btn: Button = null
	var fix_btn: Button = null
	var close_btn: Button = null
	var check_rows: Array = []
	var blocked: bool = false
	var block_reason: String = ""
	var primary_fix_slot: String = ""
	var launch_disabled: bool = false
	var reason_chip: String = ""
	var mission_rect: Rect2 = Rect2()
	var rocket_rect: Rect2 = Rect2()
	var rocket_profile_stage_bands: int = 0
	var draw_count: int = 0
	var state_chip: KitStateChip = null
	var _built: bool = false
	var _laid_size: Vector2 = Vector2.ZERO

	func _init() -> void:
		tier = int(QualityTier.current_tier)
		refresh_flags()

	func refresh_flags() -> void:
		flags = UITokens.tier_flags(tier)
		reduced = UITokens.is_reduced_motion()
		if orbit_diagram != null:
			orbit_diagram.set_animated(tier != QualityTier.Tier.LOW)
		for p in check_panels:
			if is_instance_valid(p) and p.has_method("set_tier"):
				p.set_tier(tier)
		if dv_bar != null:
			dv_bar.queue_redraw()
		queue_redraw()

	func apply_tier(p_tier: int) -> void:
		tier = int(p_tier)
		refresh_flags()
		reflow()

	func ensure_nodes() -> void:
		if _built:
			return
		_built = true
		planet_badge = KitPlanetBadge.new("earth", 40.0, true)
		planet_badge.name = "R14PreflightBadge"
		add_child(planet_badge)
		orbit_diagram = KitOrbitDiagram.new()
		orbit_diagram.name = "R14PreflightOrbit"
		add_child(orbit_diagram)
		telemetry = KitTelemetryStrip.new([{"label": "DELTA-V", "value": "--"}, {"label": "TWR", "value": "--"}, {"label": "BURN", "value": "--"}], false)
		telemetry.name = "R14PreflightTelemetry"
		add_child(telemetry)
		dv_bar = KitBarGauge.new(0.0, UITokens.SOLAR, "")
		dv_bar.name = "R14PreflightDVBar"
		dv_bar.thresholds = [0.9524, 1.0]
		dv_bar.show_value = false
		add_child(dv_bar)
		twr_bar = KitBarGauge.new(0.0, UITokens.PHOSPHOR, "")
		twr_bar.name = "R14PreflightTWRBar"
		twr_bar.thresholds = [1.0 / 1.5, 1.2 / 1.5]
		twr_bar.show_value = false
		add_child(twr_bar)
		for i in 5:
			var panel := KitPanelV2.new("", false, "rest")
			panel.name = "R14CheckPanel_%d" % i
			add_child(panel)
			check_panels.append(panel)
		close_btn = _mk_button("R14PreflightClose", "CLOSE", false)
		add_child(close_btn)
		close_btn.pressed.connect(close)
		edit_btn = _mk_button("R14PreflightEdit", "EDIT", false)
		add_child(edit_btn)
		edit_btn.pressed.connect(close)
		fix_btn = _mk_button("R14PreflightFix", "FIX", false)
		add_child(fix_btn)
		fix_btn.pressed.connect(_on_fix)
		launch_btn = _mk_button("R14PreflightLaunch", "LAUNCH", true)
		add_child(launch_btn)
		launch_btn.pressed.connect(_on_launch)
		content = PreflightContent.new()
		content.art = self
		content.name = "R14PreflightContent"
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(content)
		# Move navigation buttons above content canvas.
		move_child(close_btn, get_child_count() - 1)
		move_child(edit_btn, get_child_count() - 1)
		move_child(fix_btn, get_child_count() - 1)
		move_child(launch_btn, get_child_count() - 1)

	func _mk_button(node_name: String, label: String, primary: bool) -> Button:
		var b := Button.new()
		b.name = node_name
		b.text = label
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.custom_minimum_size = Vector2(88.0, 88.0)
		b.clip_text = true
		b.add_theme_font_override("font", UITokens.role_font("label", UITokens.TRACKING_LABEL))
		b.add_theme_font_size_override("font_size", UITokens.TYPE_LABEL)
		b.add_theme_color_override("font_color", UITokens.BG_DEEP if primary else UITokens.IVORY)
		b.add_theme_color_override("font_hover_color", UITokens.BG_DEEP if primary else UITokens.IVORY)
		b.add_theme_color_override("font_disabled_color", UITokens.MUTED)
		if primary:
			b.add_theme_stylebox_override("normal", UITokens.box(UITokens.SOLAR, UITokens.SOLAR, int(UITokens.RADIUS_CHIP), 1))
			b.add_theme_stylebox_override("hover", UITokens.box(UITokens.SOLAR_BRIGHT, UITokens.SOLAR_BRIGHT, int(UITokens.RADIUS_CHIP), 1))
			b.add_theme_stylebox_override("pressed", UITokens.box(UITokens.SOLAR_BRIGHT, UITokens.SOLAR_BRIGHT, int(UITokens.RADIUS_CHIP), 1))
			b.add_theme_stylebox_override("disabled", UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1))
		else:
			b.add_theme_stylebox_override("normal", UITokens.box(UITokens.PANEL_INSET, UITokens.HAIRLINE, int(UITokens.RADIUS_CHIP), 1))
			b.add_theme_stylebox_override("hover", UITokens.box(UITokens.PANEL_RAISED, UITokens.STROKE_STRONG, int(UITokens.RADIUS_CHIP), 1))
			b.add_theme_stylebox_override("pressed", UITokens.box(UITokens.PANEL_RAISED, UITokens.STROKE_STRONG, int(UITokens.RADIUS_CHIP), 1))
		return b

	func open() -> void:
		ensure_nodes()
		visible = true
		sync()
		reflow()
		queue_redraw()

	func close() -> void:
		visible = false

	func is_open() -> bool:
		return visible

	func sync() -> void:
		ensure_nodes()
		check_rows = []
		if builder == null or not is_instance_valid(builder):
			return
		refresh_flags()
		var design: RocketDesign = builder.get_current_design() as RocketDesign if builder.has_method("get_current_design") else null
		var ev: Dictionary = builder.get("_last_eval") if builder.get("_last_eval") != null else {}
		var gravity := 9.80665
		var planet_id := "earth"
		var mission: Dictionary = {}
		planet_id = str(builder.get("_selected_world_id")) if str(builder.get("_selected_world_id")) != "" else "earth"
		var gm = builder.get("game_manager")
		if gm != null and is_instance_valid(gm):
			if gm.has_method("get_selected_mission_id"):
				mission = MissionCatalogScript.get_mission(str(gm.get_selected_mission_id()))
			elif gm.has_method("get_selected_mission"):
				mission = gm.get_selected_mission()
			if mission.is_empty():
				mission = MissionCatalogScript.get_mission(MissionCatalogScript.get_default_id())
		else:
			mission = MissionCatalogScript.get_mission(MissionCatalogScript.get_default_id())
		if not mission.is_empty():
			planet_id = str(mission.get("planet_id", planet_id))
		var planet: Dictionary = PlanetCatalogScript.get_planet(planet_id)
		gravity = maxf(0.01, float(planet.get("surface_gravity", 9.80665)))
		planet_badge.set_planet(planet_id)
		orbit_diagram.set_colors((planet.get("accent", UITokens.ICE) as Color) if planet.has("accent") else UITokens.ICE)
		orbit_diagram.transfer_color = UITokens.SOLAR
		var wi: int = maxi(0, RocketMathScript.world_index(planet_id))
		if design != null:
			var complete: bool = design.is_complete() if design.has_method("is_complete") else false
			if complete:
				check_rows.append({"id": "stack", "label": "STACK", "state": "pass", "text": "Complete", "slot": ""})
			else:
				var missing := str(builder.get_missing_summary()) if builder.has_method("get_missing_summary") else "missing parts"
				check_rows.append({"id": "stack", "label": "STACK", "state": "fail", "text": "Missing " + missing, "slot": _first_missing_slot(design)})
			var sel: bool = ProgressionScript.design_selectable(design) if complete else false
			if complete:
				if sel:
					check_rows.append({"id": "parts", "label": "PARTS", "state": "pass", "text": "Unlocked", "slot": ""})
				else:
					check_rows.append({"id": "parts", "label": "PARTS", "state": "fail", "text": "Locked part installed", "slot": _first_locked_slot(design)})
			var twr: float = float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else (design.twr(gravity) if design != null and design.has_method("twr") else 0.0)
			var rec := RocketMathScript.world_rec_twr(wi) if wi >= 0 else 1.2
			var twr_min := 1.05
			var twr_state := "pass"
			var twr_text := "%.2f liftoff" % twr
			if complete:
				if twr < twr_min:
					twr_state = "fail"
					twr_text = "TWR %.2f below %.2f" % [twr, twr_min]
				elif twr < rec:
					twr_state = "warn"
					twr_text = "TWR %.2f under %.2f" % [twr, rec]
			else:
				twr_state = "warn"
				twr_text = "TWR %.2f" % twr
			check_rows.append({"id": "twr", "label": "LIFTOFF TWR", "state": twr_state, "text": twr_text, "slot": "booster_engine"})
			var dv_carried: float = float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else (design.stack_delta_v() if design != null else 0.0)
			var dv_needed: float = float(ev.get("orbit_required", 0.0)) if not ev.is_empty() else 0.0
			var dv_state := "pass"
			var dv_text := "%s / %s m/s" % [UITokens.format_int(int(round(dv_carried))), UITokens.format_int(int(round(dv_needed)))]
			if complete and not ev.is_empty() and not bool(ev.get("orbit_ok", false)):
				dv_state = "warn"
				dv_text = "Short of %s m/s" % UITokens.format_int(int(round(dv_needed)))
			check_rows.append({"id": "dv", "label": "DELTA-V", "state": dv_state, "text": dv_text, "slot": "booster_tank"})
			var m_block := ""
			if gm != null and is_instance_valid(gm) and complete and sel and gm.has_method("get_launch_block_reason"):
				m_block = str(gm.get_launch_block_reason())
			if m_block == "" and gm != null and is_instance_valid(gm) and complete and sel and gm.has_method("get_mission_block_reason"):
				m_block = str(gm.get_mission_block_reason())
			if complete and sel:
				if m_block != "":
					check_rows.append({"id": "mission", "label": "MISSION", "state": "fail", "text": m_block, "slot": "ship_tank"})
				else:
					check_rows.append({"id": "mission", "label": "MISSION", "state": "pass", "text": "Compatible", "slot": ""})
		blocked = false
		primary_fix_slot = ""
		block_reason = ""
		for raw in check_rows:
			var row: Dictionary = raw
			if str(row.get("state", "")) == "fail":
				blocked = true
				if block_reason == "":
					block_reason = str(row.get("text", ""))
				if primary_fix_slot == "":
					primary_fix_slot = str(row.get("slot", ""))
		if not blocked:
			block_reason = ""
		launch_disabled = blocked
		reason_chip = block_reason
		# Telemetry cells: delta-v carried vs needed (bar with requirement + 5% reserve ticks), TWR, burn time.
		var carried := float(ev.get("total_ideal_payload", 0.0)) if not ev.is_empty() else 0.0
		var needed := float(ev.get("orbit_required", 0.0)) if not ev.is_empty() else 0.0
		var ratio := clampf(carried / maxf(1.0, needed * 1.05), 0.0, 1.0) if needed > 0.0 else 0.0
		var twr_now := float(ev.get("twr_launch", 0.0)) if not ev.is_empty() else 0.0
		var burn := float(ev.get("burn1_s", 0.0)) + float(ev.get("burn2_s", 0.0)) if not ev.is_empty() else 0.0
		telemetry.set_cells([
			{"label": "DELTA-V", "value": UITokens.format_int(int(round(carried))), "unit": "m/s", "ratio": ratio, "state": "done" if not blocked else "warning"},
			{"label": "TWR", "value": "%.2f" % twr_now, "state": "done" if twr_now >= 1.05 else "fail"},
			{"label": "BURN", "value": "%.0f" % burn, "unit": "s", "state": ""},
		])
		if dv_bar != null:
			dv_bar.set_ratio(ratio, true, false)
		if twr_bar != null:
			twr_bar.set_ratio(clampf(twr_now / 1.5, 0.0, 1.0), true, false)
		# Check row panels.
		for i in check_panels.size():
			var p: KitPanelV2 = check_panels[i]
			if i < check_rows.size():
				p.visible = true
				var st := str((check_rows[i] as Dictionary).get("state", "pass"))
				p.set_state("done" if st == "pass" else ("warning" if st == "warn" else "fail"))
			else:
				p.visible = false
		if launch_btn != null:
			launch_btn.disabled = launch_disabled
		if fix_btn != null:
			fix_btn.visible = blocked
		reflow()
		if content != null:
			content.queue_redraw()
		queue_redraw()

	func _first_missing_slot(design) -> String:
		if design == null:
			return ""
		for c in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
			if str(design.get_slot_id(c)) == "":
				return c
		return ""

	func _first_locked_slot(design) -> String:
		if design == null:
			return ""
		for c in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
			var pid := str(design.get_slot_id(c))
			if pid != "" and not ProgressionScript.part_selectable(pid):
				return c
		return ""

	func reflow() -> void:
		if not _built:
			return
		var vp := size
		if vp.x < 10.0 or vp.y < 10.0:
			vp = Vector2(1280, 720)
		compact = vp.x <= 900.0 or vp.y <= 480.0
		if compact:
			mission_rect = Rect2(8.0, 8.0, vp.x - 16.0, 100.0)
			rocket_rect = Rect2(8.0, 116.0, vp.x - 16.0, vp.y - 124.0)
		else:
			mission_rect = Rect2(12.0, 12.0, 623.0, vp.y - 24.0)
			rocket_rect = Rect2(645.0, 12.0, 623.0, vp.y - 24.0)
		# Mission column children.
		if compact:
			planet_badge.position = Vector2(mission_rect.position.x + 12.0, mission_rect.position.y + 10.0)
			planet_badge.set_badge_size(28.0)
			orbit_diagram.position = Vector2(mission_rect.end.x - 192.0, mission_rect.position.y + 8.0)
			orbit_diagram.size = Vector2(180.0, 56.0)
		else:
			planet_badge.position = Vector2(mission_rect.position.x + 12.0, mission_rect.position.y + 14.0)
			planet_badge.set_badge_size(40.0)
			orbit_diagram.position = Vector2(mission_rect.position.x + 12.0, mission_rect.position.y + 98.0)
			orbit_diagram.size = Vector2(280.0, 160.0)
		orbit_diagram.custom_minimum_size = orbit_diagram.size
		# Rocket column children.
		telemetry.set_phone(compact)
		if compact:
			# Start right of the rocket name so the header text never sits under the strip.
			var col_x := 236.0
			var col_w := maxf(160.0, rocket_rect.end.x - 108.0 - col_x)
			telemetry.position = Vector2(col_x, 126.0)
			telemetry.size = Vector2(col_w, 48.0)
			dv_bar.position = Vector2(col_x, 178.0)
			dv_bar.size = Vector2(col_w - 48.0, 10.0)
			twr_bar.position = Vector2(col_x, 193.0)
			twr_bar.size = Vector2(col_w - 48.0, 10.0)
			for i in check_panels.size():
				var p: KitPanelV2 = check_panels[i]
				p.custom_minimum_size = Vector2(80.0, 14.0)
				p.radius = 4.0
				p.position = Vector2(col_x, 208.0 + i * 15.0)
				p.size = Vector2(col_w, 14.0)
			close_btn.position = Vector2(rocket_rect.end.x - 108.0, rocket_rect.position.y + 4.0)
			close_btn.size = Vector2(88.0, 88.0)
			edit_btn.position = Vector2(rocket_rect.position.x + 12.0, rocket_rect.position.y + 170.0)
			edit_btn.size = Vector2(104.0, 88.0)
			fix_btn.position = Vector2(edit_btn.position.x + 112.0, edit_btn.position.y)
			fix_btn.size = Vector2(96.0, 88.0)
			launch_btn.position = Vector2(rocket_rect.end.x - 144.0, edit_btn.position.y)
			launch_btn.size = Vector2(132.0, 88.0)
		else:
			telemetry.position = Vector2(855.0, 116.0)
			telemetry.size = Vector2(397.0, 64.0)
			dv_bar.position = Vector2(855.0, 188.0)
			dv_bar.size = Vector2(360.0, 10.0)
			twr_bar.position = Vector2(855.0, 203.0)
			twr_bar.size = Vector2(360.0, 10.0)
			for i in check_panels.size():
				var p2: KitPanelV2 = check_panels[i]
				p2.custom_minimum_size = Vector2(80.0, 32.0)
				p2.radius = 10.0
				p2.position = Vector2(855.0, 224.0 + i * 36.0)
				p2.size = Vector2(397.0, 32.0)
			close_btn.position = Vector2(rocket_rect.end.x - 104.0, rocket_rect.position.y + 8.0)
			close_btn.size = Vector2(88.0, 88.0)
			edit_btn.position = Vector2(rocket_rect.position.x + 16.0, rocket_rect.position.y + 592.0)
			edit_btn.size = Vector2(120.0, 88.0)
			fix_btn.position = Vector2(edit_btn.position.x + 130.0, edit_btn.position.y)
			fix_btn.size = Vector2(112.0, 88.0)
			launch_btn.position = Vector2(rocket_rect.end.x - 156.0, edit_btn.position.y)
			launch_btn.size = Vector2(128.0, 88.0)
		if content != null:
			content.position = Vector2.ZERO
			content.size = size
		queue_redraw()

	func _process(_delta: float) -> void:
		if visible and size != _laid_size and size.x > 10.0:
			_laid_size = size
			reflow()

	func _on_fix() -> void:
		if builder == null or not is_instance_valid(builder):
			return
		close()
		if primary_fix_slot != "" and builder.has_method("open_slot_palette"):
			builder.open_slot_palette(primary_fix_slot)

	func _on_launch() -> void:
		if launch_disabled or builder == null or not is_instance_valid(builder):
			return
		var parent = builder.get_parent()
		if parent != null and parent.has_method("_on_launch_pressed"):
			close()
			parent._on_launch_pressed()

	func _draw() -> void:
		draw_count += 1
		# Opaque sheet behind the two columns (hides the legacy builder).
		draw_rect(Rect2(Vector2.ZERO, size), UITokens.BG_DEEP, true)
		draw_style_box(UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1), mission_rect)
		draw_style_box(UITokens.box(UITokens.PANEL_BASE, UITokens.HAIRLINE, int(UITokens.RADIUS_CARD), 1), rocket_rect)

	func draw_content(canvas: CanvasItem) -> void:
		if builder == null or not is_instance_valid(builder):
			return
		var design: RocketDesign = builder.get_current_design() as RocketDesign if builder.has_method("get_current_design") else null
		var ev: Dictionary = builder.get("_last_eval") if builder.get("_last_eval") != null else {}
		# ---------------- Mission card
		var mx := mission_rect.position.x + 12.0
		var badge_s := 28.0 if compact else 40.0
		var tx := mission_rect.position.x + (50.0 if compact else 64.0)
		var badge_y := mission_rect.position.y + (10.0 if compact else 14.0)
		UITokens.draw_text(canvas, Vector2(tx, mission_rect.position.y + (18.0 if compact else 30.0)), "MISSION", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		var mission: Dictionary = {}
		var gm = builder.get("game_manager")
		if gm != null and is_instance_valid(gm) and gm.has_method("get_selected_mission_id"):
			mission = MissionCatalogScript.get_mission(str(gm.get_selected_mission_id()))
		if mission.is_empty():
			mission = MissionCatalogScript.get_mission(MissionCatalogScript.get_default_id())
		var mtitle := str(mission.get("name", "Coastal Flight / 01"))
		var mtitle_max := (orbit_diagram.position.x - tx - 8.0) if compact and orbit_diagram != null else -1.0
		if mtitle_max > 10.0:
			mtitle = UITokens.fit_text(mtitle, "label", mtitle_max)
		UITokens.draw_text(canvas, Vector2(tx, mission_rect.position.y + (36.0 if compact else 54.0)), mtitle, "label" if compact else "h2", UITokens.IVORY)
		var mid := str(mission.get("id", ""))
		var step_num := CampaignLadderScript.step_number_for_mission(mid)
		var step_txt := ("STEP %d" % step_num) if step_num > 0 else "FREE FLIGHT"
		KitStateChip.draw_chip(canvas, Rect2(tx, mission_rect.position.y + (40.0 if compact else 62.0), 92.0, 22.0), "open", step_txt, false, "orbit")
		# World conditions strip: gravity, atmosphere, landing limit with icons.
		var planet_id := str(mission.get("planet_id", builder.get("_selected_world_id") if str(builder.get("_selected_world_id")) != "" else "earth"))
		var planet: Dictionary = PlanetCatalogScript.get_planet(planet_id)
		var grav := float(planet.get("surface_gravity", 9.80665))
		var atmo_pa := float(planet.get("surface_pressure", 0.0))
		var atmo_txt := "VACUUM" if atmo_pa <= 1.0 else ("THIN AIR" if atmo_pa < 50000.0 else "ATMOSPHERE")
		var mdef: Dictionary = MissionDefsScript.get_def(mid) if mid != "" else {}
		var limit_ms := float(mdef.get("landing_limit_mps", mdef.get("max_landing_speed", 0.0)))
		if limit_ms <= 0.0:
			limit_ms = 2.0
		var strip_y := mission_rect.position.y + (70.0 if compact else 276.0)
		var items := [["thrust", "%.2f m/s²" % grav], ["sun", atmo_txt], ["leg", "%.1f m/s" % limit_ms]]
		var sx := mission_rect.position.x + 12.0
		for item in items:
			KitIcon.draw_glyph(canvas, str(item[0]), Rect2(sx, strip_y, 16.0, 16.0), UITokens.SAND, 1.6)
			UITokens.draw_text(canvas, Vector2(sx + 20.0, strip_y + 12.0), str(item[1]), "micro", UITokens.IVORY)
			sx += 96.0
		# ---------------- Rocket card: side profile from PartDef dimensions.
		var rx := rocket_rect.position.x + 12.0
		if compact:
			UITokens.draw_text(canvas, Vector2(rx, rocket_rect.position.y + 16.0), "ROCKET", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		else:
			UITokens.draw_text(canvas, Vector2(rx, rocket_rect.position.y + 28.0), "ROCKET", "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
		if design != null:
			var dname := str(design.design_name) if design.design_name != "" else "Custom Rocket"
			var rocket_lbl_w := UITokens.text_width("ROCKET", "micro", 0.04)
			var dname_x := rx + rocket_lbl_w + 10.0
			if compact and close_btn != null:
				var dname_max := close_btn.position.x - dname_x - 8.0
				if dname_max > 20.0:
					dname = UITokens.fit_text(dname, "label", dname_max)
			UITokens.draw_text(canvas, Vector2(dname_x, rocket_rect.position.y + (16.0 if compact else 28.0)), dname, "label", UITokens.IVORY)
			var parts: Array = []
			for cat in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins"]:
				var pid := str(design.get_slot_id(cat))
				if pid == "":
					continue
				var part: Dictionary = PartCatalogScript.get_part(cat, pid)
				if part.is_empty():
					continue
				var h_m := float(part.get("length_m", part.get("height_m", 2.0)))
				var r_m := float(part.get("radius_m", 2.25))
				parts.append({"cat": cat, "h": maxf(0.5, h_m), "r": maxf(0.5, r_m)})
			var total_h := 0.0
			var max_r := 1.0
			for p in parts:
				total_h += float(p["h"])
				max_r = maxf(max_r, float(p["r"]))
			var draw_w := 96.0
			var draw_h := 108.0 if compact else 174.0
			var profile_cx := rocket_rect.position.x + (56.0 if compact else 80.0)
			var profile_top := rocket_rect.position.y + (30.0 if compact else 80.0)
			rocket_profile_stage_bands = 0
			if total_h > 0.0:
				var scale := minf(draw_w / (2.0 * max_r), draw_h / total_h)
				var y_cur := profile_top + draw_h
				var band_cols := {
					"booster_engine": UITokens.SAND, "booster_tank": UITokens.ICE, "ship_engine": UITokens.SAND,
					"ship_tank": UITokens.SOLAR, "nose": UITokens.IVORY, "fins": UITokens.MUTED,
				}
				var stage_seen := {"1": false, "2": false}
				for p in parts:
					var cat := str(p["cat"])
					var w_px := maxf(8.0, 2.0 * float(p["r"]) * scale)
					var h_px := maxf(2.0, float(p["h"]) * scale)
					var col: Color = band_cols.get(cat, UITokens.SAND)
					var rect := Rect2(profile_cx - w_px * 0.5, y_cur - h_px, w_px, h_px)
					canvas.draw_rect(rect, Color(col.r, col.g, col.b, 0.45), true)
					canvas.draw_rect(rect, col, false, 1.0)
					rocket_profile_stage_bands += 1
					if cat in ["booster_tank", "booster_engine"] and not bool(stage_seen["1"]):
						stage_seen["1"] = true
						UITokens.draw_text(canvas, Vector2(rect.end.x + 4.0, rect.position.y + 12.0), "1", "label", UITokens.ICE)
					elif cat in ["ship_tank", "ship_engine"] and not bool(stage_seen["2"]):
						stage_seen["2"] = true
						UITokens.draw_text(canvas, Vector2(rect.end.x + 4.0, rect.position.y + 12.0), "2", "label", UITokens.SOLAR)
					y_cur -= h_px
			var mass_t: float = float(ev.get("wet_mass_kg", 0.0)) / 1000.0 if not ev.is_empty() else design.stack_wet_mass_kg() / 1000.0
			UITokens.draw_text(canvas, Vector2(rx, rocket_rect.position.y + (154.0 if compact else 276.0)), "%.0f m · %.0f t" % [design.stack_height_m(), mass_t], "micro", UITokens.SAND)
		# Bar labels (requirement tick + 5 % reserve tick).
		UITokens.draw_text(canvas, Vector2(dv_bar.position.x + dv_bar.size.x + 4.0, dv_bar.position.y + 8.0), "Δv", "micro", UITokens.SAND)
		UITokens.draw_text(canvas, Vector2(twr_bar.position.x + twr_bar.size.x + 4.0, twr_bar.position.y + 8.0), "TWR", "micro", UITokens.SAND)
		# Check rows: icon + short text on each PanelV2 row.
		for i in check_rows.size():
			if i >= check_panels.size() or not (check_panels[i] as KitPanelV2).visible:
				continue
			var row: Dictionary = check_rows[i]
			var p: KitPanelV2 = check_panels[i]
			var pr := Rect2(p.position, p.size)
			var st := str(row.get("state", "pass"))
			var glyph := "check" if st == "pass" else ("warn" if st == "warn" else "cross")
			var col := UITokens.PHOSPHOR if st == "pass" else (UITokens.CAUTION if st == "warn" else UITokens.ALERT)
			var icon_s := 12.0 if compact else 16.0
			var icon_x := pr.position.x + (8.0 if compact else 10.0)
			var lab_x := pr.position.x + (28.0 if compact else 34.0)
			var val_x := pr.position.x + (100.0 if compact else 120.0)
			KitIcon.draw_glyph(canvas, glyph, Rect2(icon_x, pr.position.y + (pr.size.y - icon_s) * 0.5, icon_s, icon_s), col, 1.7)
			var lab_max := maxf(20.0, val_x - lab_x - 4.0)
			UITokens.draw_text(canvas, Vector2(lab_x, pr.position.y + pr.size.y * 0.5 + 4.0), UITokens.fit_text(str(row.get("label", "")), "micro", lab_max, 0.04), "micro", UITokens.SAND, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 0.04)
			var text_w := maxf(20.0, pr.size.x - (110.0 if compact else 130.0))
			UITokens.draw_text(canvas, Vector2(val_x, pr.position.y + pr.size.y * 0.5 + 4.0), UITokens.fit_text(str(row.get("text", "")), "micro", text_w), "micro", col if st != "pass" else UITokens.IVORY, HORIZONTAL_ALIGNMENT_LEFT, text_w)
		# Reason chip when blocked.
		if launch_disabled and reason_chip != "":
			if compact:
				# Use the free middle area between the edit buttons and Launch.
				var area_x := (fix_btn.position.x + fix_btn.size.x + 8.0) if fix_btn.visible else (edit_btn.position.x + edit_btn.size.x + 8.0)
				var area_r := launch_btn.position.x - 8.0
				var area_w := maxf(80.0, area_r - area_x)
				var chip_r := Rect2(area_x, edit_btn.position.y + 12.0, minf(148.0, area_w), 28.0)
				KitStateChip.draw_chip(canvas, chip_r, "fail", "Launch blocked", false)
				var lines := UITokens.wrap_text(reason_chip, "micro", area_w, 2)
				for li in lines.size():
					UITokens.draw_text(canvas, Vector2(area_x, chip_r.end.y + 14.0 + li * 13.0), str(lines[li]), "micro", UITokens.ALERT)
			else:
				var chip_r := Rect2(launch_btn.position.x - 204.0, launch_btn.position.y + 18.0, 196.0, 36.0)
				if chip_r.position.x < rocket_rect.position.x + 8.0:
					chip_r.position.x = rocket_rect.position.x + 8.0
					chip_r.size.x = minf(196.0, launch_btn.position.x - chip_r.position.x - 4.0)
				KitStateChip.draw_chip(canvas, chip_r, "fail", "Launch blocked", false)
				UITokens.draw_text(canvas, Vector2(chip_r.position.x, chip_r.end.y + 12.0), UITokens.fit_text(reason_chip, "micro", chip_r.size.x), "micro", UITokens.ALERT, HORIZONTAL_ALIGNMENT_LEFT, maxf(20.0, chip_r.size.x))
		# Row panel count / state exposure.
		if planet_badge != null:
			planet_badge.position = Vector2(mx, badge_y)
		state_chip = null

	func estimated_draw_calls() -> int:
		var n := 1
		if planet_badge != null and planet_badge.visible:
			n += 1
		if orbit_diagram != null and orbit_diagram.visible:
			n += 1
		if telemetry != null and telemetry.visible:
			n += int(telemetry.estimated_draw_calls())
		for p in check_panels:
			if is_instance_valid(p) and (p as KitPanelV2).visible:
				n += int((p as KitPanelV2).estimated_draw_calls())
		return n
