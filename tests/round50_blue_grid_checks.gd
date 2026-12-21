extends SceneTree
## Round 50 checks: blue snap grid in the 2D hangar.
## Pure snap/layout/pad checks plus real 844x390 and safe-profile layout checks.
## Headless only.

const SaveStore = preload("res://scripts/save_store.gd")
const Entitlements = preload("res://scripts/entitlements.gd")
const ProfileScript = preload("res://scripts/profile.gd")
const MotionScript = preload("res://scripts/motion.gd")
const SettingsStore = preload("res://scripts/settings_store.gd")
const Design = preload("res://scripts/rocket_design.gd")
const Catalog = preload("res://scripts/part_catalog.gd")
const Model = preload("res://scripts/hangar_2d_model.gd")
const GS = preload("res://scripts/hangar_2d_grid.gd")
const T = preload("res://scripts/ui_tokens.gd")

const SIZE := Vector2(844, 390)

const ROW_TABLE := {
	"raptor_cluster": 1, "kestrel_light": 1, "merlin_heavy": 1, "titan_cluster": 1, "jupiter_array": 1,
	"helios_throttle_30": 1, "sparrow_5": 1, "hoplite_14": 1,
	"vector_3": 1, "mini_vac": 1, "vacuum_9": 1, "titan_ship": 1, "aether_vacuum_7": 1, "onyx_cluster_40": 1, "halcyon_tug_3": 1,
	"scout_400": 3, "standard_850": 7, "heavy_1300": 9, "orbital_1800": 11, "mega_1800": 10,
	"micro_ship_tank": 1, "short_150": 2, "standard_300": 3, "wide_lander_850": 3, "long_600": 5, "xl_1000": 6,
	"starship_nose": 2, "needle_nose": 2, "cargo_blunt": 1, "orbital_cap": 1, "aeroshell_nose": 1,
	"grid_fins": 1, "delta_fins": 1, "heavy_fins": 1, "stub_fins": 1, "aero_fin_set": 1,
}

const COL_TABLE := {
	"scout_400": 2, "standard_850": 2, "heavy_1300": 2, "orbital_1800": 2, "mega_1800": 2,
	"micro_ship_tank": 1, "short_150": 2, "standard_300": 2, "wide_lander_850": 2, "long_600": 2, "xl_1000": 2,
}

const TANK_ROWS := {"scout_400": 3, "standard_850": 7, "heavy_1300": 9, "orbital_1800": 11, "mega_1800": 10, "micro_ship_tank": 1, "short_150": 2, "standard_300": 3, "wide_lander_850": 3, "long_600": 5, "xl_1000": 6}

var checks: int = 0
var failures: Array = []
var main: Node = null
var gm = null
var menu = null
var safe = null
var h = null

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("R50_CHECK: " + msg)
	return ok

func frames(n: int = 1) -> void:
	for i in n:
		await process_frame

func reset_state() -> void:
	SaveStore.delete_file()
	SaveStore.reset()
	ProfileScript.reset_profile()
	SettingsStore.delete_file()
	SettingsStore.load_settings(true)
	MotionScript.set_reduced(true)
	Entitlements.set_dev_full_game_unlocked(true)
	SaveStore.dev_unlock_all_nodes()
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove("hangar_start_choice.cfg")

func overlap(a: Rect2, b: Rect2) -> bool:
	return a.size.x > 0.01 and a.size.y > 0.01 and b.size.x > 0.01 and b.size.y > 0.01 and a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01

func profiles(vp: Vector2) -> Array:
	return [
		{"id": "zero", "rect": Rect2(0, 0, vp.x, vp.y)},
		{"id": "left_heavy", "rect": Rect2(45, 0, vp.x - 45, vp.y - 21)},
		{"id": "right_heavy", "rect": Rect2(0, 0, vp.x - 45, vp.y - 21)},
		{"id": "both_notch", "rect": Rect2(45, 8, vp.x - 90, vp.y - 29)},
	]

func make_design(be: String, bt: String, se: String, st: String, nose: String, fins: String = "grid_fins"):
	var d = Design.default_design()
	d.booster_engine_id = be
	d.booster_tank_id = bt
	d.ship_engine_id = se
	d.ship_tank_id = st
	d.nose_id = nose
	d.fins_id = fins
	return d

