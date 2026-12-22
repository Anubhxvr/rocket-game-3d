class_name BootController
extends Node
## Round 14c boot entry: shows the loading screen first, then runs real startup
## jobs in order. Heavy pure work (combo table, audio streams, resource reads)
## runs off the main thread or through ResourceLoader threaded requests.

const LoadingScreenScript = preload("res://scripts/loading_screen.gd")
const LoadingRunnerScript = preload("res://scripts/loading_runner.gd")
const ComboTableScript = preload("res://scripts/combo_table.gd")
const SettingsStoreScript = preload("res://scripts/settings_store.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")

const BOOT_RESOURCES: Array[String] = [
	"res://assets/fonts/SpaceGrotesk.ttf",
	"res://assets/fonts/Inter.ttf",
	"res://assets/fonts/JetBrainsMono.ttf",
	"res://assets/ui/earth_backdrop.webp",
	"res://assets/ui/earth_backdrop_phone.webp",
	"res://assets/ui/earth_backdrop_high.webp",
	"res://assets/ui/planets.png",
	"res://assets/ui/planet_portraits.webp",
	"res://assets/clouds/earth_clouds_a.webp",
	"res://assets/clouds/earth_clouds_b.webp",
	"res://assets/clouds/mars_clouds_a.webp",
	"res://assets/clouds/venus_clouds_a.webp",
	"res://assets/clouds/jupiter_clouds_a.webp",
	"res://assets/clouds/saturn_clouds_a.webp",
	"res://assets/clouds/uranus_clouds_a.webp",
	"res://assets/clouds/neptune_clouds_a.webp",
	"res://assets/clouds/sky_noise.webp",
	"res://assets/clouds/puff_atlas.webp",
	"res://assets/clouds/puff_atlas_half.webp",
	"res://assets/atmosphere.gdshader",
	"res://assets/ground.gdshader",
	"res://assets/cloud_shell.gdshader",
	"res://assets/cloud_deck.gdshader",
	"res://assets/cloud_deck_low.gdshader",
	"res://assets/title_atmosphere.gdshader",
	"res://assets/title_sun_halo.gdshader",
	"res://shaders/planet_surface.gdshader",
	"res://shaders/planet_ring.gdshader",
	"res://assets/planets/earth_albedo.webp",
	"res://assets/planets/earth_detail.webp",
	"res://assets/planets/earth_night.webp",
	"res://assets/vehicle_surface.gdshader",
	"res://assets/exhaust.gdshader",
	"res://assets/plasma.gdshader",
	"res://assets/ocean.gdshader",
	"res://scenes/engine_rig.tscn",
	"res://scenes/rocket_stack.tscn",
	"res://scenes/booster.tscn",
	"res://scenes/ship.tscn",
	# Round 34: main.tscn is loaded at the launch_site step instead of racing
	# the combo bake on the worker pool; cold boot stays at or below round 33.
]

## Round 52: only these files load before the title. Everything else in
## BOOT_RESOURCES is requested after title_screen_shown and does not gate title.
const TITLE_RESOURCES: Array[String] = [
	"res://assets/fonts/SpaceGrotesk.ttf",
	"res://assets/fonts/Inter.ttf",
	"res://assets/fonts/JetBrainsMono.ttf",
	"res://assets/clouds/earth_clouds_a.webp",
	"res://assets/clouds/earth_clouds_b.webp",
	"res://assets/planets/earth_albedo.webp",
	"res://assets/planets/earth_detail.webp",
	"res://assets/planets/earth_night.webp",
	"res://assets/title_atmosphere.gdshader",
	"res://assets/title_sun_halo.gdshader",
	"res://shaders/planet_surface.gdshader",
	"res://assets/cloud_shell.gdshader",
]

signal boot_finished(ok: bool)
const FillSwitchScript = preload("res://scripts/fill_switches.gd")

var auto_start: bool = true
var force_combo_rebuild: bool = false
var step_timeout_sec: float = 60.0
var trace_path: String = ""
var boot_ok: bool = false
var title_shown: bool = false
var game_ready: bool = false
var title_wall_unix: float = 0.0
var _post_title_running: bool = false
var _deferred_paths: Array[String] = []
var _deferred_started: Array[String] = []
var _game_scene_requested: bool = false

var screen: LoadingScreen = null
var runner: LoadingRunner = null
var main_node: Node = null
var _gm: Node = null
var _menu: Node = null
var _title: Node = null
var _audio: Node = null
var _jobs: Array = []

