extends SceneTree
## Round 15 offline encoder: raw cloud PNGs -> lossy WebP q0.85 (falls back
## only when a map exceeds its byte target, same pattern as encode_ui_images.gd).
## Run: Godot --headless --path . --script tools/encode_cloud_textures.gd -- --src-dir <dir> --out-dir <dir>

const MAP_LIMIT := 60 * 1024
const PUFF_ATLAS_LIMIT := 90 * 1024
const PUFF_ATLAS_HALF_LIMIT := 45 * 1024
const TOTAL_LIMIT := 600 * 1024
const JOBS := [
	["earth_clouds_a.png", "earth_clouds_a.webp", MAP_LIMIT],
	["venus_clouds_a.png", "venus_clouds_a.webp", MAP_LIMIT],
	["jupiter_clouds_a.png", "jupiter_clouds_a.webp", MAP_LIMIT],
	["saturn_clouds_a.png", "saturn_clouds_a.webp", MAP_LIMIT],
	["uranus_clouds_a.png", "uranus_clouds_a.webp", MAP_LIMIT],
	["neptune_clouds_a.png", "neptune_clouds_a.webp", MAP_LIMIT],
	["mars_clouds_a.png", "mars_clouds_a.webp", MAP_LIMIT],
	["earth_clouds_b.png", "earth_clouds_b.webp", TOTAL_LIMIT],
	["sky_noise.png", "sky_noise.webp", TOTAL_LIMIT],
	["puff_atlas.png", "puff_atlas.webp", PUFF_ATLAS_LIMIT],
	["puff_atlas_half.png", "puff_atlas_half.webp", PUFF_ATLAS_HALF_LIMIT],
]

func _arg_value(args: PackedStringArray, key: String, fallback: String) -> String:
	for i in args.size():
		if str(args[i]) == key and i + 1 < args.size():
			return str(args[i + 1])
	return fallback

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var src_dir := _arg_value(args, "--src-dir", ProjectSettings.globalize_path("res://tools/_cloud_tmp"))
	var out_dir := _arg_value(args, "--out-dir", ProjectSettings.globalize_path("res://assets/clouds"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ok := true
	var total_bytes := 0
	for job in JOBS:
		var src := src_dir.path_join(str(job[0]))
		var dst := out_dir.path_join(str(job[1]))
		var img := Image.new()
		var err := img.load(src)
		if err != OK:
			print("CLOUD_ENCODE FAIL load ", src, " err=", err)
			ok = false
			continue
		var limit := int(job[2])
		var best_size := -1
		var best_q := 0.85
		for q in [0.85, 0.82, 0.80]:
			var save_err := img.save_webp(dst, true, float(q))
			if save_err != OK:
				print("CLOUD_ENCODE FAIL save ", dst, " err=", save_err)
				ok = false
				break
			var f := FileAccess.open(dst, FileAccess.READ)
			var sz := int(f.get_length()) if f != null else 0
			if f != null:
				f.close()
			best_size = sz
			best_q = float(q)
			if sz > 0 and sz <= limit:
				break
		total_bytes += maxi(best_size, 0)
		print("CLOUD_ENCODE ", str(job[1]), " ", img.get_width(), "x", img.get_height(), " bytes=", best_size, " q=", best_q, " limit=", limit, " ok=", best_size > 0 and best_size <= limit)
		if best_size <= 0 or best_size > limit:
			ok = false
	if total_bytes > TOTAL_LIMIT:
		print("CLOUD_ENCODE FAIL total_bytes=", total_bytes, " limit=", TOTAL_LIMIT)
		ok = false
	print("CLOUD_ENCODE_TOTAL bytes=", total_bytes, " limit=", TOTAL_LIMIT)
	print("CLOUD_ENCODE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
