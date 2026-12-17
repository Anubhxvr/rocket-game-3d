extends SceneTree
## Offline generator for the PlanetBadge atlas: assets/ui/planets.png
## 9 worlds x 128 px cells (1152 x 128), RGBA. Uses the game's own
## PlanetCatalog colours: ground_color, ocean_color, accent, atmosphere flag
## and gas-giant flag. Deterministic (fixed seeds, no network, 0 kr).
##
## Run: Godot --headless --path . --script tools/gen_planet_atlas.gd

const PlanetCatalogScript = preload("res://scripts/planet_catalog.gd")
const CELL := 128
const OUT_PATH := "res://assets/ui/planets.png"

func _initialize() -> void:
	var ids: Array = PlanetCatalogScript.get_ids()
	var img := Image.create(CELL * ids.size(), CELL, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in ids.size():
		var planet: Dictionary = PlanetCatalogScript.get_planet(str(ids[i]))
		_paint_cell(img, i * CELL, planet, i)
	var err := img.save_png(ProjectSettings.globalize_path(OUT_PATH))
	print("PLANET_ATLAS %s worlds=%d size=%dx%d err=%d" % [OUT_PATH, ids.size(), img.get_width(), img.get_height(), err])
	quit(0 if err == OK else 1)

func _paint_cell(img: Image, ox: int, planet: Dictionary, seed_index: int) -> void:
	var radius := 56.0
	var cx := CELL * 0.5
	var cy := CELL * 0.5
	var ground: Color = planet.get("ground_color", Color(0.4, 0.4, 0.4))
	var ocean: Color = planet.get("ocean_color", ground)
	var accent: Color = planet.get("accent", Color(0.8, 0.8, 0.8))
	var density := float(planet.get("surface_density", 0.0))
	var gas := bool(planet.get("is_gas_giant", false))
	var has_atmo := density > 0.0 and not gas
	var seed_val := 7919 * (seed_index + 3)
	# Light direction from the upper-left; terminator on the lower-right.
	var light := Vector2(-0.55, -0.5).normalized()
	for y in CELL:
		for x in CELL:
			var p := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy)
			var d := p.length()
			if d > radius + 3.0:
				continue
			var nx := p.x / radius
			var ny := p.y / radius
			var nz := sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
			var n := Vector3(nx, ny, nz)
			var lambert := clampf(n.x * light.x + n.y * light.y + n.z * math_sqrt(0.72), 0.0, 1.0)
			seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
			var noise := float((seed_val >> 16) & 0xff) / 255.0
			var base := ground.lerp(ocean, clampf(0.35 + 0.35 * sin(ny * 5.0 + seed_index * 1.7) + (noise - 0.5) * 0.18, 0.0, 1.0))
			if gas:
				var band := 0.5 + 0.5 * sin(ny * 13.0 + seed_index * 2.1 + noise * 0.25)
				base = ground.lerp(accent, band * 0.55)
			elif not has_atmo:
				base = base.lerp(ground, 0.55) * (0.82 + noise * 0.22)
			else:
				base = base.lerp(accent, 0.10 * noise)
			var shade := 0.16 + 0.92 * pow(lambert, 0.75)
			var col := Color(base.r * shade, base.g * shade, base.b * shade, 1.0)
			# Atmosphere hint: thin accent rim on the lit limb.
			if has_atmo and d > radius - 4.0:
				var rim_t := clampf((d - (radius - 4.0)) / 4.0, 0.0, 1.0)
				col = col.lerp(Color(accent.r, accent.g, accent.b, 1.0).lightened(0.25), rim_t * 0.45 * clampf(lambert + 0.25, 0.0, 1.0))
			var alpha := clampf(radius + 0.5 - d, 0.0, 1.0)
			if has_atmo and d > radius and d <= radius + 2.6:
				alpha = clampf((radius + 2.6 - d) / 2.6, 0.0, 1.0) * 0.45
				col = Color(accent.r, accent.g, accent.b, 1.0).lightened(0.2)
			img.set_pixel(ox + x, y, Color(col.r, col.g, col.b, maxf(alpha, col.a if d <= radius else alpha)))

func math_sqrt(v: float) -> float:
	return sqrt(v)