var _combo_thread: Thread = null
var _combo_joined: bool = false
var _combo_start_ms: int = 0
var _system_detail: String = ""
var _res_list: Array[String] = []
var _res_error: String = ""
var _res_progress: Dictionary = {}
var _booting: bool = false
var main_scene_path: String = "res://scenes/title_shell.tscn"
var game_scene_path: String = "res://scenes/main.tscn"
var _launch_site_error: String = ""
var _launch_site_ok: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	BootTiming.reset()
	BootTiming.record("autoloads_ready", -1.0, {"autoloads": ["Audio", "UISafeArea"], "autoload_timings": BootTiming.autoload_rows()})
	LoadingTrace.reset()
	LoadingTrace.mark("boot_start")
	screen = LoadingScreenScript.new()
	screen.name = "LoadingScreen"
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.present()
	if auto_start:
		_start_boot.call_deferred()


func _start_boot() -> void:
	if _booting:
		return
	_booting = true
	await get_tree().process_frame
	LoadingTrace.mark("loader_first_frame")
	_jobs = _build_jobs()
	runner = LoadingRunnerScript.new()
	runner.name = "LoadingRunner"
	add_child(runner)
	runner.finished.connect(_on_runner_finished)
	if screen != null and is_instance_valid(screen):
		screen.retry_requested.connect(_on_retry_requested)
		screen.quit_requested.connect(_on_quit_requested)
	runner.setup(screen, _jobs, step_timeout_sec, true, false)
	runner.start()


func _build_jobs() -> Array:
	return [
		{"id": "systems", "label": "Starting systems", "weight": 3.0, "start": _start_systems, "poll": _poll_done, "retryable": true},
		{"id": "flight_data", "label": "Preparing flight data", "weight": 24.0, "start": _start_combo, "poll": _poll_combo, "retryable": false},
		{"id": "audio", "label": "Loading audio", "weight": 12.0, "start": _start_audio, "poll": _poll_audio, "retryable": true},
		{"id": "assets", "label": "Loading models and textures", "weight": 28.0, "start": _start_assets, "poll": _poll_assets, "retryable": true},
		{"id": "launch_site", "label": "Building launch site", "weight": 8.0, "start": _start_launch_site, "poll": _poll_launch_site, "retryable": false},
		{"id": "launch_pad", "label": "Preparing launch pad", "weight": 8.0, "start": _start_launch_pad, "poll": _poll_done, "retryable": false},
		{"id": "menus", "label": "Preparing menus", "weight": 11.0, "start": _start_menus, "poll": _poll_done, "retryable": false},
		{"id": "title_view", "label": "Compiling title view", "weight": 6.0, "start": _start_title_view, "poll": _poll_done, "retryable": false},
	]


func _poll_done() -> Dictionary:
	return {"done": true, "fraction": 1.0, "ok": true, "detail": _system_detail}


## Round 31 startup substep marks: actual milliseconds per substep in the trace.
func _mark_substep(event_name: String, start_usec: int, extra: Dictionary = {}) -> void:
	var data := extra.duplicate()
	data["ms"] = snappedf(float(Time.get_ticks_usec() - start_usec) / 1000.0, 0.001)
	LoadingTrace.mark(event_name, data)


# ---------------------------------------------------------------- systems
func _start_systems() -> void:
	BootTiming.begin_span("project_settings_and_asset_import_checks")
	var t0: int = Time.get_ticks_usec()
	SettingsStoreScript.load_settings()
	SaveStoreScript.load_data()
	BootTiming.add_span("project_settings_and_asset_import_checks", float(Time.get_ticks_usec() - t0) / 1000.0, {"part": "settings_and_save"})
	# Motion preference is read from the same settings file for the loader.
	if screen != null and is_instance_valid(screen):
		screen.reduced_motion = bool(SettingsStoreScript.get_value("reduce_motion", false))
	_system_detail = "settings+save %.2f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0)


# ---------------------------------------------------------------- combo table worker
func _start_combo() -> void:
	_combo_joined = false
	_combo_start_ms = Time.get_ticks_msec()
	if ComboTableScript.is_loaded() and not force_combo_rebuild:
		ComboTableScript.build_progress = 1.0
		_combo_joined = true
		return
	if force_combo_rebuild:
		ComboTableScript.reset_for_tests()
	ComboTableScript.build_progress = 0.0
	_combo_thread = Thread.new()
	var err: int = _combo_thread.start(Callable(ComboTableScript, "ensure_loaded"))
	if err != OK:
		_combo_thread = null
		_system_detail = "combo worker did not start: %d" % err