func _check_snap_table() -> void:
	for raw in Catalog.PARTS.keys():
		var cat := str(raw)
		for p in Catalog.PARTS[cat]:
			var part: Dictionary = p
			var pid := str(part.get("id", ""))
			var cells: Vector2i = GS.snap_cells(pid)
			check(cells.x >= 1 and cells.y >= 1, "snap %s at least 1 cell each way: %s" % [pid, str(cells)])
	for pid in ROW_TABLE.keys():
		check(GS.rows_for(str(pid)) == int(ROW_TABLE[pid]), "row table %s = %d, got %d" % [str(pid), int(ROW_TABLE[pid]), GS.rows_for(str(pid))])
	for pid2 in COL_TABLE.keys():
		check(GS.cols_for(str(pid2)) == int(COL_TABLE[pid2]), "col table %s = %d, got %d" % [str(pid2), int(COL_TABLE[pid2]), GS.cols_for(str(pid2))])
	# Every catalog part with length_m has its row in the table and vice versa.
	var physical_with_len := 0
	for raw2 in Catalog.PARTS.keys():
		var cat2 := str(raw2)
		if cat2 == "livery":
			continue
		for p2 in Catalog.PARTS[cat2]:
			var part2: Dictionary = p2
			if not part2.has("length_m"):
				continue
			physical_with_len += 1
			var id2 := str(part2.get("id", ""))
			check(ROW_TABLE.has(id2), "catalog part has table row: " + id2)
	check(physical_with_len == 36, "36 physical catalog parts checked, got %d" % physical_with_len)

func _check_pure_layout() -> void:
	# Empty pad: three sockets before any tap.
	var empty = Model.empty_design()
	var le: Dictionary = GS.stack_layout(empty, false)
	var be := GS._block_by_slot(le, "engine")
	var bt := GS._block_by_slot(le, "tank")
	var bn := GS._block_by_slot(le, "nose")
	check(int(le.get("rows", 0)) == 10, "empty pad stack is 10 rows, got %d" % int(le.get("rows", 0)))
	check(int(be.get("row", 0)) == 1 and int(be.get("rows", 0)) == 1 and not bool(be.get("filled", true)), "empty pad engine socket row 1")
	check(int(bt.get("row", 0)) == 2 and int(bt.get("rows", 0)) == 7 and int(bt.get("row", 0)) + int(bt.get("rows", 0)) - 1 == 8 and not bool(bt.get("filled", true)), "empty pad tank socket rows 2 to 8")
	check(int(bn.get("row", 0)) == 9 and int(bn.get("rows", 0)) == 2 and int(bn.get("row", 0)) + int(bn.get("rows", 0)) - 1 == 10 and not bool(bn.get("filled", true)), "empty pad nose socket rows 9 to 10")
	check(int(be.get("cols", 0)) == 2 and int(bt.get("cols", 0)) == 2 and int(bn.get("cols", 0)) == 2, "empty pad sockets are 2 cells wide (default tank)")
	var fins_l := GS._block_by_slot(le, "fins_left")
	var fins_r := GS._block_by_slot(le, "fins_right")
	check(int(fins_l.get("row", 0)) == 1 and int(fins_l.get("cols", 0)) == 1 and int(fins_r.get("row", 0)) == 1 and int(fins_r.get("cols", 0)) == 1, "fins sockets are 1 cell on each side of the engine row")
	check(int(fins_r.get("col", 0)) - int(fins_l.get("col", 0)) == 3, "fins sit one cell each side of the 2-cell tank")

	# Default single-stage: 10 rows.
	var d = Design.default_design()
	var ld: Dictionary = GS.stack_layout(d, false)
	check(int(ld.get("rows", 0)) == 10, "default single-stage is 10 rows")
	check(str(ld.get("height_text", "")) == "88 m", "default height label 88 m: " + str(ld.get("height_text", "")))
	# Default advanced two-stage: 14 rows.
	var ld2: Dictionary = GS.stack_layout(d, true)
	check(int(ld2.get("rows", 0)) == 14, "default two-stage is 14 rows, got %d" % int(ld2.get("rows", 0)))
	# Tallest single-stage: 1 + 11 + 2 = 14 rows.
	var tall = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "standard_300", "needle_nose")
	var lt: Dictionary = GS.stack_layout(tall, false)
	check(int(lt.get("rows", 0)) == 14, "tallest single-stage is exactly 14 rows, got %d" % int(lt.get("rows", 0)))
	# Tallest two-stage: 1 + 11 + 1 + 6 + 2 = 21 rows.
	var tall2 = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose")
	var lt2: Dictionary = GS.stack_layout(tall2, true)
	check(int(lt2.get("rows", 0)) == 21, "tallest two-stage is 21 rows, got %d" % int(lt2.get("rows", 0)))
	check(GS.scroll_rows(lt2) == 7, "two-stage scrolls by rows beyond 14 = 7, got %d" % GS.scroll_rows(lt2))
	var panel := Vector2(300, 214)
	var c0: float = GS.cell_px(panel)
	check(is_equal_approx(GS.max_scroll_px(lt2, panel), 7.0 * c0), "max scroll px equals 7 * cell_px: %.2f vs %.2f" % [GS.max_scroll_px(lt2, panel), 7.0 * c0])
	check(GS.scroll_rows(lt) == 0, "single-stage tallest needs no scroll")

	# Swap tank changes rows by the table difference and height label by catalog length sum.
	var nose_rows := GS.rows_for("starship_nose")
	var keys: Array = ["scout_400", "standard_850", "heavy_1300", "orbital_1800", "mega_1800"]
	for i in keys.size():
		for j in keys.size():
			var a := str(keys[i])
			var b := str(keys[j])
			var da = make_design("raptor_cluster", a, "vacuum_9", "standard_300", "starship_nose")
			var db = make_design("raptor_cluster", b, "vacuum_9", "standard_300", "starship_nose")
			var la: Dictionary = GS.stack_layout(da, false)
			var lb: Dictionary = GS.stack_layout(db, false)
			check(int(lb.get("rows", 0)) - int(la.get("rows", 0)) == int(TANK_ROWS[b]) - int(TANK_ROWS[a]), "swap %s -> %s rows difference" % [a, b])
			check(int(la.get("rows", 0)) == 1 + int(TANK_ROWS[a]) + nose_rows, "stack rows = 1 + tank rows + nose rows for " + a)
			var pa: Dictionary = GS.find_part(a)
			var pb: Dictionary = GS.find_part(b)
			var sum_a := 2.0 + float(pa.get("length_m", 0.0)) + 18.0
			var sum_b := 2.0 + float(pb.get("length_m", 0.0)) + 18.0
			check(int(round(float(la.get("height_m", 0.0)))) == int(round(sum_a)), "height %s equals catalog length sum" % a)
			check(int(round(float(lb.get("height_m", 0.0)))) == int(round(sum_b)), "height %s equals catalog length sum" % b)
	# Named swap from the spec.
	var d_scout = make_design("raptor_cluster", "scout_400", "vacuum_9", "standard_300", "starship_nose")
	var d_orb = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "standard_300", "starship_nose")
	var ls: Dictionary = GS.stack_layout(d_scout, false)
	var lo: Dictionary = GS.stack_layout(d_orb, false)
	check(int(lo.get("rows", 0)) - int(ls.get("rows", 0)) == 8, "scout_400 (3) -> orbital_1800 (11) grows stack by 8 rows")
	check(int(ls.get("rows", 0)) == 6 and int(lo.get("rows", 0)) == 14, "scout stack 6 rows, orbital stack 14 rows")
	check(str(ls.get("height_text", "")) == "52 m" and str(lo.get("height_text", "")) == "132 m", "scout 52 m, orbital 132 m from catalog length_m")

	# Advanced stage bands.
	check(bool(ld2.get("stage2", false)) and int(ld2.get("separator_row", 0)) == 8, "two-stage default separator after stage 1 row 8")
	var stages: Array = ld2.get("stages", [])
	check(stages.size() == 2 and str(stages[0].get("id", "")) == "S1" and str(stages[1].get("id", "")) == "S2", "two-stage has S1 and S2 bands")
	check(not bool(ld.get("stage2", true)) and ld.get("stages", []).size() == 1, "simple layout has one stage band")

