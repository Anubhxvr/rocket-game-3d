extends SceneTree
## Round 11 offline encoder: converts raw backdrop PNGs to lossy WebP at
## quality 0.85 (falls back to 0.82/0.80 only when a plate exceeds 250 KB).
## Run: godot --headless --path . --script tools/encode_ui_images.gd

const JOBS := [
	["earth_backdrop_1920.png", "res://assets/ui/earth_backdrop.webp"],
	["earth_backdrop_phone.png", "res://assets/ui/earth_backdrop_phone.webp"],
	["earth_backdrop_high.png", "res://assets/ui/earth_backdrop_high.webp"],
]
const LIMIT_BYTES := 250 * 1024

func _initialize() -> void:
	var raw_dir := ProjectSettings.globalize_path("res://tools/_ui_bg_tmp")
	var out_dir := ProjectSettings.globalize_path("res://assets/ui")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ok := true
	for job in JOBS:
		var src := raw_dir.path_join(str(job[0]))
		var dst := out_dir.path_join(str(job[1]).get_file())
		var img := Image.new()
		var err := img.load(src)
		if err != OK:
			print("ENCODE FAIL load ", src, " err=", err)
			ok = false
			continue
		var best_size := -1
		var best_q := 0.85
		for q in [0.85, 0.82, 0.80]:
			var save_err := img.save_webp(dst, true, float(q))
			if save_err != OK:
				print("ENCODE FAIL save ", dst, " err=", save_err)
				ok = false
				break
			var f := FileAccess.open(dst, FileAccess.READ)
			var sz := int(f.get_length()) if f != null else 0
			if f != null:
				f.close()
			best_size = sz
			best_q = float(q)
			if sz <= LIMIT_BYTES:
				break
		print("ENCODE ", str(job[1]).get_file(), " ", img.get_width(), "x", img.get_height(), " bytes=", best_size, " q=", best_q, " limit=", LIMIT_BYTES, " ok=", best_size > 0 and best_size <= LIMIT_BYTES)
		if best_size <= 0 or best_size > LIMIT_BYTES:
			ok = false
	print("ENCODE_UI_IMAGES ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