func _poll_combo() -> Dictionary:
	if _combo_thread == null:
		_record_combo_meta()
		return {"done": true, "fraction": 1.0, "ok": ComboTableScript.is_loaded(), "detail": _system_detail}
	if not _combo_joined and _combo_thread.is_alive():
		# Round 33: let the 42,000-row bake finish in the worker while audio,
		# assets and the launch site load. The menus step joins the worker before
		# any menu/title code runs. The loading bar still counts real work, but
		# the flight-data step does not stall the other jobs on the bake.
		return {"done": true, "fraction": 1.0, "ok": true, "detail": "worker baking %d rows" % ComboTableScript.COMBO_COUNT}
	_join_combo()
	return {"done": true, "fraction": 1.0, "ok": ComboTableScript.is_loaded(), "detail": "%s, %d ms" % [ComboTableScript.source(), Time.get_ticks_msec() - _combo_start_ms]}


func _record_combo_meta() -> void:
	if LoadingTrace.meta.has("combo_job_ms"):
		return
	var elapsed_ms: int = Time.get_ticks_msec() - _combo_start_ms
	LoadingTrace.meta["combo_source"] = ComboTableScript.source()
	LoadingTrace.meta["combo_build_ms"] = ComboTableScript.build_time_ms()
	LoadingTrace.meta["combo_load_ms"] = ComboTableScript.load_time_ms()
	LoadingTrace.meta["combo_job_ms"] = elapsed_ms


func _join_combo() -> void:
	if _combo_thread != null and not _combo_joined:
		_combo_thread.wait_to_finish()
		_combo_joined = true
	_record_combo_meta()



# ---------------------------------------------------------------- audio
func _start_audio() -> void:
	_audio = AudioManagerScript.instance
	if _audio == null or not is_instance_valid(_audio):
		# --script checks do not always create project autoloads.
		_audio = AudioManagerScript.new()
		_audio.name = "AudioBoot"
		add_child(_audio)
	_system_detail = ""
	_audio.boot_prepare_begin()


func _poll_audio() -> Dictionary:
	if _audio == null or not is_instance_valid(_audio):
		return {"done": true, "fraction": 1.0, "ok": false, "detail": "Audio manager missing."}
	var st: Dictionary = _audio.boot_prepare_status()
	return st


# ---------------------------------------------------------------- resources
func _start_assets() -> void:
	_res_list = []
	_res_progress = {}
	_res_error = ""
	var check_t0: int = Time.get_ticks_usec()
	# Existence checks stay cheap and cover the full manifest.
	for path in BOOT_RESOURCES:
		if not ResourceLoader.exists(path):
			_res_error = "Missing resource: " + path
			return
	BootTiming.add_span("project_settings_and_asset_import_checks", float(Time.get_ticks_usec() - check_t0) / 1000.0, {"part": "asset_import_checks", "files": BOOT_RESOURCES.size()})
	# Round 52: decode only what the title draws. The rest is loaded after title.
	for path in TITLE_RESOURCES:
		var err: int = ResourceLoader.load_threaded_request(path)
		if err != OK:
			_res_error = "Cannot start load for: " + path
			return
		_res_list.append(path)
		BootTiming.note_asset(path, "TITLE_RESOURCES")


func _poll_assets() -> Dictionary:
	if _res_error != "":
		return {"done": true, "fraction": 0.0, "ok": false, "detail": _res_error}
	if _res_list.is_empty():
		return {"done": true, "fraction": 1.0, "ok": true}
	var total: float = 0.0
	var all_done: bool = true
	for path in _res_list:
		var prog: Array = [0.0]
		var status: int = ResourceLoader.load_threaded_get_status(path, prog)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			total += 1.0
		elif status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			total += clampf(float(prog[0]), 0.0, 1.0) if prog.size() > 0 else 0.0
			all_done = false
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_res_error = "Failed to load: " + path
			return {"done": true, "fraction": total / float(_res_list.size()), "ok": false, "detail": _res_error}
		else:
			all_done = false
	var frac: float = total / float(_res_list.size())
	if not all_done:
		return {"done": false, "fraction": frac, "ok": true}
	for path in _res_list:
		var res = ResourceLoader.load_threaded_get(path)
		if res == null:
			_res_error = "Empty resource: " + path
			return {"done": true, "fraction": frac, "ok": false, "detail": _res_error}
	_res_progress["items"] = _res_list.size()
	return {"done": true, "fraction": 1.0, "ok": true, "detail": "%d files" % _res_list.size()}


