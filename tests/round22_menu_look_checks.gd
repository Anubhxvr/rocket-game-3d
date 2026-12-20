extends SceneTree
## Round 22 menu look R3 checks: Campaign, Tech Tree, Preflight and the single
## full-screen Results at 844x390, 1280x720 and 1565x720. Covers layout, baked
## art, states, 44 px targets, readable text, motion presets, one-band Results,
## R20 sheet removal and the five-second questions.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const CampaignLadderScript = preload("res://scripts/campaign_ladder.gd")
const Motion = preload("res://scripts/ui_kit/aether_motion.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const NEW_SCRIPTS := [
	"res://scripts/ui_kit/aether_campaign.gd",
	"res://scripts/ui_kit/aether_tech_tree.gd",
	"res://scripts/ui_kit/aether_preflight.gd",
	"res://scripts/ui_kit/aether_results.gd",
	"res://scripts/ui_kit/aether_motion.gd",
]

var failures: Array = []
var checks_run: int = 0
var _main: Node = null
var _menu = null
var _gm = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks_run += 1
	if not ok:
		failures.append(message)
		push_error(message)
	return ok

func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func _rect_in_view(r: Rect2, vp: Vector2, tol: float = 1.0) -> bool:
	return r.size.x >= 1.0 and r.size.y >= 1.0 and r.position.x >= -tol and r.position.y >= -tol and r.end.x <= vp.x + tol and r.end.y <= vp.y + tol

func _overlap(a: Rect2, b: Rect2, margin: float = 1.0) -> bool:
	return a.position.x < b.end.x - margin and a.end.x > b.position.x + margin and a.position.y < b.end.y - margin and a.end.y > b.position.y + margin

func _contrast(fg: Color, bg: Color) -> float:
	return T.a_contrast(fg, bg)

func _code_only(src: String) -> String:
	var out: PackedStringArray = []
	for ln in src.split("\n"):
		if not ln.strip_edges().begins_with("#"):
			out.append(ln)
	return "\n".join(out)

func _reset() -> void:
	# Round 29: use purchased full ownership with the dev unlock off so the
	# Tech Tree research states and the locked-part Preflight state still exist.
	EntitlementsScript.set_dev_full_game_unlocked(false)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	EntitlementsScript.set_entitlement(SaveStoreScript.FULL_UNLOCK_PRODUCT_ID, true)
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})
	if _gm != null and _gm.has_method("select_mission"):
		_gm.select_mission("earth_orbit_01")

func _set_viewport(vp: Vector2) -> void:
	get_root().content_scale_size = Vector2i(int(vp.x), int(vp.y))
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(int(vp.x), int(vp.y))
	await _frames(4)

func _surface_for(c: Control) -> Color:
	var p := c.get_parent()
	while p != null:
		if p is Panel:
			var sb := (p as Panel).get_theme_stylebox("panel")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).draw_center:
				return (sb as StyleBoxFlat).bg_color
		if p is ColorRect and (p as ColorRect).color.a >= 0.99:
			return (p as ColorRect).color
		p = p.get_parent()
	return T.A_VOID

func _check_visible_text_and_targets(root: Control, vp: Vector2, key: String, allow_names: Array = []) -> void:
	var buttons: Array = []
	for raw in root.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		if not _rect_in_view(r, vp, 2.5):
			continue
		if allow_names.has(str(b.name).get_slice("@", 0)):
			continue
		check(r.size.x >= 43.5 and r.size.y >= 43.5, "%s: button %s below 44 px: %s" % [key, str(b.name), str(r.size)])
		check(_rect_in_view(r, vp, 2.5), "%s: button %s outside viewport: %s" % [key, str(b.name), str(r)])
		var fs: int = b.get_theme_font_size("font_size")
		if b.text.strip_edges() != "":
			check(fs >= 10, "%s: button %s font below 10: %d" % [key, str(b.name), fs])
			var font: Font = b.get_theme_font("font")
			if font != null and b.autowrap_mode == TextServer.AUTOWRAP_OFF and b.clip_text:
				var tw: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				check(tw <= r.size.x + 2.0, "%s: button %s text overflows: %.1f > %.1f '%s'" % [key, str(b.name), tw, r.size.x, b.text])
		buttons.append([str(b.name), r])
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			# Tech Tree nodes live on the pannable canvas under the floating zoom rail.
			if str(buttons[i][0]).begins_with("TechNode_") or str(buttons[j][0]).begins_with("TechNode_"):
				continue
			check(not _overlap(buttons[i][1], buttons[j][1]), "%s: button %s overlaps %s" % [key, str(buttons[i][0]), str(buttons[j][0])])
	for raw in root.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree() or l.text.strip_edges() == "":
			continue
		var r2 := l.get_global_rect()
		if r2.size.x < 2.0 or r2.size.y < 2.0 or not _rect_in_view(r2, vp, 2.5):
			continue
		var fs2: int = l.get_theme_font_size("font_size")
		check(fs2 >= 10, "%s: label %s font below 10: %d '%s'" % [key, str(l.name), fs2, l.text.substr(0, 24)])
		var fg2: Color = l.get_theme_color("font_color")
		var bg2: Color = _surface_for(l)
		var need: float = 4.5 if fs2 < 18 else 3.0
		check(_contrast(fg2, bg2) >= need, "%s: label %s contrast %.2f < %.1f ('%s')" % [key, str(l.name), _contrast(fg2, bg2), need, l.text.substr(0, 24)])
		var f2: Font = l.get_theme_font("font")
		if f2 != null and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			for line in l.text.split("\n"):
				check(f2.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x <= r2.size.x + 2.0, "%s: label %s text overflows: '%s'" % [key, str(l.name), line.substr(0, 36)])

