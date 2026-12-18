extends SceneTree
## Offline R1 asset generator: rasterizes the 18 Lucide-based 24x24 icons to
## 24/48/72 PNG (1x/2x/3x) and writes the 64x64 grain tile at 4.3% alpha.
## Run: Godot --headless --path . --script tools/gen_aether_assets.gd

const ICONS := [
	"flag", "console", "rocket", "wrench", "branch", "clipboard-check", "medal", "sliders",
	"help", "back", "next", "plus", "check", "lock", "warning", "info", "save", "close",
]
const SIZES := [24, 48, 72]

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://assets/ui/icons/aether")
	var ok := true
	for n in ICONS:
		var src_path := "%s/svg/%s.svg" % [base, n]
		var src := FileAccess.get_file_as_string(src_path)
		if src == "":
			push_error("Missing icon SVG: " + src_path)
			ok = false
			continue
		src = src.replace("currentColor", "#FFFFFF")
		for px in SIZES:
			var img := Image.new()
			var err := img.load_svg_from_string(src, float(px) / 24.0)
			if err != OK:
				push_error("SVG load failed %s %d: %d" % [n, px, err])
				ok = false
				continue
			if img.get_width() != px or img.get_height() != px:
				img.resize(px, px, Image.INTERPOLATE_LANCZOS)
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			img.save_png("%s/%s_%d.png" % [base, n, px])
	var grain := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 180118
	for y in 64:
		for x in 64:
			var v: int = rng.randi_range(96, 255)
			grain.set_pixel(x, y, Color8(v, v, v, 11))
	grain.save_png(ProjectSettings.globalize_path("res://assets/ui/aether_grain.png"))
	print("AETHER_ASSETS ", "PASS" if ok else "FAIL", " icons=", ICONS.size(), " sizes=", SIZES)
	quit(0 if ok else 1)
