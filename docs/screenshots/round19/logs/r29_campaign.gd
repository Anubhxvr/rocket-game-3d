extends SceneTree
## Round 19 (r29) campaign flow probe. Loads main.tscn with the real renderer,
## uses the owner's real user:// save (no reset, no dev unlock), and presses the
## real UI buttons. Writes screenshots to /tmp/r29_logs/.

const OUT := "/tmp/r29_logs/camp_"
const EntitlementsScript = preload("res://scripts/entitlements.gd")
const ProgressionScript = preload("res://scripts/progression.gd")
const RocketDesignScript = preload("res://scripts/rocket_design.gd")

var _main: Node = null
var _menu = null
var _gm = null
var _shot_i: int = 0


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


func _shot(tag: String) -> void:
	_shot_i += 1
	await _frames(2)
	var img: Image = get_root().get_texture().get_image()
	var path := "%s%02d_%s.png" % [OUT, _shot_i, tag]
	if img != null and not img.is_empty():
		img.save_png(path)
		print("SHOT ", path)
	else:
		print("SHOT_FAILED ", path)


func _log(tag: String) -> void:
	if _gm == null or _menu == null:
		return
	var r22 = _menu._r22_campaign
	var design = _gm.rocket_design if _gm.rocket_design != null else null
	print("STATE[%s] mission=%s design=%s design_id=%s launch_block=[%s] mission_block=[%s] game_active=%s mc_open=%s campaign_open=%s r22_visible=%s" % [
		tag,
		str(_gm.get_selected_mission_id()),
		str(design.design_name) if design != null else "null",
		str(design.get_slot_id("fins")) if design != null else "",
		str(_gm.get_launch_block_reason()),
		str(_gm.get_mission_block_reason()),
		str(_gm.is_game_active),
		str(_menu._mc_open),
		str(_menu._campaign_open),
		str(r22.visible and is_instance_valid(r22)) if r22 != null else "no_r22",
	])
	if r22 != null and is_instance_valid(r22):
		print("  R22 selected_step=%d btn_text=[%s] btn_disabled=%s lock=[%s] label=[%s] title=[%s]" % [
			r22.selected_step, r22.btn_primary.text, str(r22.btn_primary.disabled),
			r22.lbl_lock.text, r22.lbl_label.text, r22.lbl_title.text])
		for i in r22.row_items.size():
			var b: Button = r22.row_items[i]["button"]
			if b.visible:
				print("  row[%d] meta=%s step=%s text=[%s] rect=%s" % [i, str(b.get_meta("state", "")), str(b.get_meta("step", "")), str(r22.row_items[i]["name"].text), str(b.get_global_rect())])
	if _menu._lbl_launch_blocked_mc != null:
		print("  MC blocked label visible=%s text=[%s]" % [str(_menu._lbl_launch_blocked_mc.visible), _menu._lbl_launch_blocked_mc.text])
	var ls = _menu._launch_screen
	print("  launch_screen=%s" % ("none" if ls == null or not is_instance_valid(ls) else "present"))
	print("  is_blocked_beat=%s" % str(_menu.is_blocked_beat_active()))


func run() -> void:
	var rsize := Vector2i(844, 390)
	get_root().content_scale_size = rsize
	get_root().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_root().size = rsize
	_main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(_main)
	await _frames(6)
	_menu = _main.get_node("UI/Menu")
	_gm = _main.get_node("GameManager")
	# Wait for the boot/title to be ready (loading screen may run first).
	var waited := 0
	while waited < 2400:
		await _frames(1)
		waited += 1
		var title = _menu.get_node_or_null("TitleScreen")
		if title != null and title.visible and _menu.btn_campaign_title != null and _menu.btn_campaign_title.is_visible_in_tree():
			break
	print("BOOT_WAIT_FRAMES=", waited, " title_visible=", str(_menu.get_node("TitleScreen").visible))
	await _frames(10)
	await _shot("title")
	_log("title")
	print("ENTITLEMENTS full=%s owned=%s" % [str(EntitlementsScript.is_full_unlocked()), str(EntitlementsScript.owned_product_ids())])
	var locked_parts: Array = []
	for preset in RocketDesignScript.presets():
		if not ProgressionScript.design_selectable(preset):
			locked_parts.append(str(preset.design_name))
	print("PRESETS_NOT_SELECTABLE=", str(locked_parts))
	# 1) Title -> Campaign button (as a player clicks CAMPAIGN).
	_menu.btn_campaign_title.emit_signal("pressed")
	await _frames(20)
	await _shot("campaign_open")
	_log("campaign_open")
	var r22 = _menu._r22_campaign
	# 2) Select step 4 (locked in trial) to see the lock state, then back to 1.
	r22._select_step(4)
	r22.refresh()
	await _frames(4)
	await _shot("campaign_step4_locked")
	_log("campaign_step4_locked")
	r22.btn_primary.emit_signal("pressed")
	await _frames(6)
	_log("after_click_locked_step4")
	# 3) Step 1 (next) and press FLY.
	r22._select_step(1)
	r22.refresh()
	await _frames(4)
	await _shot("campaign_step1")
	_log("campaign_step1")
	r22.btn_primary.emit_signal("pressed")
	await _frames(20)
	await _shot("after_step1_fly")
	_log("after_step1_fly")
	# 4) Mission Control: press FLY / launch button.
	var mc_btn: Button = _menu.find_child("BtnLaunchSelected", true, false) as Button
	print("MC_LAUNCH_BTN=", "none" if mc_btn == null else ("text=[%s] disabled=%s rect=%s" % [mc_btn.text, str(mc_btn.disabled), str(mc_btn.get_global_rect())]))
	if mc_btn != null:
		mc_btn.emit_signal("pressed")
	await _frames(40)
	await _shot("after_launch_press")
	_log("after_launch_press")
	print("MISSION_STATE=", str(_gm.mission_state) if _gm.get("mission_state") != null else "?")
	# 5) Try the title-screen launch path with the default rocket too.
	if not _gm.is_game_active:
		await _frames(10)
		await _shot("still_blocked")
	print("PROBE_DONE")
	quit()