func _on_screen(c: Control, vp: Vector2) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	var r := c.get_global_rect()
	return _rect_in_view(r, vp, 2.5)

func _section_assets_and_static() -> void:
	for p in ["res://assets/ui/r22_dawn_pad.png", "res://assets/ui/r22_orbital_sunrise.png"]:
		check(ResourceLoader.exists(p), "Baked asset missing/imported: " + p)
		var tex = load(p)
		check(tex is Texture2D and (tex as Texture2D).get_width() > 0, "Baked asset not a texture: " + p)
	var pad_img := Image.new()
	check(pad_img.load(ProjectSettings.globalize_path("res://assets/ui/r22_dawn_pad.png")) == OK and pad_img.get_size() == Vector2i(1024, 640), "Dawn pad must be 1024x640")
	var sun_img := Image.new()
	check(sun_img.load(ProjectSettings.globalize_path("res://assets/ui/r22_orbital_sunrise.png")) == OK and sun_img.get_size() == Vector2i(1536, 864), "Orbital sunrise must be 1536x864")
	var exp := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(exp.contains("assets/ui/r22_*.png"), "Export filters must include R22 baked assets")
	for p2 in NEW_SCRIPTS:
		var src := _code_only(FileAccess.get_file_as_string(p2)).to_lower()
		for bad in ["backbuffercopy", "screen_texture", "hint_screen_texture", "blur", "frost", "glow"]:
			check(not src.contains(bad), "Forbidden runtime effect '%s' in %s" % [bad, p2])
	check(Kit.ICONS.size() == 18, "R22 must reuse the 18 core icons (no new icon family)")
	var preset := Motion.preset()
	check(int(preset["rise_ms"]) >= 160 and int(preset["rise_ms"]) <= 200, "Motion rise must be 160-200 ms")
	check(absf(float(preset["rise_px"]) - 8.0) <= 0.01 and int(preset["stagger_ms"]) == 20 and int(preset["stagger_max"]) == 6 and int(preset["hover_ms"]) == 100, "Motion preset numbers wrong")
	MotionScript.set_reduced(true)
	check(bool(Motion.preset()["reduced"]), "Motion helper must respect Reduce motion")
	MotionScript.set_reduced(false)