func _check_pure_pads() -> void:
	var sizes: Array = [Vector2(300, 214), Vector2(288.8, 213.4), Vector2(299.6, 213.4), Vector2(344.5, 303.2), Vector2(466.7, 410.0)]
	var empty = Model.empty_design()
	var d = Design.default_design()
	var tall = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "standard_300", "needle_nose")
	var tall2 = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose")
	var layouts: Array = [["empty", GS.stack_layout(empty, false)], ["default", GS.stack_layout(d, false)], ["tall14", GS.stack_layout(tall, false)], ["two14", GS.stack_layout(d, true)], ["two21", GS.stack_layout(tall2, true)]]
	for sz_raw in sizes:
		var sz: Vector2 = sz_raw
		var gr: Rect2 = GS.grid_rect(sz)
		check(gr.position.x >= GS.BADGE_MARGIN - 0.01, "grid left keeps badge margin at %s: %.2f" % [str(sz), gr.position.x])
		check(sz.y - gr.end.y >= GS.LABEL_BAND - 0.01, "grid leaves 16 px label band at %s: %.2f" % [str(sz), sz.y - gr.end.y])
		check(gr.position.x >= 0.0 and gr.end.x <= sz.x + 0.01 and gr.position.y >= 0.0 and gr.end.y <= sz.y + 0.01, "grid inside panel at " + str(sz))
		for lr in layouts:
			var tag := "%s@%s" % [str(lr[0]), str(sz)]
			var lay: Dictionary = lr[1]
			var scroll_max: float = GS.max_scroll_px(lay, sz)
			for scroll in [0.0, scroll_max * 0.5, scroll_max]:
				var pm: Dictionary = GS.pads(lay, sz, float(scroll))
				var rects: Array = []
				for key in ["engine", "tank", "nose", "fins_left", "fins_right"]:
					var r: Rect2 = pm.get(key, Rect2(0, 0, 0, 0))
					if r.size.x <= 0.5 or r.size.y <= 0.5:
						continue
					check(maxf(r.size.x, r.size.y) >= 44.0 - 0.01, "pad %s at %s scroll %.1f >=44 on one axis: %s" % [key, tag, float(scroll), str(r.size)])
					check(gr.grow(0.6).encloses(r), "pad %s inside grid/panel at %s scroll %.1f: %s vs %s" % [key, tag, float(scroll), str(r), str(gr)])
					check(r.end.y <= sz.y - GS.LABEL_BAND + 0.6, "pad %s does not cross label band/bottom bar at %s" % [key, tag])
					rects.append(r)
				for i in rects.size():
					for j in range(i + 1, rects.size()):
						check(not overlap(rects[i] as Rect2, rects[j] as Rect2), "pads never overlap at %s scroll %.1f" % [tag, float(scroll)])
	# Default/empty at full profile: all pads are >=44 x 44.
	var pm0: Dictionary = GS.pads(GS.stack_layout(empty, false), Vector2(300, 214), 0.0)
	for key2 in ["engine", "tank", "nose", "fins_left", "fins_right"]:
		var r0: Rect2 = pm0.get(key2, Rect2())
		check(r0.size.x >= 43.9 and r0.size.y >= 43.9, "empty pad %s is at least 44 x 44 at 844x390: %s" % [key2, str(r0.size)])