# ---------------------------------------------------------------- main scene (staged)
func _start_launch_site() -> void:
	_launch_site_ok = false
	_launch_site_error = ""
	BootTiming.begin_span("main_scene_instantiation")
	var t_load: int = Time.get_ticks_usec()
	BootTiming.note_asset(main_scene_path, "main_scene")
	var packed = ResourceLoader.load(main_scene_path)
	_mark_substep("main_scene_load", t_load)
	if packed == null or not (packed is PackedScene):
		_launch_site_error = "main.tscn did not load: " + main_scene_path
		_system_detail = _launch_site_error
		return
	var t_inst: int = Time.get_ticks_usec()
	main_node = (packed as PackedScene).instantiate()
	if main_node == null:
		_launch_site_error = "main.tscn did not instantiate: " + main_scene_path
		_system_detail = _launch_site_error
		return
	main_node.name = "Main"
	main_node.set_meta("staged_boot", true)
	add_child(main_node)
	_mark_substep("main_scene_instantiate", t_inst, {"children": main_node.get_child_count()})
	_gm = main_node.get_node_or_null("GameManager")
	_menu = main_node.get_node_or_null("UI/Menu")
	_title = _menu.get_node_or_null("TitleScene") if _menu != null else null
	if _menu == null:
		_launch_site_error = "main.tscn is missing Menu"
		_system_detail = _launch_site_error
		return
	_launch_site_ok = true
	_system_detail = "title shell instantiated" if _gm == null else "main scene instantiated"
	BootTiming.end_span("main_scene_instantiation", {"scene": main_scene_path, "children": main_node.get_child_count(), "title_shell": _gm == null})


func _poll_launch_site() -> Dictionary:
	return {"done": true, "fraction": 1.0 if _launch_site_ok else 0.0, "ok": _launch_site_ok, "detail": _launch_site_error}


func _start_launch_pad() -> void:
	# Round 52: the title does not draw the launch pad or vehicle. Their setup
	# runs after title_screen_shown, once the game scene is attached.
	_system_detail = "pad deferred until after title"


func _start_menus() -> void:
	_join_combo()
	BootTiming.begin_span("fonts_and_themes")
	if _menu != null and _menu.has_method("boot_settings"):
		var t_set: int = Time.get_ticks_usec()
		_menu.boot_settings()
		_mark_substep("boot_settings", t_set)
		var t_shell: int = Time.get_ticks_usec()
		_menu.boot_shell()
		_mark_substep("boot_shell", t_shell)
		var t_screens: int = Time.get_ticks_usec()
		_menu.boot_screens()
		_mark_substep("boot_screens", t_screens)
	BootTiming.end_span("fonts_and_themes", {"scope": "menu boot settings, shell, screens, title shell"})
	_system_detail = "menus prepared"


func _start_title_view() -> void:
	if _title != null and _title.has_method("boot_build"):
		var t_build: int = Time.get_ticks_usec()
		_title.boot_build()
		_mark_substep("title_build", t_build)
	if _menu != null and _menu.has_method("boot_show_title"):
		var t_show: int = Time.get_ticks_usec()
		_menu.boot_show_title()
		_mark_substep("title_show", t_show)
	_system_detail = "title built"


# ---------------------------------------------------------------- finish / errors
func _on_runner_finished(ok: bool) -> void:
	LoadingTrace.meta["renderer"] = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown"))
	LoadingTrace.meta["platform"] = OS.get_name()
	LoadingTrace.meta["display"] = DisplayServer.get_name()
	LoadingTrace.meta["headless"] = DisplayServer.get_name() == "headless"
	if ok:
		# Keep the opaque loader up until the first title frame is drawn.
		var t_frames: int = Time.get_ticks_usec()
		for i in 2:
			if not is_inside_tree():
				return
			await get_tree().process_frame
		_mark_substep("title_frame_wait", t_frames, {"frames": 2})
		if DisplayServer.get_name() != "headless" and is_inside_tree():
			var t_draw: int = Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			_mark_substep("title_post_draw_wait", t_draw)
		BootTiming.record("first_frame_drawn", -1.0, {"headless": DisplayServer.get_name() == "headless", "frames_waited": 2})
		LoadingTrace.mark("title_visible")
		BootTiming.record("title_screen_shown", -1.0, {"headless": DisplayServer.get_name() == "headless"})
		if screen != null and is_instance_valid(screen):
			screen.visible = false
		title_shown = true
		title_wall_unix = Time.get_unix_time_from_system()
		LoadingTrace.meta["title_wall_unix"] = title_wall_unix
		# Round 52: title is up. Start real progress and load the rest behind it.
		_start_post_title()
		return
	LoadingTrace.mark("boot_failed", {"step": runner.error_step if runner != null else "", "detail": runner.error_detail if runner != null else ""})
	boot_ok = false
	var saved_fail := LoadingTrace.save_trace(trace_path)
	if saved_fail != "":
		LoadingTrace.meta["trace_path"] = saved_fail
	boot_finished.emit(false)