func _section_campaign(vp: Vector2, key: String) -> void:
	_menu.show_title(false)
	_menu.open_campaign("earth_coastal_01")
	await _frames(6)
	_menu._layout_responsive()
	await _frames(3)
	var cv := _menu.get_campaign_view() as Control
	var r22 = _menu._r22_campaign
	check(r22 != null and r22.is_inside_tree() and r22.is_visible_in_tree(), key + "/campaign: R22 view missing")
	if r22 == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	check(cv.get_node_or_null("CampaignMargin") != null and not (cv.get_node("CampaignMargin") as Control).is_visible_in_tree(), key + "/campaign: legacy campaign panel still visible")
	check(r22.top_bar != null and r22.top_bar.lbl_title.text == "Campaign", key + "/campaign: title wrong")
	check(r22.top_bar.lbl_chip.text == "3 of 15 done", key + "/campaign: chip must read 3 of 15 done: " + r22.top_bar.lbl_chip.text)
	check(r22.top_bar.btn_back.text == "Back", key + "/campaign: Back missing")
	# Left 260/340, five rows 44/52.
	check(absf(r22._left_rect.size.x - (260.0 if compact else 340.0)) <= 1.0, key + "/campaign: left width wrong %.1f" % r22._left_rect.size.x)
	check(r22.rows.size() == 5, key + "/campaign: must have 5 ladder rows")
	var vis_rows := 0
	for rb in r22.rows:
		var b := rb as Button
		if b.is_visible_in_tree():
			vis_rows += 1
			check(absf(b.size.y - (44.0 if compact else 52.0)) <= 0.5, key + "/campaign: row height wrong %.1f" % b.size.y)
	check(vis_rows == 5, key + "/campaign: expected 5 visible rows, got %d" % vis_rows)
	# Pick step 4 (row index 3 in the 1..5 window): STEP 4 OF 15 · EARTH.
	r22.rows[3].pressed.emit()
	await _frames(4)
	r22 = _menu._r22_campaign
	check(r22.selected_step == 4, key + "/campaign: row did not select step 4")
	# Round 29: 15-step ladder labels use the full total.
	check(r22.lbl_label.text == "STEP 4 OF 15 · EARTH", key + "/campaign: step label wrong: " + r22.lbl_label.text)
	var sel_slot: int = r22.selected_step - r22._window_start
	check(r22._window_start == 2 and sel_slot == 2, key + "/campaign: 5-row window did not follow selection to step 4")
	check(r22.lbl_title.text == "Earth Orbit", key + "/campaign: step title wrong: " + r22.lbl_title.text)
	check(r22.lbl_title.get_theme_font_size("font_size") == (26 if compact else 34), key + "/campaign: title font wrong")
	check(r22.lbl_objective.text.strip_edges() != "", key + "/campaign: objective missing")
	check(r22.obj_rows.size() == 3, key + "/campaign: need 3 objective rows")
	var obj_names := ["Margin", "Time", "Propellant"]
	for i in r22.obj_rows.size():
		var e: Dictionary = r22.obj_rows[i]
		check((e["label"] as Label).text == obj_names[i], key + "/campaign: objective label %d wrong" % i)
		check((e["value"] as Label).text.strip_edges() != "" and (e["value"] as Label).text != "—", key + "/campaign: objective value %d missing" % i)
		check(absf((e["row"] as Control).size.y - (30.0 if compact else 34.0)) <= 0.5, key + "/campaign: objective row %d height wrong" % i)
	# Current row Slate with 2 px amber left rule; other state icons.
	var sel := r22.rows[sel_slot] as Button
	var ssb := sel.get_theme_stylebox("normal") as StyleBoxFlat
	check(ssb != null and ssb.bg_color.is_equal_approx(T.A_SLATE) and ssb.border_width_left == 2 and ssb.border_color.is_equal_approx(T.A_AMBER), key + "/campaign: selected row must be Slate with 2 px amber left rule")
	var done_item: Dictionary = r22.row_items[0]
	check((done_item["icon"] as TextureRect).visible and not (done_item["dot"] as ColorRect).visible, key + "/campaign: done row needs check icon")
	var next_item: Dictionary = r22.row_items[sel_slot]
	check((next_item["dot"] as ColorRect).visible, key + "/campaign: open step row needs its state dot")
	var open_item: Dictionary = r22.row_items[4]
	check((open_item["dot"] as ColorRect).visible and not (open_item["icon"] as TextureRect).visible, key + "/campaign: unlocked later step must not show a lock")
	# Primary amber action and quiet Previous.
	var bprim := r22.btn_primary as Button
	var pnrm := bprim.get_theme_stylebox("normal") as StyleBoxFlat
	# Round 31: step 4 is I01, so the press opens the fleet plan and says so.
	check(bprim.is_visible_in_tree() and not bprim.disabled and bprim.text == "OPEN PLAN", key + "/campaign: primary Open plan missing: " + bprim.text)
	check(r22.lbl_lock.visible and r22.lbl_lock.text.contains("fleet plan"), key + "/campaign: card must say the press opens the fleet plan")
	check(pnrm != null and pnrm.bg_color.is_equal_approx(T.A_AMBER) and bprim.size.y >= 44.0, key + "/campaign: primary must be amber and >=44 px")
	check(r22.btn_prev.is_visible_in_tree() and r22.btn_prev.text == "Previous" and not r22.btn_prev.disabled, key + "/campaign: Previous missing")
	check(str(r22.btn_prev.get_meta("aether_style", "")) == "text", key + "/campaign: Previous must be a text button")
	# Baked Earth limb lower-left, 25% width, and 3 line pictograms.
	check(r22.earth_limb != null and r22.earth_limb.visible and r22.earth_limb.texture != null and r22.earth_limb.flip_h, key + "/campaign: Earth limb missing/flipped wrong")
	check(absf(r22.earth_limb.size.x - vp.x * 0.25) <= 1.0 and r22.earth_limb.position.x <= 1.0 and r22.earth_limb.position.y > vp.y * 0.5, key + "/campaign: Earth limb must be lower-left 25%%: %s" % str(r22.earth_limb.get_rect()))
	check(r22.pictograms != null and r22.pictograms.visible and r22.pictograms.size.x >= 100.0, key + "/campaign: 3 pictograms missing")
	# Right detail starts after the left column and has no outer card.
	check(r22._right_rect.position.x > r22._left_rect.end.x, key + "/campaign: right column overlaps ladder")
	check(not _overlap(r22._left_rect, r22._right_rect), key + "/campaign: columns overlap")
	_check_visible_text_and_targets(r22, vp, key + "/campaign")
	# Five-second question: find next mission (step 4 is selected and Fly is visible/enabled).
	check(_on_screen(bprim, vp), key + "/campaign: Fly not on screen")
	# Go back returns to Mission Control.
	r22.top_bar.btn_back.pressed.emit()
	await _frames(5)
	check(not _menu.is_campaign_open(), key + "/campaign: Back did not close Campaign")
	check(_menu._r21_mc != null and _menu._r21_mc.visible, key + "/campaign: Mission Control not restored after Back")