func _check_grid_math() -> void:
	check(is_equal_approx(GS.GRID_ALPHA, 0.14) and is_equal_approx(GS.GRID_MAJOR_ALPHA, 0.26) and is_equal_approx(GS.PAD_LINE_ALPHA, 0.45), "grid alphas 14%, 26% every 5th, pad line 45%")
	check(GS.GRID_COLOR.is_equal_approx(T.A_CYAN), "grid colour uses existing cyan #67D8EF")
	check(GS.INK_COLOR.is_equal_approx(T.A_INK_SOLID), "grid background is Ink #0A111C")
	check(GS.LEGEND_COLOR.is_equal_approx(Color(0.435294, 0.494118, 0.568627)), "legend colour #6F7E91")
	check(GS.HEIGHT_COLOR.is_equal_approx(Color(0.654902, 0.705882, 0.768627)), "height colour #A7B4C4")
	check(GS.LEGEND_TEXT == "1 square = 5 m wide, 10 m high", "legend text exact")
	check(GS.GRID_COLS == 18 and GS.GRID_ROWS == 14, "world grid is 18 x 14 everywhere")
	check(GS.CELL_WIDTH_M == 5.0 and GS.CELL_HEIGHT_M == 10.0, "cell is 5 m wide x 10 m high")
	# Formula from the approved decision.
	var p_full := Vector2(300, 214)
	var c_full: float = GS.cell_px(p_full)
	check(is_equal_approx(c_full, minf(15.0, minf(floorf((300.0 - 40.0) / 18.0), floorf((214.0 - 18.0) / 14.0)))), "cell_px follows the panel formula")
	check(is_equal_approx(c_full, 14.0), "cell_px at 844x390 panel is 14 px with the approved formula (15 px would need 310 x 226 panel)")
	var c_rh: float = GS.cell_px(Vector2(288.8, 213.4))
	check(is_equal_approx(c_rh, 13.0), "right_heavy 288.8 x 213.4 panel gives 13 px, got %.2f" % c_rh)
	check(is_equal_approx(GS.cell_px(Vector2(344.5, 303.2)), 15.0), "larger 960x540 panel reaches the 15 px cap")
	check(is_equal_approx(GS.cell_px(Vector2(466.7, 410.0)), 15.0), "1280x720 panel stays at the 15 px cap")

func _set_view(vp: Vector2, prof: Dictionary) -> void:
	root.content_scale_size = Vector2i(int(vp.x), int(vp.y))
	root.size = Vector2i(int(vp.x), int(vp.y))
	safe.set_override(prof["rect"], vp)
	await frames(2)
	h.apply_layout(vp)
	await frames(2)

func _visible_buttons(scope: Node) -> Array:
	var out: Array = []
	for raw in scope.find_children("*", "BaseButton", true, false):
		var b := raw as BaseButton
		if b == null or not b.is_visible_in_tree():
			continue
		var r := b.get_global_rect()
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			continue
		if b.name.begins_with("TargetRow_"):
			continue
		out.append(b)
	return out

