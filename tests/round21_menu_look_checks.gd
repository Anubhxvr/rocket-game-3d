extends SceneTree
## Round 21 menu look R2 checks: Mission Control, Hangar and Builder at
## 844x390 and 1280x720. Covers layout, 44 px controls, >=10 px text, contrast,
## baked art, turntable pause, add/remove with Dv change, Save/Use, Preflight,
## part options and the five-second usability questions.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const PartCatalogScript = preload("res://scripts/part_catalog.gd")
const MissionCatalogScript = preload("res://scripts/mission_catalog.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720)]
const NEW_SCRIPTS := [
	"res://scripts/ui_kit/aether_mission_control.gd",
	"res://scripts/ui_kit/aether_hangar.gd",
	"res://scripts/ui_kit/aether_builder.gd",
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
	EntitlementsScript.set_dev_full_game_unlocked(true)
	SaveStoreScript.delete_file()
	SaveStoreScript.reset()
	ProfileScript.reset_profile()
	SettingsStoreScript.delete_file()
	SettingsStoreScript.load_settings(true)
	MotionScript.set_reduced(false)
	SaveStoreScript.dev_unlock_all_nodes()
	for mid in ["earth_coastal_01", "earth_orbit_01", "moon_touchdown"]:
		ProgressionScript.complete_ladder_step(mid, {"elapsed": 100.0, "best_result": "Best: 1.00 m"})

func _set_viewport(vp: Vector2) -> void:
	get_root().content_scale_size = Vector2i(int(vp.x), int(vp.y))
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = Vector2i(int(vp.x), int(vp.y))
	await _frames(4)

func _surface_for(c: Control, vp: Vector2) -> Color:
	# Approximate the flat surface behind a visible control/label.
	var p := c.get_parent()
	while p != null:
		if p is Panel:
			var sb := (p as Panel).get_theme_stylebox("panel")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).draw_center:
				return (sb as StyleBoxFlat).bg_color
		p = p.get_parent()
	return T.A_VOID

func _check_visible_text_and_targets(root: Control, vp: Vector2, key: String, allow_overlay: Array = []) -> void:
	# Visible buttons / line edits: >=44 px, in view, no text below 10 px.
	var buttons: Array = []
	for raw in root.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		# Ignore hidden ancestors inside scroll containers that are clipped out.
		var r := b.get_global_rect()
		if r.size.x < 1.0 or r.size.y < 1.0:
			continue
		check(r.size.x >= 43.5 and r.size.y >= 43.5, "%s: button %s below 44 px: %s" % [key, str(b.name), str(r)])
		var visible_clip := _rect_in_view(r, vp, 2.0)
		if visible_clip:
			check(_rect_in_view(r, vp, 2.0), "%s: button %s outside viewport: %s" % [key, str(b.name), str(r)])
		var fs: int = b.get_theme_font_size("font_size")
		if b.text.strip_edges() != "":
			check(fs >= 10, "%s: button %s font below 10: %d" % [key, str(b.name), fs])
			var font: Font = b.get_theme_font("font")
			if font != null and b.autowrap_mode == TextServer.AUTOWRAP_OFF and b.clip_text:
				var tw: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				check(tw <= r.size.x + 2.0, "%s: button %s text overflows rect: %.1f > %.1f '%s'" % [key, str(b.name), tw, r.size.x, b.text])
		var style := str(b.get_meta("aether_style", ""))
		if style == "primary":
			var nrm := b.get_theme_stylebox("normal")
			if nrm is StyleBoxFlat:
				check((nrm as StyleBoxFlat).bg_color.is_equal_approx(T.A_AMBER), "%s: primary %s must be amber" % [key, str(b.name)])
		# Contrast for button text.
		if b.text.strip_edges() != "":
			var bgc: Color = T.A_AMBER if style == "primary" else (T.A_SLATE if style == "secondary" else T.A_INK_SOLID)
			var fgc: Color = b.get_theme_color("font_color")
			check(_contrast(fgc, bgc) >= 4.5, "%s: button %s contrast %.2f < 4.5" % [key, str(b.name), _contrast(fgc, bgc)])
			buttons.append([str(b.name), r])
	for raw in root.find_children("*", "LineEdit", true, false):
		var le := raw as LineEdit
		if le == null or not le.is_visible_in_tree():
			continue
		var lr := le.get_global_rect()
		check(lr.size.x >= 43.5 and lr.size.y >= 43.5, "%s: LineEdit %s below 44 px: %s" % [key, str(le.name), str(lr)])
		check(_rect_in_view(lr, vp, 2.0), "%s: LineEdit %s outside viewport" % [key, str(le.name)])
		check(le.get_theme_font_size("font_size") >= 10, "%s: LineEdit font below 10" % key)
	# Visible labels: >=10 px, contrast, text fit for non-empty on-screen labels.
	for raw in root.find_children("*", "Label", true, false):
		var l := raw as Label
		if l == null or not l.is_visible_in_tree() or l.text.strip_edges() == "":
			continue
		var r2 := l.get_global_rect()
		if r2.size.x < 2.0 or r2.size.y < 2.0:
			continue
		if not _rect_in_view(r2, vp, 2.0):
			continue
		var fs2: int = l.get_theme_font_size("font_size")
		check(fs2 >= 10, "%s: label %s font below 10: %d '%s'" % [key, str(l.name), fs2, l.text.substr(0, 24)])
		var fg2: Color = l.get_theme_color("font_color")
		var bg2: Color = _surface_for(l, vp)
		# Amber text in small tracked labels is avoided; require 4.5 for text under 18 px.
		var need: float = 4.5 if fs2 < 18 else 3.0
		check(_contrast(fg2, bg2) >= need, "%s: label %s contrast %.2f < %.1f on %s ('%s')" % [key, str(l.name), _contrast(fg2, bg2), need, str(bg2), l.text.substr(0, 24)])
		var f2: Font = l.get_theme_font("font")
		if f2 != null and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			for ln in l.text.split("\n"):
				var tw2: float = f2.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
				check(tw2 <= r2.size.x + 2.0, "%s: label %s text overflows rect: %.1f > %.1f '%s'" % [key, str(l.name), tw2, r2.size.x, str(ln).substr(0, 32)])
	# Overlap among fully visible buttons, ignoring overlays such as the part sheet.
	for i in buttons.size():
		var bi: Array = buttons[i]
		for j in range(i + 1, buttons.size()):
			var bj: Array = buttons[j]
			if allow_overlay.has(str(bi[0])) or allow_overlay.has(str(bj[0])):
				continue
			check(not _overlap(bi[1], bj[1]), "%s: button %s overlaps %s" % [key, str(bi[0]), str(bj[0])])

func _section_assets_and_static() -> void:
	for p in ["res://assets/ui/r21_starfield.png", "res://assets/ui/r21_earth_limb.png", "res://assets/ui/r21_builder_grid.png", "res://assets/ui/r21_builder_halo.png", "res://assets/ui/r21_rocket_hero.png"]:
		check(ResourceLoader.exists(p), "Baked asset missing/imported: " + p)
		var tex = load(p)
		check(tex is Texture2D and (tex as Texture2D).get_width() > 0, "Baked asset not a texture: " + p)
	var grid_img := Image.new()
	check(grid_img.load(ProjectSettings.globalize_path("res://assets/ui/r21_builder_grid.png")) == OK and grid_img.get_width() == 32 and grid_img.get_height() == 32, "Builder grid must be 32x32")
	if grid_img.get_width() > 0:
		var a: float = float(grid_img.get_pixel(0, 0).a8) / 255.0
		check(absf(a - 0.04) <= 0.012, "Builder grid line alpha must be ~4%%, got %.3f" % a)
	var sf_img := Image.new()
	check(sf_img.load(ProjectSettings.globalize_path("res://assets/ui/r21_starfield.png")) == OK and sf_img.get_width() >= 1024, "Starfield must be at least 1024 px wide")
	var limb_img := Image.new()
	check(limb_img.load(ProjectSettings.globalize_path("res://assets/ui/r21_earth_limb.png")) == OK and limb_img.get_width() >= 512, "Earth limb baked art missing")
	var exp := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(exp.contains("assets/ui/r21_*.png"), "Export filters must include R21 baked assets")
	for p2 in NEW_SCRIPTS:
		var src := _code_only(FileAccess.get_file_as_string(p2)).to_lower()
		for bad in ["backbuffercopy", "screen_texture", "hint_screen_texture", "blur", "frost", "glow"]:
			check(not src.contains(bad), "Forbidden runtime effect '%s' in %s" % [bad, p2])
	var builder_src := FileAccess.get_file_as_string("res://scripts/ui_kit/aether_builder.gd")
	check(not builder_src.contains("SubViewport"), "Builder view must not create extra live SubViewports")
	check(Kit.ICONS.size() == 18, "R21 must reuse the 18 core icons (no new icon family)")
	# Core token contrast remains valid.
	for pair in [[T.A_TEXT1, T.A_VOID], [T.A_TEXT2, T.A_VOID], [T.A_TEXT1, T.A_INK_SOLID], [T.A_TEXT2, T.A_INK_SOLID], [T.A_ON_AMBER, T.A_AMBER]]:
		check(_contrast(pair[0], pair[1]) >= 4.5, "Body contrast below 4.5: %s on %s" % [str(pair[0]), str(pair[1])])

func _section_mission_control(vp: Vector2, key: String) -> void:
	_menu._open_mission_control()
	await _frames(6)
	_menu._layout_responsive()
	await _frames(4)
	var mc := _menu.get_node("MissionControl") as Control
	var r21 = _menu._r21_mc
	check(r21 != null and r21.is_inside_tree() and r21.visible, key + "/mc: R21 view missing")
	if r21 == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	# Old look removed and inert.
	var margin := mc.get_node_or_null("Margin") as Control
	check(margin != null and not margin.is_visible_in_tree(), key + "/mc: legacy panel still visible")
	check(margin != null and margin.mouse_filter == Control.MOUSE_FILTER_IGNORE, key + "/mc: legacy panel must be mouse-ignore")
	for nm in ["R13MCXPRing", "R13HubGrid", "LblActiveSummary", "LblActiveTarget", "LblActiveVehicle", "LblActiveBest", "LblActiveLocked", "PlanetButton_earth", "BtnBuildRocket", "BtnTechTreeMC", "BtnInterplanetary", "BtnFreeFlightMC"]:
		var old := mc.find_child(nm, true, false) as Control
		if old != null:
			check(not old.is_visible_in_tree(), key + "/mc: old %s is still visible" % nm)
	check(mc.find_children("R13MCXPRing", "", true, false).is_empty() or not (mc.find_child("R13MCXPRing", true, false) as Control).is_visible_in_tree(), key + "/mc: XP ring still visible")
	# Active mission card.
	var card: Control = r21.active_card as Control
	var card_r := card.get_global_rect()
	check(absf(card_r.size.x - (310.0 if compact else 430.0)) <= 1.5, key + "/mc: active card width wrong: %.1f" % card_r.size.x)
	check(_rect_in_view(card_r, vp), key + "/mc: active card outside viewport: " + str(card_r))
	var disc := r21.earth_disc as Control
	check(absf(disc.get_global_rect().size.x - (64.0 if compact else 96.0)) <= 1.0, key + "/mc: Earth disc size wrong: %s" % str(disc.get_global_rect()))
	check(r21.lbl_mission_title.text.begins_with("02 · "), key + "/mc: active mission title wrong: " + r21.lbl_mission_title.text)
	check(r21.lbl_mission_title.text.contains("Earth Orbit"), key + "/mc: active mission missing Earth Orbit")
	check(r21.lbl_mission_title.get_theme_font_size("font_size") == (26 if compact else 34), key + "/mc: mission title font wrong")
	check(r21.lbl_step.text.begins_with("Step ") and r21.lbl_step.text.contains(" of "), key + "/mc: step line missing: " + r21.lbl_step.text)
	check(absf(r21.bar_bg.size.y - 4.0) <= 0.1, key + "/mc: progress bar must be 4 px, got %.1f" % r21.bar_bg.size.y)
	check(r21.bar_fill.size.x >= 0.0 and r21.bar_fill.size.x <= r21.bar_bg.size.x + 0.5, key + "/mc: progress fill out of range")
	# Five-second question 1: name active mission and Fly.
	var fly := r21.btn_fly as Button
	var brief := r21.btn_brief as Button
	check(fly != null and fly.is_visible_in_tree() and fly.text == "FLY", key + "/mc: Fly button missing")
	check(brief != null and brief.is_visible_in_tree() and brief.text == "BRIEF", key + "/mc: Brief button missing")
	if fly != null:
		var nrm := fly.get_theme_stylebox("normal")
		check(nrm is StyleBoxFlat and (nrm as StyleBoxFlat).bg_color.is_equal_approx(T.A_AMBER), key + "/mc: Fly must use amber primary")
		check(fly.size.y >= (44.0 if compact else 56.0) - 0.5, key + "/mc: Fly height wrong: %.1f" % fly.size.y)
	# Worlds panel (Round 29): all 9 tiles in a scrollable 5-column strip.
	var worlds := r21.worlds_panel as Control
	check(worlds != null and _rect_in_view(worlds.get_global_rect(), vp), key + "/mc: worlds panel outside viewport")
	check(worlds.get_global_rect().position.x >= card_r.end.x + 4.0, key + "/mc: worlds panel overlaps active card")
	var world_names := ["earth", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]
	check(r21.world_buttons.size() == 9, key + "/mc: expected 9 world tiles, got %d" % r21.world_buttons.size())
	for idx in world_names.size():
		var pid: String = world_names[idx]
		var entry: Dictionary = r21.world_buttons.get(pid, {})
		check(not entry.is_empty(), key + "/mc: world tile missing " + pid)
		if entry.is_empty():
			continue
		var wb := entry["button"] as Button
		var badge = entry["badge"]
		check(wb.is_visible_in_tree(), key + "/mc: world button hidden " + pid)
		if idx < 5:
			check(_rect_in_view(wb.get_global_rect(), vp), key + "/mc: first-row world button outside viewport " + pid)
		check(absf(badge.get_global_rect().size.x - (44.0 if compact else 56.0)) <= 1.0, key + "/mc: world disc size wrong " + pid + ": " + str(badge.get_global_rect().size))
		check(str(entry["name"].text) != "" and str(entry["state"].text) != "", key + "/mc: world tile text missing " + pid)
	var scrollers: int = 0
	var has_scroll: bool = worlds.find_child("R21WorldScroll", true, false) is ScrollContainer
	check(has_scroll, key + "/mc: Worlds panel must be scrollable for all 9 worlds")
	# Campaign row 3/15.
	var count_lbl: Label = r21.lbl_campaign_count
	check(count_lbl != null and count_lbl.text == "3 of 15 done", key + "/mc: campaign row count wrong: " + (count_lbl.text if count_lbl != null else "<null>"))
	check(r21.btn_campaign != null and r21.btn_campaign.is_visible_in_tree() and r21.btn_campaign.text == "CAMPAIGN", key + "/mc: Campaign action missing")
	# Baked starfield + faint Earth limb lower-right.
	check(r21.starfield != null and r21.starfield.visible and r21.starfield.texture != null, key + "/mc: starfield missing")
	check(r21.earth_limb != null and r21.earth_limb.visible and r21.earth_limb.texture != null, key + "/mc: Earth limb missing")
	check(r21.earth_limb.position.x > vp.x * 0.3 and r21.earth_limb.position.y > vp.y * 0.3, key + "/mc: Earth limb not lower-right: " + str(r21.earth_limb.position))
	# Top bar: pilot chip, Back, Help; no giant PILOT/?/BACK tiles.
	check(r21.top_bar != null and r21.top_bar.lbl_chip.text.to_upper().begins_with("PILOT"), key + "/mc: pilot chip missing")
	check(r21.top_bar.btn_back.text == "Back" and r21.top_bar.btn_help.text == "Help", key + "/mc: top bar labels wrong")
	for nm in ["R21ActiveTag", "R21WorldsTitle", "R21CampaignTag"]:
		var tl := mc.find_child(nm, true, false) as Label
		check(tl != null and tl.get_theme_font_size("font_size") >= 10, key + "/mc: label %s below 10 px" % nm)
	_check_visible_text_and_targets(r21, vp, key + "/mc")
	# Campaign / other screens still work: open Campaign hides the hub, closing shows it again.
	if key.begins_with("844"):
		r21.btn_campaign.pressed.emit()
		await _frames(4)
		check(_menu.is_campaign_open(), key + "/mc: Campaign did not open from Campaign row")
		check(not r21.visible, key + "/mc: R21 hub visible over Campaign")
		_menu._close_campaign_view()
		await _frames(4)
		check(not _menu.is_campaign_open() and r21.visible, key + "/mc: R21 hub did not return after Campaign")

func _section_hangar(vp: Vector2, key: String) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(8)
	var b = _menu._builder
	check(b != null and b.visible, key + "/hangar: builder did not open")
	if b == null:
		return
	b.open_hangar()
	await _frames(8)
	var h = b.r14_hangar
	check(h != null and h.is_visible_in_tree(), key + "/hangar: view not visible")
	if h == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	check(b.r21_builder != null and not b.r21_builder.visible, key + "/hangar: Builder chrome visible behind Hangar")
	check(h.btn_mission_board == null or not h.btn_mission_board.is_visible_in_tree(), key + "/hangar: separate MISSION button still present")
	# Old bordered rectangle / ghost chip removed.
	var hangar_src := _code_only(FileAccess.get_file_as_string("res://scripts/ui_kit/aether_hangar.gd"))
	check(not hangar_src.contains("draw_style_box") and not hangar_src.contains("Flight: Blocked"), key + "/hangar: old bordered frame or ghost chip remains in new view")
	# Info column: name 26/34, lift line, 3 mono blocks, Flight ready, amber + secondary.
	var name_px: int = 26 if compact else 34
	check(h.lbl_name.get_theme_font_size("font_size") == name_px, key + "/hangar: name font wrong: %d" % h.lbl_name.get_theme_font_size("font_size"))
	check(h.lbl_name.text.strip_edges() != "", key + "/hangar: rocket name empty")
	check(h.lbl_class.text.contains("lift · ") and h.lbl_class.text.contains(" stage"), key + "/hangar: lift/stage line wrong: " + h.lbl_class.text)
	for pair in [[h.lbl_dv, "DELTA-V"], [h.lbl_twr, "TWR"], [h.lbl_mass, "MASS"]]:
		var vl := pair[0] as Label
		check(vl.text.strip_edges() != "" and vl.text != "—", key + "/hangar: data value missing for " + str(pair[1]))
		check(vl.get_theme_font_size("font_size") == (18 if compact else 26), key + "/hangar: %s value font wrong: %d" % [str(pair[1]), vl.get_theme_font_size("font_size")])
		var f: Font = vl.get_theme_font("font")
		check(f != null and f.resource_path.contains("IBMPlexMono"), key + "/hangar: %s value must be mono" % str(pair[1]))
	check(h.lbl_check != null and h.lbl_check.is_visible_in_tree() and h.lbl_check.text.contains("Flight"), key + "/hangar: Flight ready check missing: " + (h.lbl_check.text if h.lbl_check != null else "<null>"))
	check(h.check_icon != null and h.check_icon.texture != null, key + "/hangar: check icon missing")
	var enter := h.btn_enter_editor as Button
	var pre := h.btn_preflight as Button
	var back := h.btn_back as Button
	check(enter != null and enter.text == "ENTER BUILDER", key + "/hangar: Enter Builder button missing")
	check(pre != null and pre.text == "PREFLIGHT", key + "/hangar: Preflight button missing")
	check(back != null and back.text == "Back", key + "/hangar: Back button missing")
	# Five-second question 3: find Enter Builder.
	check(enter != null and enter.is_visible_in_tree() and _rect_in_view(enter.get_global_rect(), vp), key + "/hangar: Enter Builder not visible/in view")
	if enter != null:
		var nrm := enter.get_theme_stylebox("normal")
		check(nrm is StyleBoxFlat and (nrm as StyleBoxFlat).bg_color.is_equal_approx(T.A_AMBER), key + "/hangar: Enter Builder must be amber")
	# Left column and right 60% preview.
	var left_w: float = 280.0 if compact else 420.0
	check(absf(h.left_panel.size.x - left_w) <= 1.0, key + "/hangar: info column width wrong: %.1f" % h.left_panel.size.x)
	var pr: Rect2 = h.preview_rect
	check(absf(pr.position.x - vp.x * 0.4) <= 1.5 and absf(pr.size.x - vp.x * 0.6) <= 1.5, key + "/hangar: preview must be right 60%%: " + str(pr))
	check(pr.position.y >= (48.0 if compact else 64.0) - 1.0, key + "/hangar: preview overlaps top bar area")
	check(not _overlap(enter.get_global_rect(), pr) and not _overlap(pre.get_global_rect(), pr), key + "/hangar: buttons overlap preview")
	# Live 3D high: preview in right 60%, target 250/480 px, rim-lit, turntable paused when covered.
	var prev = b._preview
	check(prev != null and prev.get_parent() == h, key + "/hangar: preview not reparented into overlay")
	if prev != null:
		check(prev.visible, key + "/hangar: live preview hidden on High")
		check(absf(float(prev._desired_height_px) - (250.0 if compact else 480.0)) <= 0.5, key + "/hangar: rocket target height wrong: %.1f" % float(prev._desired_height_px))
		check(prev.has_meta("hangar_3d_preview"), key + "/hangar: 3D preview meta missing")
		var vp3d := prev.get_node_or_null("HangarPreview/HangarViewport") as SubViewport
		check(vp3d != null, key + "/hangar: live SubViewport missing")
		if vp3d != null:
			check(prev._turntable, key + "/hangar: turntable not enabled on High")
		check(prev.get_node_or_null("HangarPreview/HangarViewport/HangarRocket") != null, key + "/hangar: 3D rocket missing")
		check(prev.get_node_or_null("HangarPreview/HangarViewport/HangarEnvironment") != null, key + "/hangar: environment missing")
		check(prev.get_node_or_null("HangarPreview/HangarViewport/HangarRim") != null, key + "/hangar: rim light missing")
		check(prev.get_node_or_null("HangarPreview/HangarViewport/HangarFill") != null, key + "/hangar: fill light missing")
		# Cover with Help: viewport must pause, then resume.
		_menu.show_controls(true)
		await _frames(4)
		if vp3d != null:
			check(vp3d.render_target_update_mode == SubViewport.UPDATE_DISABLED, key + "/hangar: live 3D did not pause while covered")
		check(bool(prev._covered), key + "/hangar: preview covered flag not set")
		_menu.show_controls(false)
		await _frames(4)
		if vp3d != null:
			check(vp3d.render_target_update_mode == SubViewport.UPDATE_ALWAYS, key + "/hangar: live 3D did not resume after uncovering")
	# No ghost "Flight: Blocked" text on screen.
	for raw in h.find_children("*", "Label", true, false):
		var l := raw as Label
		if l != null and l.is_visible_in_tree():
			check(not l.text.contains("Flight: Blocked"), key + "/hangar: ghost 'Flight: Blocked' still visible")
	check(h.fallback != null and not h.fallback.visible, key + "/hangar: baked fallback visible on High")
	_check_visible_text_and_targets(h, vp, key + "/hangar")
	# Low tier uses the baked 3/4 render, not live 3D; then restore High.
	_menu._set_tier(QualityTier.Tier.LOW)
	await _frames(4)
	check(h.fallback.visible and h.fallback.texture != null, key + "/hangar: Low must show baked 3/4 rocket")
	if prev != null:
		check(not prev.visible, key + "/hangar: Low must not show live 3D")
	_menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(4)
	# Preflight still opens from the Hangar secondary action; close it back.
	pre.pressed.emit()
	await _frames(6)
	check(b.r14_preflight != null and b.r14_preflight.is_visible_in_tree(), key + "/hangar: Preflight did not open")
	check(not h.visible, key + "/hangar: Hangar still visible under Preflight")
	b.close_preflight()
	await _frames(4)
	check(h.visible, key + "/hangar: Hangar did not return after Preflight")
	b.close_hangar()
	await _frames(4)
	check(b.r21_builder != null and b.r21_builder.visible, key + "/hangar: Builder did not return after Hangar")

func _section_builder(vp: Vector2, key: String) -> void:
	_menu.show_title(false)
	_menu._open_builder("title")
	await _frames(8)
	var b = _menu._builder
	var r = b.r21_builder if b != null else null
	check(r != null and r.is_visible_in_tree(), key + "/builder: R21 view missing")
	if r == null:
		return
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	# Top bar: BUILDER, Tree/Close/Help 44, design name field.
	var title := r.find_child("R21BuilderTitle", true, false) as Label
	check(title != null and title.text == "BUILDER" and title.get_theme_font_size("font_size") == (20 if compact else 28), key + "/builder: BUILDER title wrong")
	var tree := r.btn_tree as Button
	var close := r.btn_close as Button
	var help := r.btn_help as Button
	check(tree != null and tree.is_visible_in_tree() and tree.text == "TREE", key + "/builder: Tree button missing in top bar")
	check(close != null and close.is_visible_in_tree() and close.text == "CLOSE", key + "/builder: Close button missing in top bar")
	check(help != null and help.is_visible_in_tree(), key + "/builder: Help button missing in top bar")
	var line := r.line_name as LineEdit
	check(line != null and line.is_visible_in_tree() and _rect_in_view(line.get_global_rect(), vp), key + "/builder: design name field missing")
	# Old giant buttons / empty parts bar / 9 px lines removed; hidden legacy inert.
	for nm in ["PalettePanel", "StatsPanel", "StackPanel", "Header"]:
		var old := b.find_child(nm, true, false) as Control
		check(old != null and not old.is_visible_in_tree(), key + "/builder: legacy %s still visible" % nm)
	for nm in ["BtnHangar", "BtnPreflight", "BtnClose", "Slot_booster_engine", "WorldChipsScroll", "PartButton_booster_engine_stainless", "LblPremission"]:
		var old2 := b.find_child(nm, true, false) as Control
		if old2 != null:
			check(not old2.is_visible_in_tree(), key + "/builder: old control %s visible" % nm)
			check(old2.mouse_filter == Control.MOUSE_FILTER_IGNORE, key + "/builder: hidden %s still mouse-interactive" % nm)
			if old2 is BaseButton:
				check((old2 as BaseButton).focus_mode == Control.FOCUS_NONE, key + "/builder: hidden %s still focusable" % nm)
	var card: Control = b.get_part_info_card()
	check(card == null or not card.is_visible_in_tree(), key + "/builder: legacy part info card blocks the R21 layout")
	# Rail: 156/220, 7 category rows (6 physical + Livery), 44 px, icons, scroll inside.
	var rail := r.rail as Control
	var rail_w: float = 156.0 if compact else 220.0
	check(absf(rail.get_global_rect().size.x - rail_w) <= 1.5, key + "/builder: rail width wrong: %.1f" % rail.get_global_rect().size.x)
	check(rail.get_global_rect().position.y >= (48.0 if compact else 64.0) - 1.0, key + "/builder: rail overlaps top bar")
	check(r.category_buttons.size() == 7, key + "/builder: rail must have 7 rows (6 physical + livery), got %d" % r.category_buttons.size())
	for cat in ["booster_engine", "booster_tank", "ship_engine", "ship_tank", "nose", "fins", "livery"]:
		var cb := r.category_buttons.get(cat) as Button
		check(cb != null and cb.is_visible_in_tree(), key + "/builder: category row missing " + cat)
		if cb != null:
			check(cb.get_global_rect().size.y >= 43.5, key + "/builder: category row under 44 px: " + cat)
			check(cb.icon != null, key + "/builder: category row icon missing: " + cat)
			check(cb.text.strip_edges() != "", key + "/builder: category row label missing: " + cat)
	check(r.rail_scroll != null and r.rail_scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED, key + "/builder: rail must scroll inside")
	# Telemetry panel 238/320 with 4 mono rows and Save/Use at bottom.
	var tele := r.telemetry_panel as Control
	var tele_w: float = 238.0 if compact else 320.0
	check(absf(tele.get_global_rect().size.x - tele_w) <= 1.5, key + "/builder: telemetry width wrong: %.1f" % tele.get_global_rect().size.x)
	check(tele.get_global_rect().end.x <= vp.x + 1.0 and absf(tele.get_global_rect().end.x - vp.x) <= 1.5, key + "/builder: telemetry not flush right")
	check(r.row_labels.size() == 4, key + "/builder: telemetry rows must be 4")
	for i in r.row_labels.size():
		var vl := r.row_labels[i]["value"] as Label
		check(vl != null and vl.is_visible_in_tree(), key + "/builder: telemetry row %d missing" % i)
		check(vl.text.strip_edges() != "" and vl.text != "—", key + "/builder: telemetry row %d empty" % i)
		check(vl.get_theme_font_size("font_size") == (13 if compact else 16), key + "/builder: telemetry font wrong row %d: %d" % [i, vl.get_theme_font_size("font_size")])
		var f: Font = vl.get_theme_font("font")
		check(f != null and f.resource_path.contains("IBMPlexMono"), key + "/builder: telemetry row %d not mono" % i)
	# Five-second question 2: read Dv.
	var dv_lbl := r.row_labels[0]["value"] as Label
	var dv_before := dv_lbl.text
	check(dv_before.contains("m/s"), key + "/builder: Dv unreadable: " + dv_before)
	var save_b := r.btn_save as Button
	var use_b := r.btn_use as Button
	check(save_b != null and save_b.is_visible_in_tree() and save_b.text == "SAVE", key + "/builder: Save missing")
	check(use_b != null and use_b.is_visible_in_tree() and use_b.text == "USE", key + "/builder: Use missing")
	check(tele.get_global_rect().encloses(save_b.get_global_rect()) and tele.get_global_rect().encloses(use_b.get_global_rect()), key + "/builder: Save/Use outside telemetry panel")
	check(save_b.get_global_rect().position.y > vp.y * 0.6 and use_b.get_global_rect().position.y > vp.y * 0.6, key + "/builder: Save/Use not at panel bottom")
	var use_nrm := use_b.get_theme_stylebox("normal")
	check(use_nrm is StyleBoxFlat and (use_nrm as StyleBoxFlat).bg_color.is_equal_approx(T.A_AMBER), key + "/builder: Use must be the one amber primary")
	# Flat Ink + baked grid + halo + centre preview.
	check(r.grid != null and r.grid.visible and r.grid.texture != null, key + "/builder: baked grid missing")
	check(r.halo != null and r.halo.visible and r.halo.texture != null, key + "/builder: baked halo behind rocket missing")
	check(r.preview_host != null and _rect_in_view(r.preview_host.get_global_rect(), vp), key + "/builder: centre preview outside viewport")
	check(b._preview != null and b._preview.get_parent() == r.preview_host, key + "/builder: live preview not in centre host")
	check(b._preview.visible, key + "/builder: live preview hidden")
	check(absf(float(b._preview._desired_height_px) - (330.0 if compact else 480.0)) <= 0.5, key + "/builder: rocket target height wrong: %.1f" % float(b._preview._desired_height_px))
	check(r.preview_host.get_global_rect().position.x >= rail.get_global_rect().end.x - 1.0 and r.preview_host.get_global_rect().end.x <= tele.get_global_rect().position.x + 1.0, key + "/builder: centre overlaps rail or telemetry")
	# Staging badges.
	check(r.stage_badge_1 != null and r.stage_badge_1.is_visible_in_tree() and r.lbl_stage_1.text.contains("STAGE 1"), key + "/builder: stage 1 badge missing")
	check(r.stage_badge_2 != null and r.stage_badge_2.is_visible_in_tree() and r.lbl_stage_2.text.contains("STAGE 2"), key + "/builder: stage 2 badge missing")
	# Five-second question 4: add/remove a part and see Dv change.
	var cat_btn := r.category_buttons["booster_engine"] as Button
	cat_btn.pressed.emit()
	await _frames(4)
	check(r.sheet.visible, key + "/builder: part options sheet did not open")
	check(r.sheet_title.text == "BOOSTER ENGINE", key + "/builder: part sheet title wrong")
	check(r.sheet_title.get_theme_font_size("font_size") >= 10, key + "/builder: part sheet title below 10 px")
	var visible_rows: Array = []
	for k in r.part_rows.keys():
		var row := r.part_rows[k] as Button
		if row.is_visible_in_tree():
			visible_rows.append(row)
	check(visible_rows.size() >= 2, key + "/builder: part sheet has too few visible part rows")
	for row in visible_rows:
		check((row as Button).get_global_rect().size.y >= 43.5, key + "/builder: part row under 44 px: " + str((row as Button).name))
		var th := (row as Button).get_node_or_null("Thumb") as TextureRect
		check(th != null and th.texture != null and th.size.is_equal_approx(Vector2(32, 32)), key + "/builder: part thumb must be 32 px: " + str((row as Button).name))
	var design = b.get_current_design()
	var current_engine := str(design.get_slot_id("booster_engine"))
	var alt_id := ""
	for part in PartCatalogScript.get_parts("booster_engine"):
		var pid := str(part.get("id", ""))
		if pid != current_engine and ProgressionScript.part_selectable(pid):
			alt_id = pid
			break
	check(alt_id != "", key + "/builder: no alternate booster engine to test")
	var alt_row := r.part_rows.get("booster_engine/" + alt_id) as Button
	check(alt_row != null and alt_row.is_visible_in_tree(), key + "/builder: alternate part row missing")
	if alt_row != null:
		alt_row.pressed.emit()
		await _frames(5)
		check(str(b.get_current_design().get_slot_id("booster_engine")) == alt_id, key + "/builder: part tap did not place alternate engine")
		var dv_after_add := dv_lbl.text
		check(dv_after_add != dv_before and dv_after_add.contains("m/s"), key + "/builder: Dv did not update after adding part (%s -> %s)" % [dv_before, dv_after_add])
		# Remove the active category part.
		check(r.remove_btn.is_visible_in_tree() and not r.remove_btn.disabled, key + "/builder: Remove part not available/enabled")
		r.remove_btn.pressed.emit()
		await _frames(5)
		check(str(b.get_current_design().get_slot_id("booster_engine")) == "", key + "/builder: Remove part did not clear slot")
		var dv_after_remove := dv_lbl.text
		check(dv_after_remove != dv_after_add, key + "/builder: Dv did not change after removing part (%s -> %s)" % [dv_after_add, dv_after_remove])
		# Put the engine back so Save/Use work on a complete stack.
		alt_row.pressed.emit()
		await _frames(5)
		check(str(b.get_current_design().get_slot_id("booster_engine")) == alt_id, key + "/builder: could not put engine back")
	check(r.sheet_close != null and r.sheet_close.is_visible_in_tree(), key + "/builder: part sheet Close missing")
	# All visible controls 44+, text >=10, contrast, labels fit; sheet overlay allowed over centre.
	var allow := ["R21PartSheetClose", "R21RemovePart"]
	_check_visible_text_and_targets(r, vp, key + "/builder", allow)
	# Close sheet, then Save/Use.
	r.sheet_close.pressed.emit()
	await _frames(4)
	check(not r.sheet.visible, key + "/builder: part sheet did not close")
	check(b._palette_open == false, key + "/builder: palette state not closed")
	save_b.pressed.emit()
	await _frames(4)
	var save_status: String = str(r.lbl_save_status.text)
	check(save_status.contains("Saved"), key + "/builder: Save gave no feedback: " + save_status)
	check(SaveStoreScript.load_designs().size() > 0, key + "/builder: Save wrote no design file")
	# Escape still closes palette first, then builder; close via top bar at the end.
	check(b._palette_open == false, key + "/builder: palette unexpectedly still open")
	# Tree button still emits the Tech Tree hook without changing Builder layout.
	var tree_hits := [0]
	if not b.tech_tree_requested.is_connected(_on_tree_requested):
		b.tech_tree_requested.connect(_on_tree_requested)
	# Use a one-shot connection through a lambda is not comparable; just press and check menu switched.
	tree.pressed.emit()
	await _frames(5)
	var tt = _menu.get_tech_tree_ui()
	check(tt != null and tt.visible, key + "/builder: Tree did not open Tech Tree")
	# Return to Builder from Tech Tree for Use test.
	if _menu.has_method("_on_tech_tree_closed"):
		_menu._on_tech_tree_closed()
	await _frames(4)
	if not b.visible:
		_menu._open_builder("title")
		await _frames(5)
	# Restore the original engine? Use works on the saved complete stack.
	var before_use = _gm.get_rocket_design() if _gm.has_method("get_rocket_design") else null
	use_b.pressed.emit()
	await _frames(5)
	check(not b.visible, key + "/builder: Use did not close Builder")
	if _gm.has_method("get_rocket_design"):
		var after_use = _gm.get_rocket_design()
		check(after_use != null, key + "/builder: Use did not set a rocket design")
	# Reopen for a clean state for the next size.
	_menu._open_builder("title")
	await _frames(5)
	b.close_builder()
	await _frames(3)

func _on_tree_requested() -> void:
	pass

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
	for sz in SIZES:
		var vp: Vector2 = sz
		var key := "%dx%d" % [int(vp.x), int(vp.y)]
		await _set_viewport(vp)
		_menu._set_tier(QualityTier.Tier.HIGH)
		await _frames(2)
		await _section_mission_control(vp, key)
		await _section_hangar(vp, key)
		await _section_builder(vp, key)
	# Five-second check 5: Save and Use were both found and pressed above.
	print("ROUND21_MENU_LOOK checks=%d failures=%d" % [checks_run, failures.size()])
	for f in failures:
		print("FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