func _section_tech_tree(vp: Vector2, key: String, do_research: bool) -> void:
	_menu.show_title(false)
	_menu.open_tech_tree()
	await _frames(6)
	_menu._layout_responsive()
	await _frames(3)
	var tt = _menu.get_tech_tree_ui()
	check(tt != null and tt.is_inside_tree() and tt.visible, key + "/tree: Tech Tree did not open")
	if tt == null:
		return
	var r = tt.r22
	check(r != null and r.is_visible_in_tree(), key + "/tree: R22 view missing")
	if r == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	check(r.top_bar != null and r.top_bar.lbl_title.text == "Tech Tree", key + "/tree: title wrong")
	check(r.top_bar.lbl_chip.text.to_upper().begins_with("SCIENCE") and r.top_bar.btn_back.text == "Back" and r.top_bar.btn_help.text == "Help", key + "/tree: top bar labels wrong: " + r.top_bar.lbl_chip.text)
	check(r.starfield != null and r.starfield.visible and r.starfield.texture != null, key + "/tree: baked starfield missing")
	# Bottom sheet 92/116 at the bottom, no side panel at 844.
	check(absf(r.sheet.position.y - (vp.y - (92.0 if compact else 116.0))) <= 1.0 and absf(r.sheet.size.x - vp.x) <= 1.0, key + "/tree: sheet geometry wrong: " + str(r.sheet.get_rect()))
	check(absf(r.sheet.size.y - (92.0 if compact else 116.0)) <= 1.0, key + "/tree: sheet height wrong %.1f" % r.sheet.size.y)
	check(absf(r.canvas_view.get_global_rect().end.y - r.sheet.position.y) <= 1.5, key + "/tree: canvas overlaps sheet")
	check(r.canvas_view.get_global_rect().end.x <= vp.x + 1.0, key + "/tree: canvas outside viewport")
	# 40 nodes, sizes 104x56 / 150x76.
	check(r.node_buttons.size() == 40, key + "/tree: expected 40 nodes, got %d" % r.node_buttons.size())
	var want_w: float = 104.0 if compact else 150.0
	var want_h: float = 56.0 if compact else 76.0
	var tiers: Array = ProgressionScript.tree_tiers()
	var all_nodes: Array = []
	for tier_raw in tiers:
		for node_raw in (tier_raw as Dictionary).get("nodes", []):
			all_nodes.append(node_raw)
	check(all_nodes.size() == 40 and tiers.size() == 5, key + "/tree: content must stay 5 tiers and 40 nodes")
	for node_raw in all_nodes:
		var nid := str((node_raw as Dictionary).get("id", ""))
		var b := r.node_buttons.get(nid) as Button
		if b == null:
			check(false, key + "/tree: missing node button " + nid)
			continue
		check(absf(b.size.x - want_w) <= 0.6 and absf(b.size.y - want_h) <= 0.6, key + "/tree: node %s size wrong %s" % [nid, str(b.size)])
		check(b.get_global_rect().size.x >= 43.5 and b.get_global_rect().size.y >= 43.5, key + "/tree: node below 44 px: " + nid)
	# Four tiers fit at 844; the fifth is reachable by pan. All five fit at 1280 width.
	var tier_ids: Array = []
	for tier_raw in tiers:
		var tnodes: Array = (tier_raw as Dictionary).get("nodes", [])
		if not tnodes.is_empty():
			tier_ids.append(str((tnodes[0] as Dictionary).get("id", "")))
	check(tier_ids.size() == 5, key + "/tree: missing tier ids")
	if tier_ids.size() == 5:
		var r4: Rect2 = r.node_rect(str(tier_ids[3]))
		var r5: Rect2 = r.node_rect(str(tier_ids[4]))
		check(r4.end.y <= r.canvas_view.size.y + 1.0, key + "/tree: 4th tier must fit the canvas: %s vs %.1f" % [str(r4), r.canvas_view.size.y])
		if compact:
			check(r5.end.y > r.canvas_view.size.y - 1.0, key + "/tree: 5th tier should need pan at 844")
		else:
			check(r5.end.y <= r.canvas_view.size.y + 1.0, key + "/tree: all 5 tiers must fit at 1280")
	# Available node selected on open; sheet data and amber Research.
	check(r.selected_node_id != "", key + "/tree: no available node selected on open")
	var sel_b := r.node_buttons.get(r.selected_node_id) as Button
	check(sel_b != null and str(sel_b.get_meta("state", "")) == ProgressionScript.STATE_CAN_UNLOCK, key + "/tree: selected node on open must be Available")
	check(r.btn_research.visible and not r.btn_research.disabled and r.btn_research.text == "Research", key + "/tree: Research button not ready")
	check(r.lbl_sheet_name.text.strip_edges() != "" and r.lbl_sheet_benefit.text.strip_edges() != "" and r.lbl_sheet_cost.text.contains("Cost:"), key + "/tree: bottom sheet text missing")
	var res_nrm := r.btn_research.get_theme_stylebox("normal") as StyleBoxFlat
	check(res_nrm != null and res_nrm.bg_color.is_equal_approx(T.A_AMBER), key + "/tree: Research must be amber")
	# Node state visuals.
	var avail_sb := sel_b.get_theme_stylebox("normal") as StyleBoxFlat
	check(avail_sb != null and avail_sb.bg_color.is_equal_approx(T.A_SLATE), key + "/tree: Available node must be Slate")
	var cost_lbl := sel_b.find_child("NodeCost", true, false) as Label
	check(cost_lbl != null and cost_lbl.get_theme_color("font_color").is_equal_approx(T.A_AMBER), key + "/tree: Available cost must be amber")
	check(cost_lbl != null and cost_lbl.get_theme_font("font").resource_path.contains("IBMPlexMono"), key + "/tree: cost must be mono")
	var locked_b: Button = null
	var locked_node := ""
	for node_raw in all_nodes:
		var st := str((node_raw as Dictionary).get("state", ""))
		if st != ProgressionScript.STATE_UNLOCKED and st != ProgressionScript.STATE_CAN_UNLOCK:
			locked_node = str((node_raw as Dictionary).get("id", ""))
			locked_b = r.node_buttons.get(locked_node) as Button
			break
	if locked_b != null:
		check(absf(locked_b.modulate.a - 0.45) <= 0.03, key + "/tree: Locked node must be 45%% opacity, got %.2f" % locked_b.modulate.a)
		var lock_icon := locked_b.find_child("NodeStateIcon", true, false) as TextureRect
		check(lock_icon != null and lock_icon.visible and lock_icon.texture != null, key + "/tree: Locked node needs lock icon")
	var unlocked_node := ""
	for node_raw in all_nodes:
		if str((node_raw as Dictionary).get("state", "")) == ProgressionScript.STATE_UNLOCKED:
			unlocked_node = str((node_raw as Dictionary).get("id", ""))
			break
	var unlocked_b := r.node_buttons.get(unlocked_node) as Button
	if unlocked_b != null:
		var chk := unlocked_b.find_child("NodeStateIcon", true, false) as TextureRect
		check(chk != null and chk.visible and chk.modulate.is_equal_approx(T.A_AMBER), key + "/tree: Researched node needs amber check")
	# Pan / zoom controls, 44 px.
	for zb in [r.btn_zoom_in, r.btn_zoom_out, r.btn_fit]:
		check(zb != null and zb.is_visible_in_tree() and zb.get_global_rect().size.x >= 43.5 and zb.get_global_rect().size.y >= 43.5, key + "/tree: zoom control missing/under 44 px")
	var z0: float = float(r.zoom)
	r.btn_zoom_in.pressed.emit()
	await _frames(2)
	check(float(r.zoom) > z0 + 0.01, key + "/tree: zoom in did not change zoom")
	r.btn_fit.pressed.emit()
	await _frames(2)
	check(absf(float(r.zoom) - 1.0) <= 0.01, key + "/tree: Fit did not reset zoom")
	# Five-second question: research a node.
	var before_nodes: Array = []
	for node_raw in all_nodes:
		if bool((node_raw as Dictionary).get("unlocked", false)):
			before_nodes.append(str((node_raw as Dictionary).get("id", "")))
	if do_research:
		var nid := str(r.selected_node_id)
		var xp_before: int = ProgressionScript.available_xp()
		var cost := int((sel_b.get_meta("cost", 0) as int))
		r.btn_research.pressed.emit()
		await _frames(5)
		r = tt.r22
		check(ProgressionScript.is_node_unlocked(nid), key + "/tree: Research did not unlock " + nid)
		check(ProgressionScript.available_xp() == xp_before - cost, key + "/tree: Research did not spend cost %d (before %d, after %d)" % [cost, xp_before, ProgressionScript.available_xp()])
		var after_b := r.node_buttons.get(nid) as Button
		check(after_b != null and str(after_b.get_meta("state", "")) == ProgressionScript.STATE_UNLOCKED, key + "/tree: researched node state not Updated")
		check(r.selected_node_id == "" or str((r.node_buttons.get(r.selected_node_id) as Button).get_meta("state", "")) == ProgressionScript.STATE_CAN_UNLOCK, key + "/tree: next selection is not the next available node")
	# Empty state at 1565: unlock everything, reopen, show the exact calm text.
	if not do_research and int(vp.x) == 1565:
		SaveStoreScript.dev_unlock_all_nodes()
		tt.close()
		await _frames(2)
		_menu.open_tech_tree()
		await _frames(6)
		r = tt.r22
		check(r.selected_node_id == "", key + "/tree: no node should be selected when all tech is researched")
		check(not r.btn_research.visible, key + "/tree: Research must hide when all tech is researched")
		check(r.lbl_sheet_benefit.text == "All current tech researched, next tier opens in Campaign", key + "/tree: empty text wrong: " + r.lbl_sheet_benefit.text)
	_check_visible_text_and_targets(r, vp, key + "/tree")
	# Go back closes the tree.
	r.top_bar.btn_back.pressed.emit()
	await _frames(4)
	check(tt != null and not tt.visible, key + "/tree: Back did not close Tech Tree")