func _visible_labels(scope: Node) -> Array:
	var out: Array = []
	for raw in scope.find_children("*", "Label", true, false):
		var l := raw as Label
		if l != null and l.is_visible_in_tree() and l.text.strip_edges() != "":
			out.append(l)
	return out

func _check_pads_ui(tag: String) -> void:
	var panel_r: Rect2 = h.stage_panel.get_global_rect()
	var bottom_r: Rect2 = h.bottom_panel.get_global_rect()
	var pads: Array = []
	for key in h.slot_buttons.keys():
		var b: Button = h.slot_buttons[key]["button"] as Button
		var r: Rect2 = b.get_global_rect()
		check(b.visible, "%s slot %s is visible" % [tag, str(key)])
		check(maxf(r.size.x, r.size.y) >= 43.9, "%s slot %s pad >=44 on at least one axis: %s" % [tag, str(key), str(r.size)])
		check(panel_r.grow(0.6).encloses(r), "%s slot %s pad inside stage panel: %s vs %s" % [tag, str(key), str(r), str(panel_r)])
		check(not overlap(r, bottom_r), "%s slot %s pad does not cross the bottom bar" % [tag, str(key)])
		check(r.end.y <= panel_r.end.y - GS.LABEL_BAND + 0.6, "%s slot %s pad stays out of the label band" % [tag, str(key)])
		pads.append(r)
	for i in pads.size():
		for j in range(i + 1, pads.size()):
			check(not overlap(pads[i] as Rect2, pads[j] as Rect2), "%s slot pads do not overlap" % tag)

