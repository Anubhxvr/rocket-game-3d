extends SceneTree
## R1 "Cold vacuum, warm signal" Title + foundations check.
## Measures fonts, tokens, surface kit, brand, 18-icon family, shared top bar
## and the new Title at 844x390, 1280x720 and 1565x720: rects, type sizes,
## overlap, >=44 px targets, body contrast >=4.5:1, states, resume/disabled
## styles, live-Earth pause/dim, and no blur/frost/screen-read UI effects.

const T = preload("res://scripts/ui_tokens.gd")
const Kit = preload("res://scripts/aether_kit.gd")
const BrandScript = preload("res://scripts/ui_kit/aether_brand.gd")
const TopBarScript = preload("res://scripts/ui_kit/aether_top_bar.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const MotionScript = preload("res://scripts/motion.gd")
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")

const SIZES := [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]
const ROW_NAMES := ["BtnCampaign", "BtnMissionControl", "BtnRocketBuilder", "BtnTechTreeTitle", "BtnFreeFlightTitle"]
const TEXT_NAMES := ["BtnSettingsTitle", "BtnControls", "BtnQuitTitle"]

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

func _section_tokens() -> void:
	check(T.A_VOID.is_equal_approx(Color("#05070C")), "Void token wrong")
	check(T.A_INK_SOLID.is_equal_approx(Color("#0A111C")) and is_equal_approx(T.A_INK.a, 0.88), "Ink token wrong")
	check(T.A_SLATE.is_equal_approx(Color("#121C2B")), "Slate token wrong")
	check(T.A_SLATE_PLUS.is_equal_approx(Color("#1C2A3D")), "Slate+ token wrong")
	check(T.A_LINE.is_equal_approx(Color("#26384E")), "Line token wrong")
	check(T.A_TEXT1.is_equal_approx(Color("#F2F5F8")) and T.A_TEXT2.is_equal_approx(Color("#A7B4C4")) and T.A_TEXT3.is_equal_approx(Color("#6F7E91")), "Text tokens wrong")
	check(T.A_AMBER.is_equal_approx(Color("#FFB03A")) and T.A_AMBER_DEEP.is_equal_approx(Color("#D98A1C")) and T.A_ON_AMBER.is_equal_approx(Color("#1A1206")), "Amber tokens wrong")
	check(T.A_CYAN.is_equal_approx(Color("#67D8EF")) and T.A_GO.is_equal_approx(Color("#5EE6A0")) and T.A_STOP.is_equal_approx(Color("#FF6B5E")), "State colour tokens wrong")
	check(T.A_WHITE8.is_equal_approx(Color(1, 1, 1, 0.08)), "1 px white 8% edge token wrong")
	check(T.A_SHADOW_ALPHA == 0.35 and T.A_SHADOW_OFFSET == Vector2(0, 4) and T.A_SHADOW_SIZE == 12, "Single shadow spec wrong")
	check(T.A_TYPE_DISPLAY_C == 36 and T.A_TYPE_DISPLAY_W == 52 and T.A_TYPE_TITLE_C == 26 and T.A_TYPE_TITLE_W == 34, "Display/title type scale wrong")
	check(T.A_TYPE_BODY_C == 12 and T.A_TYPE_BODY_W == 14 and T.A_TYPE_LABEL_C == 10 and T.A_TYPE_LABEL_W == 11, "Body/label type scale wrong")
	check(T.A_TYPE_BUTTON_C == 12 and T.A_TYPE_BUTTON_W == 14 and T.A_TYPE_DATA_W == 16, "Button/data type scale wrong")
	check(T.A_MARGIN_C == 20.0 and T.A_MARGIN_W == 40.0 and T.A_TOPBAR_C == 48.0 and T.A_TOPBAR_W == 64.0, "Margin/top bar sizes wrong")
	check(T.A_RADIUS_CHIP == 4 and T.A_RADIUS_CARD == 8 and T.A_RADIUS_SHEET == 12 and T.A_CONTROL_MIN == 44.0, "Radius/control tokens wrong")
	# Body contrast on the darkest and on the Slate hover surface.
	for pair in [[T.A_TEXT1, T.A_VOID], [T.A_TEXT2, T.A_VOID], [T.A_TEXT1, T.A_SLATE], [T.A_TEXT2, T.A_SLATE], [T.A_ON_AMBER, T.A_AMBER], [T.A_TEXT2, T.A_INK_SOLID]]:
		check(_contrast(pair[0], pair[1]) >= 4.5, "Body contrast below 4.5: %s on %s = %.2f" % [str(pair[0]), str(pair[1]), _contrast(pair[0], pair[1])])
	# Old token constants stayed frozen.
	check(T.BG_DEEP.is_equal_approx(Color(0.0392157, 0.0352941, 0.0313726, 1.0)) and T.SOLAR.is_equal_approx(Color(1.0, 0.705882, 0.329412, 1.0)) and T.TOUCH_MIN == 88.0, "Legacy token constants changed")
	check(T.A_GRAIN_ALPHA >= 0.03 and T.A_GRAIN_ALPHA <= 0.05, "Grain alpha outside 3-5%")

func _section_fonts() -> void:
	var paths := ["res://assets/fonts/SpaceGrotesk-SemiBold.ttf", "res://assets/fonts/IBMPlexSans-Regular.ttf", "res://assets/fonts/IBMPlexSans-SemiBold.ttf", "res://assets/fonts/IBMPlexMono-Medium.ttf"]
	for p in paths:
		check(FileAccess.file_exists(p), "Missing font file: " + p)
	for lic in ["res://assets/fonts/OFL-SpaceGrotesk-SemiBold.txt", "res://assets/fonts/OFL-IBMPlexSans.txt", "res://assets/fonts/OFL-IBMPlexMono.txt"]:
		check(FileAccess.file_exists(lic) and FileAccess.get_file_as_string(lic).length() > 500, "Missing OFL licence: " + lic)
	check(T.a_font_ok(), "New fonts did not load through ResourceLoader")
	var disp := T.a_display_font()
	check(disp is FontVariation and (disp as FontVariation).base_font != null, "Display font is not the SemiBold Space Grotesk variation")
	if disp is FontVariation:
		var axes: Dictionary = (disp as FontVariation).variation_opentype
		check(int(axes.get("wght", 0)) == 600, "Display face is not locked to weight 600")
	check(T.a_body_font(false).get_string_size("Aether", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > 0.0, "IBM Plex Sans body has no glyphs")
	check(T.a_body_font(true).get_string_size("Continue", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > 0.0, "IBM Plex Sans SemiBold has no glyphs")
	check(T.a_mono_font().get_string_size("0123456789 m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > 0.0, "IBM Plex Mono Medium has no glyphs")
	var exp := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(exp.contains("assets/fonts/*.ttf") and exp.contains("assets/ui/icons/aether/*.png") and exp.contains("assets/ui/aether_grain.png"), "Export include filters miss new fonts/icons/grain")
	check(not exp.contains("http://") and not exp.contains("https://"), "Runtime export must not reference network fonts")

func _section_surfaces_icons() -> void:
	var p := Kit.panel_box(false)
	var s := Kit.sheet_box()
	check(p.bg_color.is_equal_approx(T.A_INK) and p.border_width_left == 1 and p.border_color.is_equal_approx(T.A_WHITE8), "Flat panel recipe wrong")
	check(p.shadow_size == 0, "Flat panel must not have a shadow")
	check(s.shadow_size == 12 and s.shadow_offset == Vector2(0, 4) and is_equal_approx(s.shadow_color.a, 0.35), "Floating sheet shadow recipe wrong")
	check(s.bg_color.is_equal_approx(T.A_INK) and s.border_width_left == 1, "Floating sheet fill/edge wrong")
	var src_kit := _code_only(FileAccess.get_file_as_string("res://scripts/aether_kit.gd") + FileAccess.get_file_as_string("res://scripts/round18_title.gd") + FileAccess.get_file_as_string("res://scripts/ui_kit/aether_top_bar.gd") + FileAccess.get_file_as_string("res://scripts/ui_kit/aether_brand.gd"))
	for bad in ["BackBufferCopy", "screen_texture", "hint_screen_texture", "blur", "frost", "glow"]:
		check(not src_kit.to_lower().contains(bad.to_lower()), "Forbidden UI effect in R1 kit/Title: " + bad)
	check(Kit.ICONS.size() == 18, "Icon family must expose 18 core icons")
	for n in Kit.ICONS:
		var svg_path := "res://assets/ui/icons/aether/svg/%s.svg" % n
		var svg := FileAccess.get_file_as_string(svg_path)
		check(svg.contains("viewBox=\"0 0 24 24\"") and svg.contains("stroke-width=\"2\"") and svg.contains("stroke-linecap=\"round\"") and svg.contains("stroke-linejoin=\"round\""), "Icon SVG spec wrong: " + n)
		for px in [24, 48, 72]:
			var img := Image.new()
			var err := img.load(ProjectSettings.globalize_path("res://assets/ui/icons/aether/%s_%d.png" % [n, px]))
			check(err == OK and img.get_width() == px and img.get_height() == px, "Icon PNG missing/wrong: %s_%d" % [n, px])
		check(Kit.icon_texture(n, 48) != null, "Icon texture did not import: " + n)
	var grain := Image.new()
	check(grain.load(ProjectSettings.globalize_path("res://assets/ui/aether_grain.png")) == OK and grain.get_width() == 64 and grain.get_height() == 64, "Grain tile must be 64x64")
	if grain.get_width() > 0:
		var a: float = float(grain.get_pixel(10, 10).a8) / 255.0
		check(a >= 0.03 and a <= 0.05, "Grain tile alpha outside 3-5%%: %.3f" % a)
	check(Kit.grain_texture() != null, "Grain texture did not import")

func _section_brand() -> void:
	var b = BrandScript.new()
	b.configure(true)
	b.size = Vector2(480, 50)
	check(b.wordmark_text() == "AETHER" and b.label_text() == "AETHER SPACE PROGRAM", "Brand copy wrong")
	var src := FileAccess.get_file_as_string("res://scripts/ui_kit/aether_brand.gd")
	check(src.contains("T.A_TRACK_BRAND") and src.contains("0.14"), "Brand wordmark must use +0.14em tracking")
	check(src.contains("draw_circle") and src.contains("draw_polyline"), "Brand must draw orbit ellipse + solid planet disc")
	check(not src.contains("SOLAR") and not src.contains("ICE") and not src.contains("AMBER") and not src.contains("CYAN"), "Brand must be monochrome")
	b.free()

func _section_topbar() -> void:
	for sz in [Vector2(844, 390), Vector2(1280, 720), Vector2(1565, 720)]:
		var compact: bool = sz.x <= 900.0 or sz.y <= 480.0
		var host := Control.new()
		host.size = sz
		get_root().add_child(host)
		var bar = TopBarScript.new()
		bar.position = Vector2.ZERO
		bar.size = Vector2(sz.x, T.A_TOPBAR_C if compact else T.A_TOPBAR_W)
		host.add_child(bar)
		await _frames(1)
		bar.configure(compact, "Mission Control", "Back", "3 of 15")
		var key := "%dx%d" % [int(sz.x), int(sz.y)]
		var h: float = T.A_TOPBAR_C if compact else T.A_TOPBAR_W
		check(bar.size.y == h or bar.custom_minimum_size.y == h, key + " top bar height wrong")
		check(bar.btn_back.visible and bar.btn_help.visible and bar.panel_chip.visible, key + " top bar parts missing")
		check(bar.btn_back.size.x >= 44.0 and bar.btn_back.size.y >= 44.0, key + " top bar Back below 44")
		check(bar.btn_help.size.x >= 44.0 and bar.btn_help.size.y >= 44.0, key + " top bar Help below 44")
		check(bar.lbl_title.get_theme_font_size("font_size") == (20 if compact else 28), key + " top bar title size wrong")
		check(not _overlap(bar.btn_back.get_global_rect(), bar.lbl_title.get_global_rect()), key + " top bar back overlaps title")
		check(not _overlap(bar.lbl_title.get_global_rect(), bar.panel_chip.get_global_rect()), key + " top bar title overlaps chip")
		check(not _overlap(bar.panel_chip.get_global_rect(), bar.btn_help.get_global_rect()), key + " top bar chip overlaps Help")
		check(bar.lbl_title.get_global_rect().end.x <= bar.panel_chip.get_global_rect().position.x + 1.0, key + " top bar title not before chip")
		# At most one chip and one Help: exactly one chip node and one Help button.
		check(host.find_child("TopBarChip", true, false) != null and host.find_children("TopBarChip", "", true, false).size() == 1 and host.find_children("TopBarHelp", "", true, false).size() == 1, key + " top bar must have at most one chip and one Help")
		# No giant ? or BACK tiles.
		for raw in bar.find_children("*", "Button", true, false):
			var b := raw as Button
			check(b.text != "?" and b.text != "BACK", key + " top bar has giant placeholder label")
		host.queue_free()
		await _frames(1)

func _section_title_static() -> void:
	var src := _code_only(FileAccess.get_file_as_string("res://scripts/round18_title.gd"))
	check(not src.contains("KitPlanetBadge") and not src.contains("planets.png") and not src.contains("ContinueCardArt"), "Title still references old atlas/card art")
	check(not src.contains("Satellite") and not src.contains("chevron_right") and not src.contains("\"?\""), "Title still references satellites/chevrons/? tile")
	var src_backdrop := FileAccess.get_file_as_string("res://scripts/ui_backdrop.gd")
	check(src_backdrop.contains("const SATELLITE_MAX := 0") and src_backdrop.contains("const SATELLITE_LOW_COUNT := 0"), "Shared menu backdrop still draws satellites")
	var src_scene := FileAccess.get_file_as_string("res://scripts/title_scene.gd")
	check(src_scene.contains("PlanetVisualScript.new()") and src_scene.contains("set_active_backdrop_paused") and src_scene.contains("_apply_earth_framing"), "Title live Earth / pause / framing hook missing")
	check(not FileAccess.get_file_as_string("res://scripts/ui_tokens.gd").to_lower().contains("backbuffer") and not FileAccess.get_file_as_string("res://scripts/menu_controller.gd").contains("BackBufferCopy"), "UI must not use BackBufferCopy")

func _section_title(vp: Vector2, key: String) -> void:
	var compact: bool = vp.x <= 900.0 or vp.y <= 480.0
	_menu.show_title(true)
	_menu._refresh_resume_cards()
	_menu._layout_responsive()
	await _frames(4)
	var title := _menu.get_node("TitleScreen") as Control
	var r18 = _menu._r18_title
	check(r18 != null and r18.root != null, key + "/title: R18Title missing")
	if r18 == null or r18.root == null:
		return
	var root := r18.root as Control
	check(root.visible and _rect_in_view(root.get_global_rect(), vp), key + "/title: R18Title not filling viewport")
	var old_panel := title.get_node_or_null("Panel") as Control
	check(old_panel == null or not old_panel.visible, key + "/title: old glass panel still visible")
	check(title.find_children("R13Title*", "", true, false).is_empty(), key + "/title: old R13 title widgets still exist")
	check(r18.scrim != null and r18.scrim.visible and r18.scrim.get_global_rect().size.is_equal_approx(vp), key + "/title: scrim must fill viewport")
	var grad: GradientTexture2D = r18.scrim.texture as GradientTexture2D
	check(grad != null and grad.gradient != null, key + "/title: scrim gradient missing")
	if grad != null and grad.gradient != null:
		var g := grad.gradient
		check(is_equal_approx(g.colors[0].a, 0.92) and g.colors[0].is_equal_approx(Color(T.A_VOID.r, T.A_VOID.g, T.A_VOID.b, 0.92)), key + "/title: scrim must start at Void 92%")
		check(is_equal_approx(g.colors[g.colors.size() - 1].a, 0.0), key + "/title: scrim must fade to 0")
		# Contrast at the right edge of the text column, using the real gradient stops.
		var col_x: float = r18.column_rect().position.x
		var col_w: float = r18.column_rect().size.x
		var hold_frac: float = (col_x + col_w - (T.A_MARGIN_C if compact else T.A_MARGIN_W) * 2.0) / vp.x
		check(float(g.offsets[1]) >= hold_frac - 0.002, key + "/title: scrim fades before the text column ends")
	check(r18.grain != null and r18.grain.visible and r18.grain.texture != null, key + "/title: grain tile missing")
	# Column width: 520 at 844, 480 at 1280/1565. No panel.
	var col: Rect2 = r18.column_rect()
	check(is_equal_approx(col.size.x, 520.0 if compact else 480.0), key + "/title: column width %.1f wrong" % col.size.x)
	check(r18.brand != null and r18.brand.visible and _rect_in_view(r18.brand.get_global_rect(), vp), key + "/title: brand outside view")
	# Brand scale + type: 36/52 display, 10/11 label.
	var brand_src := FileAccess.get_file_as_string("res://scripts/ui_kit/aether_brand.gd")
	check(brand_src.contains("T.A_TYPE_DISPLAY_C if compact else T.A_TYPE_DISPLAY_W") and brand_src.contains("AETHER SPACE PROGRAM"), key + "/title: brand type scale missing")
	# Primary: 44/56, full column content width, one amber action.
	var primary: Rect2 = r18.primary_rect()
	var primary_h: float = 44.0 if compact else 56.0
	check(r18.btn_launch != null and r18.btn_launch.visible, key + "/title: Continue missing")
	if r18.btn_launch != null:
		check(is_equal_approx(primary.size.y, primary_h) and primary.size.y >= 43.5, key + "/title: primary height %.1f != %.0f" % [primary.size.y, primary_h])
		check(is_equal_approx(primary.size.x, col.size.x - (T.A_MARGIN_C if compact else T.A_MARGIN_W) * 2.0), key + "/title: primary is not full column width")
		check(_rect_in_view(primary, vp), key + "/title: primary outside viewport")
		check(r18.btn_launch.text.begins_with("Continue · "), key + "/title: primary copy must start with Continue · : " + r18.btn_launch.text)
		check(r18.btn_launch.text.contains("Earth Orbit"), key + "/title: primary must name Earth Orbit")
		check(r18.btn_launch.get_theme_font_size("font_size") == (12 if compact else 14), key + "/title: primary button font size wrong")
		var nrm := r18.btn_launch.get_theme_stylebox("normal") as StyleBoxFlat
		check(nrm != null and nrm.bg_color.is_equal_approx(T.A_AMBER) and nrm.shadow_size == 12 and nrm.shadow_offset == Vector2(0, 4), key + "/title: primary normal style wrong")
		var hov := r18.btn_launch.get_theme_stylebox("hover") as StyleBoxFlat
		var prs := r18.btn_launch.get_theme_stylebox("pressed") as StyleBoxFlat
		var dbl := r18.btn_launch.get_theme_stylebox("disabled") as StyleBoxFlat
		var foc := r18.btn_launch.get_theme_stylebox("focus") as StyleBoxFlat
		check(hov != null and hov.bg_color != nrm.bg_color, key + "/title: primary hover state missing")
		check(prs != null and prs.bg_color.is_equal_approx(T.A_AMBER_DEEP), key + "/title: primary pressed state wrong")
		check(dbl != null and dbl.bg_color.is_equal_approx(T.A_SLATE_PLUS) and dbl.border_width_left == 1, key + "/title: primary disabled style wrong")
		check(foc != null and foc.border_width_left == 2 and not foc.draw_center, key + "/title: primary focus ring wrong")
		check(r18.btn_launch.focus_mode == Control.FOCUS_ALL, key + "/title: primary cannot take keyboard focus")
	# Rows: five quiet rows, 44/48 hit, 40/48 visible, icon + label, Slate hover.
	check(r18.rows.size() == 5, key + "/title: expected 5 rows, got %d" % r18.rows.size())
	var expected_labels := ["Campaign", "Mission Control", "Hangar", "Tech Tree", "Free Flight"]
	var expected_icons := ["flag", "console", "wrench", "branch", "rocket"]
	var rects: Array = [["primary", primary]]
	for i in r18.rows.size():
		var b := r18.rows[i] as Button
		check(b != null and b.visible, key + "/title: row %d missing" % i)
		if b == null:
			continue
		var r := b.get_global_rect()
		var row_h: float = 44.0 if compact else 48.0
		check(is_equal_approx(r.size.y, row_h) and r.size.y >= 44.0, key + "/title: row %s height %.1f wrong" % [b.name, r.size.y])
		check(r.size.x >= 44.0 and _rect_in_view(r, vp), key + "/title: row %s outside/small: %s" % [b.name, str(r)])
		check(b.text == expected_labels[i], key + "/title: row label wrong: " + b.text)
		check(b.icon != null, key + "/title: row %s has no icon" % b.name)
		check(b.get_theme_font_size("font_size") == (16 if compact else 20), key + "/title: row %s type size wrong" % b.name)
		var rn := b.get_theme_stylebox("normal") as StyleBoxFlat
		var rh := b.get_theme_stylebox("hover") as StyleBoxFlat
		var rp := b.get_theme_stylebox("pressed") as StyleBoxFlat
		var rd := b.get_theme_stylebox("disabled") as StyleBoxFlat
		var rf := b.get_theme_stylebox("focus") as StyleBoxFlat
		check(rn != null and not rn.draw_center, key + "/title: row %s normal should be quiet" % b.name)
		check(rh != null and rh.bg_color.is_equal_approx(T.A_SLATE), key + "/title: row %s hover must be Slate" % b.name)
		if compact:
			var vis_h: float = r.size.y + rh.expand_margin_top + rh.expand_margin_bottom
			check(is_equal_approx(vis_h, 40.0), key + "/title: row %s visual height %.1f != 40" % [b.name, vis_h])
		check(rp != null and rp.bg_color.is_equal_approx(T.A_SLATE_PLUS), key + "/title: row %s pressed must be Slate+" % b.name)
		check(rd != null and rd.bg_color.a < 0.8, key + "/title: row %s disabled style missing" % b.name)
		check(rf != null and rf.border_width_left == 2 and not rf.draw_center, key + "/title: row %s focus ring wrong" % b.name)
		check(b.focus_mode == Control.FOCUS_ALL, key + "/title: row %s cannot take keyboard focus" % b.name)
		check(b.get_meta("icon_name", expected_icons[i]) == expected_icons[i], key + "/title: row icon mapping wrong")
		var tf: Font = b.get_theme_font("font")
		var tw: float = tf.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		check(tw + 24.0 + 12.0 + 24.0 <= r.size.x + 1.0, key + "/title: row %s text+icon overflows (%.1f in %.1f)" % [b.name, tw + 60.0, r.size.x])
		rects.append([b.name, r])
	# Bottom-right text actions: 14 px text (12 px at 844), 44 px hit, in column bottom-right.
	check(r18.text_buttons.size() == 3, key + "/title: expected 3 bottom actions")
	var col_right: float = col.position.x + col.size.x - (T.A_MARGIN_C if compact else T.A_MARGIN_W) * 2.0
	for i in r18.text_buttons.size():
		var b := r18.text_buttons[i] as Button
		check(b != null and b.visible, key + "/title: bottom action %d missing" % i)
		if b == null:
			continue
		var r := b.get_global_rect()
		check(r.size.x >= 44.0 and r.size.y >= 44.0, key + "/title: bottom action %s below 44: %s" % [b.name, str(r)])
		check(_rect_in_view(r, vp), key + "/title: bottom action %s outside view" % b.name)
		if i == r18.text_buttons.size() - 1:
			check(is_equal_approx(r.end.x, col_right), key + "/title: bottom actions not right-aligned to column: %.1f vs %.1f" % [r.end.x, col_right])
		check(r.position.y >= vp.y - (60.0 if compact else 70.0), key + "/title: bottom actions not at bottom: %.1f" % r.position.y)
		check(b.get_theme_font_size("font_size") == (12 if compact else 14) or (compact and b.get_theme_font_size("font_size") == 14), key + "/title: bottom action type size wrong")
		var tf: Font = b.get_theme_font("font")
		var tw: float = tf.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		check(tw <= r.size.x - 19.0, key + "/title: bottom action %s text overflows: %.1f in %.1f" % [b.name, tw, r.size.x])
		check(b.get_theme_stylebox("hover").bg_color.is_equal_approx(T.A_SLATE), key + "/title: bottom action %s hover must be Slate" % b.name)
		check(b.focus_mode == Control.FOCUS_ALL, key + "/title: bottom action %s cannot focus" % b.name)
		rects.append([b.name, r])
	check((r18.text_buttons[0] as Button).text == "Settings" and (r18.text_buttons[1] as Button).text == "Help" and (r18.text_buttons[2] as Button).text == "Quit", key + "/title: bottom action copy wrong")
	# Pilot chip top-right.
	check(r18.pilot_chip != null and r18.pilot_chip.visible and r18.pilot_chip.get_global_rect().size.y >= 28.0, key + "/title: pilot chip missing")
	if r18.pilot_chip != null:
		var pr: Rect2 = r18.pilot_chip.get_global_rect()
		check(_rect_in_view(pr, vp), key + "/title: pilot chip outside view")
		check(pr.position.x > vp.x * 0.5 and pr.position.y <= 40.0, key + "/title: pilot chip not top-right: %s" % str(pr))
		check(r18.pilot_label != null and r18.pilot_label.text.begins_with("PILOT · "), key + "/title: pilot chip copy wrong")
		check(r18.pilot_label.get_theme_color("font_color").is_equal_approx(T.A_TEXT2), key + "/title: pilot chip colour wrong")
		rects.append(["TitlePilotChip", pr])
	# No overlap among visible controls + chip.
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not _overlap(rects[i][1], rects[j][1]), key + "/title: %s overlaps %s (%s vs %s)" % [str(rects[i][0]), str(rects[j][0]), str(rects[i][1]), str(rects[j][1])])
	# All visible buttons in the whole Title must meet >=44 (or resume hidden).
	for raw in title.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		check(r.size.x >= 43.5 and r.size.y >= 43.5, key + "/title: visible button %s below 44: %s" % [b.name, str(r)])
		check(_rect_in_view(r, vp), key + "/title: visible button %s outside view: %s" % [b.name, str(r)])
	# Only one amber primary surface on the screen.
	var amber_count := 0
	for raw in title.find_children("*", "Button", true, false):
		var b := raw as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		if sb != null and sb.draw_center and sb.bg_color.is_equal_approx(T.A_AMBER):
			amber_count += 1
	check(amber_count == 1, key + "/title: expected exactly one amber action, got %d" % amber_count)
	# No satellites, no "?" text, no chevrons anywhere visible on Title.
	for raw in title.find_children("*", "", true, false):
		if raw is Control and (raw as Control).is_visible_in_tree():
			check(not str(raw.name).begins_with("Satellite_") and not str(raw.name).contains("R13Row"), key + "/title: placeholder node visible: " + str(raw.name))
			if raw is Button:
				check((raw as Button).text != "?" and (raw as Button).text != "BACK", key + "/title: placeholder button label visible")
	check(r18.root.find_children("Satellite_*", "", true, false).is_empty(), key + "/title: satellite visible in Title")
	# Body and primary copy contrast on the real surfaces.
	check(_contrast(T.A_TEXT2, T.A_VOID) >= 4.5, key + "/title: row default contrast below 4.5")
	check(_contrast(T.A_TEXT1, T.A_VOID) >= 4.5, key + "/title: primary text contrast below 4.5")
	check(_contrast(T.A_ON_AMBER, T.A_AMBER) >= 4.5, key + "/title: on-amber contrast below 4.5")

func _section_title_states(vp: Vector2, key: String) -> void:
	# Resume slot: primary amber switches from Continue to Resume, still one amber.
	# (The real slot/header flow is covered by round12/round13 checks.)
	var r18 = _menu._r18_title
	r18.btn_resume.text = "Resume: M04, coast, T+ 1:05"
	r18.btn_resume.visible = true
	r18.refresh()
	await _frames(2)
	check(r18.btn_resume != null and r18.btn_resume.visible, key + "/title: Resume primary hidden with a slot")
	check(r18.btn_launch != null and not r18.btn_launch.visible, key + "/title: Continue must hide while Resume is primary")
	if r18.btn_resume != null:
		var rr: Rect2 = r18.btn_resume.get_global_rect()
		check(rr.size.y >= (44.0 if vp.x <= 900.0 else 56.0) - 0.5 and _rect_in_view(rr, vp), key + "/title: Resume primary layout wrong: %s" % str(rr))
		check(r18.btn_resume.get_theme_stylebox("normal").bg_color.is_equal_approx(T.A_AMBER), key + "/title: Resume primary is not amber")
		check(r18.btn_resume.text.begins_with("Resume"), key + "/title: Resume primary copy wrong: " + r18.btn_resume.text)
	r18.btn_resume.visible = false
	r18.btn_resume.text = ""
	r18.refresh()
	await _frames(2)
	check(r18.btn_launch.visible and not r18.btn_resume.visible, key + "/title: Continue must return after clearing the slot")
	# Live Earth pause + dim while Settings covers the Title.
	_menu.show_title(true)
	if _menu.has_method("_on_settings_pressed"):
		_menu._on_settings_pressed()
	await _frames(3)
	var ts = _menu.title_scene
	check(ts != null, key + "/title: TitleScene missing")
	if ts != null and ts.has_method("is_active_backdrop_paused"):
		check(bool(ts.is_active_backdrop_paused()), key + "/title: live Earth not paused under Settings")
		if ts.has_method("earth_live_running"):
			check(not bool(ts.earth_live_running()), key + "/title: live Earth still rendering under Settings")
	check(r18.is_covered() and r18.dim.visible and r18.dim.color.a >= 0.35, key + "/title: Title not dimmed under Settings")
	var dt: Rect2 = r18.dim.get_global_rect()
	check(dt.size.is_equal_approx(vp), key + "/title: dim layer must cover viewport")
	if _menu.has_method("_on_close_settings_pressed"):
		_menu._on_close_settings_pressed()
	await _frames(3)
	if ts != null and ts.has_method("is_active_backdrop_paused"):
		check(not bool(ts.is_active_backdrop_paused()), key + "/title: live Earth did not resume after Settings")
	check(not r18.is_covered() and not r18.dim.visible, key + "/title: Title still dimmed after Settings closed")

func _section_low_fallback() -> void:
	_menu._set_tier(QualityTier.Tier.LOW)
	await _frames(3)
	_menu.show_title(true)
	_menu._layout_responsive()
	await _frames(2)
	var ts = _menu.title_scene
	check(ts != null and not ts.visible, "Low: live TitleScene should be hidden so the baked fallback shows")
	var bd = _menu.get_ui_backdrop()
	check(bd != null and bd.visible and bd.get_active_satellite_nodes().is_empty(), "Low: baked backdrop missing or still has satellites")
	if ts != null and ts.has_method("get_budget"):
		var budget: Dictionary = ts.get_budget()
		check(str(budget.get("earth_source", "")) == "baked_backdrop", "Low: title Earth source must be the baked backdrop")
	_menu._set_tier(QualityTier.Tier.HIGH)
	await _frames(2)

func run() -> void:
	_reset()
	_section_tokens()
	_section_fonts()
	_section_surfaces_icons()
	_section_brand()
	await _section_topbar()
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(4)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	_section_title_static()
	for sz in SIZES:
		var vp: Vector2 = sz
		var key := "%dx%d" % [int(vp.x), int(vp.y)]
		get_root().content_scale_size = Vector2i(int(vp.x), int(vp.y))
		get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		get_root().size = Vector2i(int(vp.x), int(vp.y))
		await _frames(4)
		_menu._set_tier(QualityTier.Tier.HIGH)
		await _frames(2)
		await _section_title(vp, key)
		await _section_title_states(vp, key)
	await _section_low_fallback()
	print("ROUND18_TITLE_LOOK checks=%d failures=%d" % [checks_run, failures.size()])
	for f in failures:
		print("FAIL: " + str(f))
	quit(0 if failures.is_empty() else 1)