func _section_preflight(vp: Vector2, key: String) -> void:
	# Preflight is checked with every tech node unlocked so the default Coastal
	# Standard is selectable. The Tech Tree section already covers locked nodes.
	SaveStoreScript.dev_unlock_all_nodes()
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(8)
	var b = _menu._builder
	check(b != null and b.visible, key + "/preflight: builder did not open")
	if b == null:
		return
	if _gm != null and _gm.has_method("select_mission"):
		_gm.select_mission("earth_coastal_01")
	b.open_preflight()
	await _frames(7)
	var pre = b.r14_preflight
	check(pre != null and pre.is_inside_tree() and pre.is_visible_in_tree(), key + "/preflight: R22 view missing")
	if pre == null:
		return
	pre.sync()
	await _frames(2)
	pre.reflow()
	await _frames(2)
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	check(pre.top_bar != null and pre.top_bar.lbl_title.text.begins_with("Preflight · M"), key + "/preflight: title wrong: " + pre.top_bar.lbl_title.text)
	check(pre.top_bar.btn_back.text == "Back" and pre.top_bar.btn_help.text == "Help", key + "/preflight: top bar labels wrong")
	check(pre.lbl_label.text == "MISSION BRIEF", key + "/preflight: label wrong")
	check(pre.lbl_title.text.strip_edges() != "" and pre.lbl_title.get_theme_font_size("font_size") == (26 if compact else 34), key + "/preflight: title font/text wrong")
	check(pre.lbl_goal.text.strip_edges() != "", key + "/preflight: goal missing")
	check(pre.checklist_rows.size() == 3, key + "/preflight: need 3 checklist rows")
	for i in pre.checklist_rows.size():
		var row: Dictionary = pre.checklist_rows[i]
		check(absf((row["row"] as Control).size.y - 32.0) <= 0.5, key + "/preflight: checklist row %d height wrong %.1f" % [i, (row["row"] as Control).size.y])
		check((row["value"] as Label).text.strip_edges() != "" and (row["icon"] as TextureRect).texture != null, key + "/preflight: checklist row %d missing icon/text" % i)
	# Baked dawn pad on the right, rocket already in the art; no live 3D overlay.
	check(pre.pad_art != null and pre.pad_art.visible and pre.pad_art.texture != null, key + "/preflight: dawn pad art missing")
	var left_w: float = 300.0 if compact else 460.0
	check(absf(pre.pad_art.position.x - left_w) <= 1.0 and pre.pad_art.size.x >= vp.x - left_w - 1.0, key + "/preflight: pad art not in the right column: " + str(pre.pad_art.get_rect()))
	check(pre.pad_art.get_global_rect().end.x <= vp.x + 1.0 and pre.pad_art.get_global_rect().end.y <= vp.y + 1.0, key + "/preflight: pad art outside viewport")
	check(pre.pad_art.position.y >= (48.0 if compact else 64.0) - 1.0, key + "/preflight: pad art overlaps top bar")
	# Mono Dv / TWR / Mass, non-empty.
	for pair in [[pre.lbl_dv, "Dv"], [pre.lbl_twr, "TWR"], [pre.lbl_mass, "Mass"]]:
		var vl := pair[0] as Label
		check(vl != null and vl.is_visible_in_tree() and vl.text.strip_edges() != "" and vl.text != "—", key + "/preflight: %s value missing" % str(pair[1]))
		check(vl != null and vl.get_theme_font("font").resource_path.contains("IBMPlexMono"), key + "/preflight: %s must be mono" % str(pair[1]))
	# Ready state: amber Launch, Back to Hangar, both >= 48/56 and in the bottom band.
	var bl := pre.btn_launch as Button
	var bb := pre.btn_back as Button
	check(bl != null and bb != null and bl.is_visible_in_tree() and bb.is_visible_in_tree(), key + "/preflight: Launch/Back missing")
	check(bl.text == "Launch" and bb.text == "Back to Hangar", key + "/preflight: button labels wrong: %s / %s" % [bl.text, bb.text])
	var bh: float = 48.0 if compact else 56.0
	check(absf(bl.size.y - bh) <= 0.5 and absf(bb.size.y - bh) <= 0.5, key + "/preflight: action height must be %.0f: %.1f / %.1f" % [bh, bl.size.y, bb.size.y])
	check(bl.position.y > vp.y * 0.75 and bb.position.y > vp.y * 0.75, key + "/preflight: actions not at bottom")
	check(not _overlap(bl.get_global_rect(), bb.get_global_rect()), key + "/preflight: Launch overlaps Back")
	# Ready state with all nodes unlocked: amber Launch and quiet Back to Hangar.
	check(not bool(pre.blocked), key + "/preflight: Coastal Flight should be ready with all nodes unlocked")
	var nrm := bl.get_theme_stylebox("normal") as StyleBoxFlat
	check(not bl.disabled and nrm != null and nrm.bg_color.is_equal_approx(T.A_AMBER), key + "/preflight: ready Launch must be amber")
	check(pre.lbl_reason == null or not pre.lbl_reason.visible or pre.lbl_reason.text.strip_edges() == "", key + "/preflight: reason visible while ready")
	check(bl.pressed.get_connections().size() > 0, key + "/preflight: Launch has no handler")
	# Five-second question: Launch is visible, enabled and at the bottom for the active mission.
	check(_on_screen(bl, vp) and _on_screen(bb, vp), key + "/preflight: Launch/Back not on screen")
	_check_visible_text_and_targets(pre, vp, key + "/preflight")
	# Blocked state: reset tech so the default design has a locked part.
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	if _gm != null and _gm.has_method("select_mission"):
		_gm.select_mission("earth_coastal_01")
	await _frames(4)
	pre.sync()
	await _frames(3)
	pre.reflow()
	await _frames(2)
	check(bool(pre.blocked), key + "/preflight: locked part should block the default rocket")
	check(pre.btn_launch.disabled and pre.btn_launch.text == "Launch", key + "/preflight: blocked Launch must be disabled and keep the Launch label")
	var dis := pre.btn_launch.get_theme_stylebox("disabled") as StyleBoxFlat
	check(dis != null and dis.bg_color.is_equal_approx(T.A_SLATE), key + "/preflight: blocked Launch disabled must be Slate")
	check(pre.lbl_reason != null and pre.lbl_reason.visible and pre.lbl_reason.text.strip_edges() != "", key + "/preflight: blocked reason missing")
	if pre.lbl_reason != null and pre.lbl_reason.visible:
		check(not _overlap(pre.lbl_reason.get_global_rect(), pre.btn_launch.get_global_rect()), key + "/preflight: reason overlaps Launch")
		check(not _overlap(pre.lbl_reason.get_global_rect(), pre.btn_back.get_global_rect()), key + "/preflight: reason overlaps Back")
		check(_rect_in_view(pre.lbl_reason.get_global_rect(), vp, 2.5), key + "/preflight: reason outside viewport")
	# Pressing a blocked Launch must not start a mission or close the brief.
	pre.btn_launch.pressed.emit()
	await _frames(2)
	check(pre.is_visible_in_tree() and bool(b.is_preflight_open()), key + "/preflight: blocked Launch should not start")
	_check_visible_text_and_targets(pre, vp, key + "/preflight-blocked")
	# Back to Hangar style Back closes preflight and returns to the builder.
	pre.btn_back.pressed.emit()
	await _frames(5)
	check(b != null and not bool(b.is_preflight_open()), key + "/preflight: Back to Hangar did not close Preflight")
	check(b.r21_builder != null and b.r21_builder.visible, key + "/preflight: builder did not return")
	if b != null and b.has_method("close_builder"):
		b.close_builder()
		await _frames(4)