## Round 52: build the hangar UI first (cheap), then worker-load every deferred
## asset and the main game scene. Title stays live and its progress is real work.
func _start_post_title() -> void:
	if _post_title_running or game_ready:
		return
	_post_title_running = true
	_deferred_paths = []
	for path in BOOT_RESOURCES:
		if not TITLE_RESOURCES.has(path):
			_deferred_paths.append(path)
	_deferred_started = []
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("boot_after_title"):
		_menu.boot_after_title()
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("set_title_boot_progress"):
		_menu.set_title_boot_progress("Preparing hangar", 0.02, false, false)
	await _post_title_build_hangar()
	if not is_inside_tree():
		return
	# Start worker loads after the hangar is interactive.
	for path in _deferred_paths:
		if _deferred_started.has(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_deferred_started.append(path)
	if not _game_scene_requested:
		_game_scene_requested = ResourceLoader.load_threaded_request(game_scene_path) == OK
	if not _game_scene_requested:
		push_error("R52_BOOT cannot start game scene load: " + game_scene_path)
	await _post_title_poll_loads()

func _post_title_build_hangar() -> void:
	if _menu == null or not is_instance_valid(_menu):
		return
	await get_tree().process_frame
	if _menu.has_method("_ensure_hangar_2d"):
		_menu._ensure_hangar_2d()
	if _menu.has_method("set_title_boot_progress"):
		_menu.set_title_boot_progress("Loading flight systems", 0.10, true, false)

func _post_title_poll_loads() -> void:
	var total_weight := 90.0
	while is_inside_tree():
		var done_weight := 0.0
		var all_deferred := true
		for path in _deferred_paths:
			var prog: Array = [0.0]
			var st: int = ResourceLoader.load_threaded_get_status(path, prog)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				done_weight += 1.0
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				done_weight += clampf(float(prog[0]), 0.0, 1.0) if prog.size() > 0 else 0.0
				all_deferred = false
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("R52_BOOT deferred asset failed: " + path)
				done_weight += 1.0
			else:
				all_deferred = false
		var game_prog: Array = [0.0]
		var game_st: int = ResourceLoader.load_threaded_get_status(game_scene_path, game_prog)
		var game_done: bool = game_st == ResourceLoader.THREAD_LOAD_LOADED
		if game_st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			done_weight += 55.0 * (clampf(float(game_prog[0]), 0.0, 1.0) if game_prog.size() > 0 else 0.0)
		elif game_done:
			done_weight += 55.0
		elif game_st == ResourceLoader.THREAD_LOAD_FAILED or game_st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("R52_BOOT game scene failed: " + game_scene_path)
			boot_finished.emit(false)
			return
		var frac := 0.10 + 0.80 * clampf(done_weight / total_weight, 0.0, 1.0)
		if _menu != null and is_instance_valid(_menu) and _menu.has_method("set_title_boot_progress"):
			_menu.set_title_boot_progress("Loading flight systems", frac, true, false)
		if all_deferred and game_done:
			break
		await get_tree().process_frame
	if not is_inside_tree():
		return
	# Real decoded deferred resources: fetch once so the cache holds them.
	for path in _deferred_paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(path)
	BootTiming.record("deferred_assets_loaded", -1.0, {"files": _deferred_paths.size()})
	var packed = ResourceLoader.load_threaded_get(game_scene_path)
	if packed == null or not (packed is PackedScene):
		push_error("R52_BOOT game scene did not load: " + game_scene_path)
		boot_finished.emit(false)
		return
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("set_title_boot_progress"):
		_menu.set_title_boot_progress("Building flight world", 0.92, true, false)
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await _attach_game_scene(packed as PackedScene)

func _attach_game_scene(packed: PackedScene) -> void:
	var old_shell := main_node
	var old_ui := old_shell.get_node_or_null("UI") if old_shell != null else null
	var menu_node := _menu
	if old_ui != null and menu_node != null and menu_node.get_parent() == old_ui:
		old_ui.remove_child(menu_node)
	var t_inst: int = Time.get_ticks_usec()
	var game_root: Node = packed.instantiate()
	if game_root == null:
		push_error("R52_BOOT game scene did not instantiate")
		boot_finished.emit(false)
		return
	game_root.name = "Main"
	game_root.set_meta("staged_boot", true)
	# Drop the scene copy of Menu; the live title Menu keeps its state and look.
	var dup_menu := game_root.get_node_or_null("UI/Menu")
	if dup_menu != null:
		dup_menu.get_parent().remove_child(dup_menu)
		dup_menu.free()
	if menu_node != null:
		var ui := game_root.get_node_or_null("UI")
		if ui != null:
			ui.add_child(menu_node)
			menu_node.name = "Menu"
	add_child(game_root)
	main_node = game_root
	_gm = main_node.get_node_or_null("GameManager")
	if menu_node != null:
		menu_node.game_manager = _gm
	if _gm != null and menu_node != null:
		# The scene NodePath resolved to the removed duplicate Menu. Point
		# GameManager and the title Menu at the live staged instances.
		_gm.set("menu_controller", menu_node)
	if old_shell != null and is_instance_valid(old_shell):
		old_shell.queue_free()
	if _gm == null:
		push_error("R52_BOOT game scene is missing GameManager")
		boot_finished.emit(false)
		return
	_mark_substep("game_scene_instantiate", t_inst, {"children": main_node.get_child_count()})
	BootTiming.add_span("game_scene_instantiated", float(Time.get_ticks_usec() - t_inst) / 1000.0, {"scene": game_scene_path})
	var t_prep: int = Time.get_ticks_usec()
	_gm.boot_prepare()
	_mark_substep("boot_prepare", t_prep)
	var t_pad: int = Time.get_ticks_usec()
	_gm.boot_prepare_pad()
	_mark_substep("boot_prepare_pad", t_pad)
	_gm.boot_finish()
	if menu_node != null and is_instance_valid(menu_node):
		menu_node._connect_game_signals()
		menu_node._sync_from_game_manager()
		if menu_node.has_method("_apply_startup_settings"):
			menu_node._apply_startup_settings()
		var hud = menu_node._hud_node() if menu_node.has_method("_hud_node") else null
		if hud != null and is_instance_valid(hud):
			hud.visible = false
		if DisplayServer.get_name() != "headless" and menu_node.has_method("restore_saved_selection_ui"):
			menu_node.restore_saved_selection_ui()
		menu_node._refresh_all()
		if menu_node.has_method("set_title_boot_progress"):
			menu_node.set_title_boot_progress("Ready", 1.0, true, true)
	var sw := FillSwitchScript.apply_from_cmdline(main_node, _menu)
	if not bool(sw.get("ok", false)):
		push_error("FILL_SWITCH_ARG_ERROR " + str(sw.get("error", "unknown")))
	if QualityTier.is_probe_requested():
		var probe_script = load("res://scripts/perf_probe.gd")
		if probe_script != null:
			var probe = probe_script.new()
			probe.name = "PerfProbe"
			add_child(probe)
			probe.begin(self, _gm)
	game_ready = true
	boot_ok = true
	BootTiming.record("game_ready", -1.0, {"title_to_game_ready_ms": snappedf(maxf(0.0, BootTiming._now_ms() - _row_at("title_screen_shown")), 0.001)})
	# Round 37 hidden prebuild runs only after the game is ready, never while
	# the player is waiting on the title or opening the hangar.
	if _menu != null and is_instance_valid(_menu) and _menu.has_method("schedule_deferred_hidden_prebuild"):
		_menu.schedule_deferred_hidden_prebuild()
	LoadingTrace.mark("game_ready")
	var saved := LoadingTrace.save_trace(trace_path)
	if saved != "":
		LoadingTrace.meta["trace_path"] = saved
	_post_title_running = false
	boot_finished.emit(true)


func _row_at(phase: String) -> float:
	var snap: Dictionary = BootTiming.snapshot()
	for row in snap.get("phases", []):
		if str((row as Dictionary).get("id", "")) == phase:
			return float((row as Dictionary).get("at_ms", 0.0))
	return 0.0


func _on_retry_requested() -> void:
	# Retry restarts the scene for ordinary step errors. A live worker cannot be
	# killed safely, so retry stays hidden for that case via retryable=false.
	if get_tree() != null and get_tree().current_scene == self:
		get_tree().reload_current_scene()


func _on_quit_requested() -> void:
	if get_tree() != null:
		get_tree().quit(1)