func _check_layout_profile(vp: Vector2, prof: Dictionary) -> void:
	var pid := str(prof["id"])
	var tag := "%dx%d/%s" % [int(vp.x), int(vp.y), pid]
	await _set_view(vp, prof)
	# Empty pad state.
	h.load_design(null, "earth")
	await frames(2)
	var panel_r: Rect2 = h.stage_panel.get_global_rect()
	var grid_r: Rect2 = h.grid_view.get_global_rect()
	var c: float = GS.cell_px(h.stage_panel.size)
	check(panel_r.grow(0.6).encloses(grid_r), "%s grid rect inside stage panel: %s vs %s" % [tag, str(grid_r), str(panel_r)])
	check(absf(grid_r.size.x - 18.0 * c) < 0.6 and absf(grid_r.size.y - 14.0 * c) < 0.6, "%s grid is 18 x 14 cells of %.0f px: %s" % [tag, c, str(grid_r.size)])
	check(grid_r.position.x - panel_r.position.x >= GS.BADGE_MARGIN - 0.6, "%s grid keeps 18 px left margin: %.2f" % [tag, grid_r.position.x - panel_r.position.x])
	check(panel_r.end.y - grid_r.end.y >= GS.LABEL_BAND - 0.6, "%s grid leaves 16 px bottom band: %.2f" % [tag, panel_r.end.y - grid_r.end.y])
	check(absf((grid_r.position.x + grid_r.size.x * 0.5) - (panel_r.position.x + panel_r.size.x * 0.5)) < 0.6, "%s grid is centred horizontally in panel" % tag)
	var safe_r: Rect2 = h._safe
	check(safe_r.grow(0.6).encloses(grid_r), "%s grid inside safe frame" % tag)
	check(grid_r.position.x >= 0.0 and grid_r.position.y >= 0.0 and grid_r.end.x <= vp.x + 0.6 and grid_r.end.y <= vp.y + 0.6, "%s grid inside viewport" % tag)
	# 0 overlaps with part rail, stats, top bar, bottom bar.
	var rail_r: Rect2 = h.part_panel.get_global_rect()
	var stats_r: Rect2 = h.stats_panel.get_global_rect()
	var top_r: Rect2 = h.top_back.get_global_rect().merge(h.btn_start.get_global_rect())
	var row2_r: Rect2 = h.progress_panel.get_global_rect().merge(h.btn_target.get_global_rect())
	var top_all: Rect2 = top_r.merge(row2_r)
	var bar_r: Rect2 = h.bottom_panel.get_global_rect()
	check(not overlap(grid_r, rail_r), "%s grid does not overlap part rail" % tag)
	check(not overlap(grid_r, stats_r), "%s grid does not overlap stats" % tag)
	check(not overlap(grid_r, top_all), "%s grid does not overlap top bar" % tag)
	check(not overlap(grid_r, bar_r), "%s grid does not overlap bottom bar" % tag)
	check(not overlap(grid_r, panel_r) or panel_r.grow(0.6).encloses(grid_r), "%s no grid pixels outside stage panel" % tag)

	# Labels.
	var legend = h.lbl_grid_legend
	var legend_r: Rect2 = legend.get_global_rect()
	check(legend.text == "1 square = 5 m wide, 10 m high", "%s legend text exact: %s" % [tag, legend.text])
	check(int(legend.font_px) == 12, "%s legend font 12" % tag)
	check(legend.color.is_equal_approx(GS.LEGEND_COLOR), "%s legend colour #6F7E91" % tag)
	check(panel_r.grow(0.6).encloses(legend_r), "%s legend inside stage panel bottom band: %s vs %s" % [tag, str(legend_r), str(panel_r)])
	check(not overlap(legend_r, grid_r), "%s legend does not overlap grid" % tag)
	check(legend_r.position.y >= grid_r.end.y - 0.6, "%s legend sits in the bottom band below grid" % tag)
	var height_l: Label = h.lbl_height
	var height_r: Rect2 = height_l.get_global_rect()
	check(int(height_l.get_theme_font_size("font_size")) == 12, "%s height label font 12" % tag)
	check(height_l.get_theme_color("font_color").is_equal_approx(GS.HEIGHT_COLOR), "%s height label colour #A7B4C4" % tag)
	check(height_l.text == str(h.grid_layout.get("height_text", "")), "%s height label matches layout: %s" % [tag, height_l.text])
	check(stats_r.grow(0.6).encloses(height_r), "%s height label inside stats panel header: %s vs %s" % [tag, str(height_r), str(stats_r)])
	check(not overlap(height_r, grid_r), "%s height label does not overlap grid" % tag)
	check(not overlap(height_r, h.lbl_status.get_global_rect()), "%s height label does not overlap status label" % tag)
	for b in _visible_buttons(h):
		var br: Rect2 = (b as BaseButton).get_global_rect()
		check(not overlap(legend_r, br), "%s legend does not overlap control %s" % [tag, b.name])
		check(not overlap(height_r, br), "%s height label does not overlap control %s" % [tag, b.name])
	# Empty pad sockets present before any tap.
	var be := GS._block_by_slot(h.grid_layout, "engine")
	var bt := GS._block_by_slot(h.grid_layout, "tank")
	var bn := GS._block_by_slot(h.grid_layout, "nose")
	check(int(be.get("row", 0)) == 1 and int(be.get("rows", 0)) == 1 and int(be.get("row", 0)) + int(be.get("rows", 0)) - 1 == 1, "%s empty pad engine socket row 1" % tag)
	check(int(bt.get("row", 0)) == 2 and int(bt.get("rows", 0)) == 7, "%s empty pad tank socket rows 2-8" % tag)
	check(int(bn.get("row", 0)) == 9 and int(bn.get("rows", 0)) == 2, "%s empty pad nose socket rows 9-10" % tag)
	_check_pads_ui(tag + "/empty")

	# Ready default stack, pads and labels.
	h.load_design(Design.default_design(), "earth")
	h.refresh()
	await frames(1)
	_check_pads_ui(tag + "/default")
	check(h.lbl_height.text == "88 m", "%s default height label 88 m: %s" % [tag, h.lbl_height.text])
	# 14-row single-stage stack pads still never overlap and stay inside panel.
	h.load_design(make_design("raptor_cluster", "orbital_1800", "vacuum_9", "standard_300", "needle_nose"), "earth")
	h.refresh()
	await frames(1)
	_check_pads_ui(tag + "/tall14")
	# Sheets and drawer are above the grid; the scrim covers the grid when open.
	for layer in ["target", "repair", "flight_check"]:
		var overlay: Control = null
		if layer == "target":
			h.model.open_target()
			overlay = h.target_sheet
		elif layer == "repair":
			h.model.open_repair()
			overlay = h.repair_sheet
		else:
			h.model.layer = "flight_check"
			overlay = h.flight_sheet
		h.refresh()
		await frames(1)
		check(overlay.visible, "%s %s sheet opens" % [tag, layer])
		check(overlay.get_index() > h.stage_panel.get_index(), "%s %s sheet draws above the grid" % [tag, layer])
		check(h.scrim.visible and h.scrim.get_global_rect().grow(0.6).encloses(grid_r), "%s %s scrim covers the grid" % [tag, layer])
		h.model.close_layer()
		h.refresh()
		await frames(1)
	h.model.open_advanced()
	h.refresh()
	await frames(1)
	check(h.advanced_panel.visible, "%s advanced drawer opens" % tag)
	check(h.advanced_panel.get_index() > h.stage_panel.get_index(), "%s advanced drawer draws above the grid" % tag)
	h.model.close_advanced()
	h.refresh()
	await frames(1)
	h.load_design(null, "earth")
	h.refresh()
	await frames(1)

