class_name PlayerSettings
extends RefCounted
## User preferences are separate from mission state and never change physics cadence.
const PATH := "user://player_settings.cfg"
var values := {"master": 0.8, "effects": 0.8, "engines": 0.8, "voice": 0.8, "graphics": 0, "fps": 60, "shake": true, "mute": false, "announcer": true, "language": 0}

func load_from(path: String = PATH) -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK: return
	for key in values:
		var value = config.get_value("settings", key, values[key])
		if typeof(value) == typeof(values[key]): values[key] = value
	for key in ["master", "effects", "engines", "voice"]: values[key] = clampf(values[key], 0, 1)
	values.graphics = clampi(values.graphics, 0, 1)
	values.language = clampi(values.language, 0, 1)
	if values.fps not in [0, 30, 60, 120]: values.fps = 60

func save_to(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	for key in values: config.set_value("settings", key, values[key])
	return config.save(path)

func apply(manager: Node) -> void:
	if DisplayServer.get_name() != "headless": Engine.max_fps = values.fps
	manager.camera_controller.shake_enabled = values.shake
	manager.menu_controller._set_quality(values.graphics)
	var audio := AudioManager.instance
	if audio:
		audio.master_volume = values.master
		audio.sfx_volume = values.effects
		audio.engine_volume = values.engines
		audio.voice_volume = values.voice
		audio.announcer_enabled = values.announcer
		audio.set_mute(values.mute)
