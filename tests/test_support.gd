extends RefCounted

static func flush_audio(tree: SceneTree) -> void:
	# Accelerated frames can reach quit before the real-time audio thread retires playback.
	# Yield render frames for 100 ms after freeing players; do not block the main thread.
	var deadline := Time.get_ticks_msec() + 100
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