func _check_swap_ui() -> void:
	h.load_design(null, "earth")
	h.refresh()
	await frames(1)
	check(h.slot_buttons.has("engine") and h.slot_buttons.has("tank") and h.slot_buttons.has("nose") and h.slot_buttons.has("fins_left") and h.slot_buttons.has("fins_right"), "all five slot buttons exist")
	h._on_action_pressed()
	await frames(1)
	h._on_card_pressed(0)
	h._on_slot_pressed("tank")
	h._on_card_pressed(0)
	await frames(1)
	h._on_slot_pressed("nose")
	h._on_card_pressed(0)
	await frames(1)
	check(h.model.design.booster_tank_id == "scout_400", "tank scout_400 installed")
	var rows_scout: int = int(h.grid_layout.get("rows", 0))
	check(rows_scout == 6, "scout_400 stack drawn as 6 rows, got %d" % rows_scout)
	check(h.lbl_height.text == "52 m", "scout_400 height label 52 m: " + h.lbl_height.text)
	h._on_slot_pressed("tank")
	h._on_card_pressed(3)
	await frames(1)
	check(h.model.design.booster_tank_id == "orbital_1800", "tank orbital_1800 installed")
	var rows_orb: int = int(h.grid_layout.get("rows", 0))
	check(rows_orb == 14, "orbital_1800 stack drawn as 14 rows, got %d" % rows_orb)
	check(rows_orb - rows_scout == 8, "swap changed drawn stack rows by the table difference +8")
	check(h.lbl_height.text == "132 m", "orbital_1800 height label 132 m: " + h.lbl_height.text)
	var sum_len := 2.0 + float(GS.find_part("orbital_1800").get("length_m", 0.0)) + 18.0
	check(int(round(sum_len)) == 132, "catalog length_m sum is 132 m")
	# Nose and tank pushed up but grid stays fixed.
	var gr0: Rect2 = h.grid_view.get_global_rect()
	h.model.install("tank", "scout_400")
	h.refresh()
	await frames(1)
	var gr1: Rect2 = h.grid_view.get_global_rect()
	check(gr0.is_equal_approx(gr1), "grid stays fixed when the stack grows or shrinks")
	_check_pads_ui("swap")
	h.load_design(null, "earth")
	h.refresh()
	await frames(1)

func _check_advanced_scroll() -> void:
	var dmax = make_design("raptor_cluster", "orbital_1800", "vacuum_9", "xl_1000", "needle_nose")
	h.load_design(dmax, "earth")
	h.model.close_advanced()
	h.refresh()
	await frames(1)
	check(int(h.grid_layout.get("rows", 0)) == 14, "Simple mode shows one stage: 14 rows max, got %d" % int(h.grid_layout.get("rows", 0)))
	check(not h.lbl_stage1.visible and not h.lbl_stage2.visible, "Simple mode hides S1/S2 badges")
	h.model.open_advanced()
	h.refresh()
	await frames(1)
	check(h.model.advanced_open, "Advanced drawer open")
	check(int(h.grid_layout.get("rows", 0)) == 21, "Advanced two-stage stack is 21 rows, got %d" % int(h.grid_layout.get("rows", 0)))
	check(bool(h.grid_layout.get("stage2", false)), "Advanced draws two stage bands")
	var c: float = GS.cell_px(h.stage_panel.size)
	var max_scroll: float = 7.0 * c
	check(is_equal_approx(GS.max_scroll_px(h.grid_layout, h.stage_panel.size), max_scroll), "scroll extent is exactly 7 rows beyond 14: %.2f vs %.2f" % [GS.max_scroll_px(h.grid_layout, h.stage_panel.size), max_scroll])
	check(h.grid_view.scroll_enabled, "grid scroll is enabled for >14 rows")
	check(is_equal_approx(h.grid_scroll_px, 0.0), "scroll starts at the bottom")
	check(h.lbl_stage1.visible, "S1 badge visible at bottom scroll")
	# Vertical drag scrolls by drag pixels; horizontal drag does nothing.
	var before: float = h.grid_scroll_px
	var drag_h := InputEventScreenDrag.new()
	drag_h.relative = Vector2(40.0, 0.0)
	h.grid_view._gui_input(drag_h)
	check(is_equal_approx(h.grid_scroll_px, before), "horizontal drag does nothing")
	var drag_v := InputEventScreenDrag.new()
	drag_v.relative = Vector2(0.0, -c)
	h.grid_view._gui_input(drag_v)
	check(is_equal_approx(h.grid_scroll_px, before + c), "vertical drag scrolls by exact drag pixels: %.2f vs %.2f" % [h.grid_scroll_px, before + c])
	# Mouse wheel works too.
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	var before_w: float = h.grid_scroll_px
	h.grid_view._gui_input(wheel)
	check(is_equal_approx(h.grid_scroll_px, before_w + c * 2.0), "mouse wheel scrolls by 2 cells")
	# Clamp to exactly 7 rows beyond 14 at the top.
	h._scroll_grid_by(100000.0)
	check(is_equal_approx(h.grid_scroll_px, max_scroll), "top clamp is exactly 7 rows beyond 14: %.2f vs %.2f" % [h.grid_scroll_px, max_scroll])
	check(h.lbl_stage2.visible, "S2 badge visible at top scroll")
	_check_pads_ui("advanced/top")
	# Scroll back down with wheel up and check bottom clamp.
	for i in 20:
		wheel = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		h.grid_view._gui_input(wheel)
	check(is_equal_approx(h.grid_scroll_px, 0.0), "wheel up clamps back to the bottom")
	# Badges scroll with the stack and only draw in the left margin.
	var gr: Rect2 = h.grid_view.get_global_rect()
	var pr: Rect2 = h.stage_panel.get_global_rect()
	for lab in [h.lbl_stage1, h.lbl_stage2]:
		if (lab as Label).visible:
			var lr: Rect2 = (lab as Label).get_global_rect()
			check(lr.end.x <= gr.position.x + 0.6 and pr.grow(0.6).encloses(lr), "stage badge stays in the left margin of the panel")
	# Default advanced two-stage fits 14 rows: no scroll.
	h.load_design(Design.default_design(), "earth")
	h.model.open_advanced()
	h.refresh()
	await frames(1)
	check(int(h.grid_layout.get("rows", 0)) == 14, "default Advanced two-stage is 14 rows")
	check(not h.grid_view.scroll_enabled, "14-row Advanced stack does not scroll")
	check(h.lbl_stage1.visible and h.lbl_stage2.visible, "S1 and S2 badges visible for 14-row two-stage stack")
	# Closing Advanced returns to one stage and hides badges.
	h.model.close_advanced()
	h.refresh()
	await frames(1)
	check(int(h.grid_layout.get("rows", 0)) == 10 and not h.lbl_stage1.visible and not h.lbl_stage2.visible, "closing Advanced returns to one stage and hides badges")

