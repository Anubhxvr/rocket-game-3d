extends RefCounted
## Round 7 haptics helper. Uses Godot's handheld vibration on phones; no-op on
## desktop/headless. Respects the Haptics setting (Audio tab).

static func enabled() -> bool:
	return SettingsStore.haptics_enabled()

static func pulse(ms: int = 18) -> bool:
	if not enabled():
		return false
	if OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android"):
		Input.vibrate_handheld(maxi(1, ms))
		return true
	return false

static func tap() -> bool:
	return pulse(12)

static func alert() -> bool:
	return pulse(35)

static func staging() -> bool:
	return pulse(28)

static func touchdown() -> bool:
	return pulse(45)