func _seed_success_context(mission_id: String, xp_gained: int = 120, xp_after: int = 120) -> void:
	_menu.set_result_context({
		"mission_id": mission_id, "flight_profile": "orbit", "ship_state": "STABLE_ORBIT",
		"orbit_apoapsis_km": 100.0, "orbit_periapsis_km": 100.0, "hold_time_s": 2.5,
		"xp_gained": xp_gained, "xp_after": xp_after, "rank": "Cadet",
		"mission_name": "Earth Orbit", "planet_name": "Earth",
	})

func _section_results(vp: Vector2, key: String) -> void:
	# Restore the 3-step ladder save that the preflight blocked-state reset cleared.
	_reset()
	_menu.show_title(false)
	_menu.show_results(false, 0.0, 0.0, 0.0, false, false)
	await _frames(2)
	_seed_success_context("earth_coastal_01", 120, 120)
	_menu.show_results(true, 132.0, 1000.0, 900.0, true, true)
	await _frames(7)
	_menu._layout_responsive()
	await _frames(2)
	var r = _menu._r22_results
	check(r != null and r.is_inside_tree() and r.is_visible_in_tree(), key + "/results: R22 view missing")
	if r == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	# Single path: legacy panel hidden and inert; R20 sheet is not created or shown.
	var legacy_panel := _menu.get_node("ResultsScreen/Panel") as Control
	check(legacy_panel != null and not legacy_panel.visible, key + "/results: legacy results panel still visible")
	check(legacy_panel != null and legacy_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, key + "/results: legacy panel must be inert")
	check(_menu._r20_results == null or not is_instance_valid(_menu._r20_results) or not (_menu._r20_results as Control).visible, key + "/results: R20 sheet must not be on screen")
	check(_menu.get_node_or_null("ResultsScreen/R20ResultsSheet") == null, key + "/results: R20 sheet node must not exist on the R3 path")
	# Full-screen band: patch | results | actions, no dialog card.
	check(r.sunrise != null and r.sunrise.visible and r.sunrise.texture != null, key + "/results: baked sunrise missing")
	check(r.scrim != null and r.scrim.visible and r.scrim.color.is_equal_approx(Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, r.scrim.color.a)) and r.scrim.color.a >= 0.55, key + "/results: Void scrim missing")
	check(r.lbl_label.text == "MISSION COMPLETE", key + "/results: label wrong: " + r.lbl_label.text)
	check(r.lbl_headline.text.strip_edges() != "" and r.lbl_headline.get_theme_font_size("font_size") == (36 if compact else 52), key + "/results: headline font/text wrong: %d" % r.lbl_headline.get_theme_font_size("font_size"))
	check(absf(r.patch_control.size.x - (120.0 if compact else 160.0)) <= 1.0, key + "/results: patch size wrong %.1f" % r.patch_control.size.x)
	check(r.result_rows.size() == 3, key + "/results: need 3 mono result rows")
	for i in r.result_rows.size():
		var rl := r.result_rows[i] as Label
		check(rl.text.strip_edges() != "" and rl.text.contains("—") == false, key + "/results: result row %d missing" % i)
		check(rl.get_theme_font("font").resource_path.contains("IBMPlexMono"), key + "/results: result row %d not mono" % i)
	check(r.lbl_xp.text == "+120 XP", key + "/results: XP text wrong: " + r.lbl_xp.text)
	check(r.xp_bar != null and r.xp_track != null and absf(r.xp_bar.size.y - 4.0) <= 0.1 and r.xp_bar.size.x <= r.xp_track.size.x + 0.5, key + "/results: XP bar must be 4 px in track")
	check(r.lbl_rank.text.to_upper().contains("CADET"), key + "/results: rank missing: " + r.lbl_rank.text)
	# Actions: amber Next Mission, secondary Replay, text Return to Campaign.
	check(r.btn_primary.text == "Next Mission", key + "/results: primary must be Next Mission: " + r.btn_primary.text)
	var pn := r.btn_primary.get_theme_stylebox("normal") as StyleBoxFlat
	check(pn != null and pn.bg_color.is_equal_approx(T.A_AMBER), key + "/results: primary must be amber")
	check(r.btn_secondary.visible and r.btn_secondary.text == "Replay", key + "/results: Replay missing")
	var sn := r.btn_secondary.get_theme_stylebox("normal") as StyleBoxFlat
	check(sn != null and not sn.bg_color.is_equal_approx(T.A_AMBER), key + "/results: Replay must not be amber")
	check(r.btn_campaign.visible and r.btn_campaign.text == "Return to Campaign", key + "/results: Return to Campaign missing")
	for ab in [r.btn_primary, r.btn_secondary, r.btn_campaign]:
		var b := ab as Button
		check(b.get_global_rect().size.y >= 43.5 and _rect_in_view(b.get_global_rect(), vp, 2.5), key + "/results: action %s under 44 px or outside view" % b.name)
	# One band, no overlap between patch, results and actions.
	var bands: Dictionary = r.band_rects
	check(bands.has("patch") and bands.has("results") and bands.has("actions"), key + "/results: band rects missing")
	if bands.has("patch"):
		var pr: Rect2 = bands["patch"]
		var mr: Rect2 = bands["results"]
		var ar: Rect2 = bands["actions"]
		check(pr.end.x <= mr.position.x + 0.5, key + "/results: patch overlaps results band")
		check(mr.end.x <= ar.position.x + 0.5, key + "/results: results overlaps actions band")
		for ab2 in [r.btn_primary, r.btn_secondary, r.btn_campaign]:
			var b2 := ab2 as Button
			check(ar.grow(2.0).encloses(b2.get_global_rect()), key + "/results: action %s outside the actions band" % b2.name)
		# No visible label may sit in another band.
		for lb in [r.lbl_label, r.lbl_headline, r.lbl_xp, r.lbl_rank, r.result_rows[0], r.result_rows[1], r.result_rows[2]]:
			var lc := lb as Control
			check(mr.grow(3.0).encloses(lc.get_global_rect()), key + "/results: label %s outside the results band" % lc.name)
	# No scroll, no dialog panel, no raw logs.
	var scrolls := 0
	for raw in r.find_children("*", "ScrollContainer", true, false):
		if (raw as Control).is_visible_in_tree():
			scrolls += 1
	check(scrolls == 0, key + "/results: Results must not scroll")
	for raw in r.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree():
			continue
		check(not l.text.contains("Mission Duration:") and not l.text.contains("Remaining Propellant") and not l.text.contains("->"), key + "/results: raw log text visible on '%s': %s" % [str(l.name), l.text.substr(0, 36)])
	# Motion: slow drift stops under Reduce motion.
	MotionScript.set_reduced(true)
	r.apply_layout(vp)
	await _frames(4)
	var base_pos: Vector2 = r.sunrise.position
	check(base_pos.is_equal_approx(r._sun_base_pos), key + "/results: sunrise must not drift under Reduce motion")
	MotionScript.set_reduced(false)
	# Five-second question: find Next Mission (visible, amber, in the band).
	check(_on_screen(r.btn_primary, vp), key + "/results: Next Mission not on screen")
	_check_visible_text_and_targets(r, vp, key + "/results")
	# Failure: FLIGHT ENDED, existing retry action is amber, duplicate Replay hidden.
	_menu.set_result_context({"mission_id": "earth_coastal_01", "failure_reason": "TWR too low at liftoff", "xp_gained": 0, "xp_after": 120, "rank": "Cadet", "mission_name": "Coastal Flight / 01", "planet_name": "Earth"})
	_menu.show_results(false, 80.0, 0.0, 0.0, false, true)
	await _frames(6)
	_menu._layout_responsive()
	await _frames(2)
	r = _menu._r22_results
	check(r.lbl_label.text == "FLIGHT ENDED", key + "/results: failure label wrong: " + r.lbl_label.text)
	check(r.lbl_label.get_theme_color("font_color").is_equal_approx(T.A_STOP), key + "/results: failure label must use stop colour")
	check(r.btn_primary.text == "Build Rocket" and not r.btn_primary.disabled, key + "/results: stronger-rocket failure primary wrong: " + r.btn_primary.text)
	check(r.btn_secondary.visible and r.btn_secondary.text == "Replay" and r.btn_campaign.visible, key + "/results: failure with Build Rocket should keep Replay and Campaign")
	_menu.set_result_context({"mission_id": "earth_coastal_01", "failure_reason": "landing error", "xp_gained": 0, "xp_after": 120, "rank": "Cadet", "mission_name": "Coastal Flight / 01", "planet_name": "Earth"})
	_menu.show_results(false, 95.0, 100.0, 100.0, false, false)
	await _frames(6)
	r = _menu._r22_results
	check(r.lbl_label.text == "FLIGHT ENDED", key + "/results: retry failure label wrong")
	check(r.btn_primary.text == "Fly Again" and not r.btn_primary.disabled, key + "/results: retry failure primary wrong: " + r.btn_primary.text)
	check(not r.btn_secondary.visible, key + "/results: retry failure must not show a second Replay")
	check(r.btn_campaign.visible, key + "/results: retry failure must keep Return to Campaign")
	# Campaign complete: primary Campaign and no duplicate text action.
	_seed_success_context("I12", 0, 7500)
	_menu.show_results(true, 200.0, 100.0, 100.0, true, true)
	await _frames(6)
	r = _menu._r22_results
	check(r.btn_primary.text == "Campaign" and r.btn_primary.disabled == false, key + "/results: campaign-complete primary wrong")
	check(not r.btn_campaign.visible, key + "/results: campaign-complete must hide duplicate Return to Campaign")
	# Go to Campaign from Results (the text action) verifies the Results -> Campaign path.
	_seed_success_context("earth_coastal_01", 120, 120)
	_menu.show_results(true, 132.0, 1000.0, 900.0, true, true)
	await _frames(6)
	_menu._layout_responsive()
	await _frames(2)
	r = _menu._r22_results
	r.btn_campaign.pressed.emit()
	await _frames(7)
	check(_menu.is_campaign_open(), key + "/results: Return to Campaign did not open Campaign")
	check(not _menu.get_node("ResultsScreen").visible, key + "/results: Results still visible after Return to Campaign")
	_menu._close_campaign_view()
	await _frames(4)
	_menu.show_title(true)
	await _frames(3)

func run() -> void:
	_reset()
	_section_assets_and_static()
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(5)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	_menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(3)
	for si in SIZES.size():
		var vp: Vector2 = SIZES[si]
		var key := "%dx%d" % [int(vp.x), int(vp.y)]
		_reset()
		await _set_viewport(vp)
		_menu._set_tier(QualityTier.Tier.HIGH)
		await _frames(2)
		await _section_campaign(vp, key)
		await _section_tech_tree(vp, key, si == 0)
		await _section_preflight(vp, key)
		await _section_results(vp, key)
	print("ROUND22_MENU_LOOK %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks_run, failures.size()])
	for f in failures:
		print("FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