func run() -> void:
	_check_snap_table()
	_check_pure_layout()
	_check_pure_pads()
	_check_grid_math()
	reset_state()
	root.content_scale_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	gm = main.get_node("GameManager")
	menu = main.get_node("UI/Menu")
	safe = root.get_node("UISafeArea")
	check(menu != null and gm != null and safe != null, "main menu, game manager and safe area exist")
	menu.show_title(true)
	await frames(4)
	menu._open_hangar_2d()
	await frames(4)
	h = menu._hangar_2d
	check(h != null and h.visible, "2D hangar opens from the production route")
	# At 844x390 zero inset the stage panel keeps the spec rect.
	await _set_view(SIZE, profiles(SIZE)[0])
	var pr0: Rect2 = h.stage_panel.get_global_rect()
	check(absf(pr0.position.x - 252.0) < 0.6 and absf(pr0.position.y - 106.0) < 0.6 and absf(pr0.size.x - 300.0) < 0.6 and absf(pr0.size.y - 214.0) < 0.6, "844x390 stage panel rect is 252,106,300,214: " + str(pr0))
	for prof in profiles(SIZE):
		await _check_layout_profile(SIZE, prof)
	# Larger sizes: 15 px cell cap toggles through the same panel-relative formula.
	for vp in [Vector2(960, 540), Vector2(1280, 720)]:
		await _set_view(vp, profiles(vp)[0])
		var pc: float = GS.cell_px(h.stage_panel.size)
		check(is_equal_approx(pc, 15.0), "%dx%d panel reaches the 15 px cap" % [int(vp.x), int(vp.y)])
		h.load_design(null, "earth")
		h.refresh()
		await frames(1)
		var gr: Rect2 = h.grid_view.get_global_rect()
		var pn: Rect2 = h.stage_panel.get_global_rect()
		check(pn.grow(0.6).encloses(gr), "%dx%d grid inside stage panel" % [int(vp.x), int(vp.y)])
		_check_pads_ui("%dx%d" % [int(vp.x), int(vp.y)])
	# Back to 844x390 for swap and Advanced scroll checks.
	await _set_view(SIZE, profiles(SIZE)[0])
	await _check_swap_ui()
	await _check_advanced_scroll()
	# Finish cleanly.
	h.model.close_layer()
	h.model.close_advanced()
	h.visible = false
	if bool(gm.is_game_active):
		gm.return_to_menu()
	safe.clear_override()
	main.queue_free()
	await frames(3)
	print("ROUND50_BLUE_GRID_CHECKS %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
