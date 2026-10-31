extends CanvasLayer
## Independent, compressed-scale celestial atlas. Opening preserves the local mission.
const Ephemeris = preload("res://scripts/planet_ephemeris.gd")
const META := {
	"Sun": [696340.0, 132712440018.0, 7.25, 609.12, "G2V star • fusion-powered photosphere\nContains almost all the solar system's mass."],
	"Mercury": [2439.7, 22031.9, 0.034, 1407.6, "Cratered terrestrial world • almost airless\nA slow rotation and extreme day/night temperatures."],
	"Venus": [6051.8, 324858.6, 177.36, -5832.5, "Rocky world • dense CO₂ atmosphere\nSulfuric-acid clouds conceal a very hot surface."],
	"Earth": [6371.0, 398600.44, 23.44, 23.934, "Ocean world • nitrogen/oxygen atmosphere\nContinents, moving cloud layer and night-side cities.\nOrbit shown uses the Earth–Moon barycenter."],
	"Mars": [3389.5, 42828.38, 25.19, 24.623, "Rocky desert • thin CO₂ atmosphere\nPolar ice, ancient basins and giant volcanoes."],
	"Jupiter": [69911.0, 126686534.0, 3.13, 9.925, "Gas giant • hydrogen and helium\nCloud bands, the Great Red Spot and four Galilean moons."],
	"Saturn": [58232.0, 37931187.0, 26.73, 10.7, "Gas giant • icy rings with the Cassini division\nTitan and Enceladus are among its diverse moons."],
	"Uranus": [25362.0, 5793939.0, 97.77, -17.24, "Ice giant • methane-tinted atmosphere\nIts extreme axial tilt gives it unusual seasons."],
	"Neptune": [24622.0, 6836529.0, 28.32, 16.11, "Ice giant • dynamic methane atmosphere\nTriton follows a retrograde orbit."],
}
const TEXTURES := {"Sun": "sun", "Mercury": "mercury", "Venus": "venus_atmosphere", "Earth": "earth_daymap", "Mars": "mars", "Jupiter": "jupiter", "Saturn": "saturn", "Uranus": "uranus", "Neptune": "neptune"}
# Major moons: parent, radius km, semi-major axis km, period days, orbit inclination degrees.
# Circular display orbits are illustrative, not dated satellite ephemerides.
const MOONS := {
	"Moon": ["Earth", 1737.4, 384400.0, 27.3217, 5.145],
	"Phobos": ["Mars", 11.1, 9376.0, 0.3189, 1.1], "Deimos": ["Mars", 6.2, 23463.0, 1.2624, 1.8],
	"Io": ["Jupiter", 1821.6, 421700.0, 1.7691, 0.05], "Europa": ["Jupiter", 1560.8, 671100.0, 3.5512, 0.47],
	"Ganymede": ["Jupiter", 2634.1, 1070400.0, 7.1546, 0.2], "Callisto": ["Jupiter", 2410.3, 1882700.0, 16.689, 0.28],
	"Enceladus": ["Saturn", 252.1, 238020.0, 1.3702, 0.0], "Titan": ["Saturn", 2574.7, 1221870.0, 15.945, 0.35],
	"Rhea": ["Saturn", 763.8, 527108.0, 4.5182, 0.35], "Iapetus": ["Saturn", 734.5, 3560820.0, 79.3215, 15.47],
	"Titania": ["Uranus", 788.9, 435910.0, 8.706, 0.34], "Oberon": ["Uranus", 761.4, 583520.0, 13.463, 0.06],
	"Triton": ["Neptune", 1353.4, 354759.0, -5.8769, 23.0],
}
var manager: Node
var screen: Control
var viewport: SubViewport
var scene: Node3D
var camera: Camera3D
var bodies: Dictionary = {}
var records: Array
var selected := "Earth"
var info: Label
var clock: Label
var status: Label
var jd := 2461345.0
var days_per_second := 1.0
var yaw := 0.5
var pitch := 0.25
var distance := 18.0
var dragging := false
var active := false
var was_paused := false
var target_distance := 18.0
var orbit_altitude_km := 200.0
var orbit_root: Node3D
var labels_enabled := true
var orbits_enabled := true
var saved_audio_states: Array = []
var label_overlay: Control

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	records = JSON.parse_string(FileAccess.get_file_as_string("res://assets/planets/orbital_elements.json"))
	jd = clampf(Time.get_unix_time_from_system() / 86400.0 + 2440587.5, Ephemeris.MIN_JD, Ephemeris.MAX_JD)
	build_ui()
	build_system()
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func open() -> void:
	was_paused = manager.is_paused
	manager.is_paused = true
	get_tree().paused = true
	active = true
	screen.show()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if AudioManager.instance:
		saved_audio_states.clear()
		for child in AudioManager.instance.get_children():
			if child is AudioStreamPlayer:
				saved_audio_states.append([child, child.stream_paused])
				child.stream_paused = true
	select_body(selected)

func close() -> void:
	active = false
	dragging = false
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	manager.is_paused = was_paused
	get_tree().paused = was_paused
	for pair in saved_audio_states:
		if is_instance_valid(pair[0]): pair[0].stream_paused = pair[1]
	saved_audio_states.clear()

func panel(parent: Control, rect: Rect2) -> VBoxContainer:
	var box := PanelContainer.new()
	box.position = rect.position
	box.size = rect.size
	parent.add_child(box)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	box.add_child(vbox)
	return vbox

func button(parent: Node, text: String, action: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.pressed.connect(action)
	parent.add_child(node)
	return node

func build_ui() -> void:
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	preload("res://scripts/interface_style.gd").apply(screen)
	var background := ColorRect.new()
	background.color = Color(0.002, 0.005, 0.015)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.gui_input.connect(view_input)
	screen.add_child(container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	container.add_child(viewport)
	label_overlay = preload("res://scripts/solar_labels.gd").new()
	label_overlay.atlas = self
	label_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(label_overlay)
	var header := panel(screen, Rect2(18, 16, 1244, 56))
	header.get_parent().set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.get_parent().offset_left = 18
	header.get_parent().offset_right = -18
	header.get_parent().offset_top = 16
	header.get_parent().offset_bottom = 72
	var row := HBoxContainer.new()
	header.add_child(row)
	var title := Label.new()
	title.text = "SOLAR ATLAS / 01     •     Explore our neighborhood"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	button(row, "RETURN TO FLIGHT  [O / Esc]", close)
	var navigation := panel(screen, Rect2(18, 88, 172, 510))
	var caption := Label.new()
	caption.text = "DESTINATIONS"
	navigation.add_child(caption)
	for name in META:
		button(navigation, name, select_body.bind(name))
	button(navigation, "SYSTEM OVERVIEW", overview)
	var right_panel := PanelContainer.new()
	right_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right_panel.offset_left = -300
	right_panel.offset_right = -18
	right_panel.offset_top = 88
	right_panel.offset_bottom = 702
	screen.add_child(right_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(scroll)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 228
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(info)
	var moons := OptionButton.new()
	moons.add_item("Inspect a major moon…")
	for name in MOONS: moons.add_item(name)
	moons.item_selected.connect(func(index: int):
		if index > 0: select_body(moons.get_item_text(index)))
	right.add_child(moons)
	var orbit_caption := Label.new()
	orbit_caption.text = "ORBIT LAB / altitude above surface (km)"
	orbit_caption.add_theme_font_size_override("font_size", 12)
	right.add_child(orbit_caption)
	var altitude := SpinBox.new()
	altitude.min_value = 100
	altitude.max_value = 100000
	altitude.step = 50
	altitude.value = orbit_altitude_km
	altitude.value_changed.connect(func(value: float):
		orbit_altitude_km = value
		update_info())
	right.add_child(altitude)
	button(right, "Toggle orbit paths", func(): orbits_enabled = not orbits_enabled)
	button(right, "Toggle labels", func(): labels_enabled = not labels_enabled)
	var bottom := panel(screen, Rect2(210, 612, 750, 90))
	bottom.add_theme_constant_override("separation", 4)
	bottom.get_parent().set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.get_parent().offset_left = 210
	bottom.get_parent().offset_right = -320
	bottom.get_parent().offset_top = -174
	bottom.get_parent().offset_bottom = -18
	clock = Label.new()
	bottom.add_child(clock)
	var controls := HBoxContainer.new()
	bottom.add_child(controls)
	for speed in [0.0, 0.1, 1.0, 10.0]:
		button(controls, "Pause" if speed == 0 else "%.1f days/s" % speed, func(): days_per_second = speed)
	button(controls, "Now", func(): jd = clampf(Time.get_unix_time_from_system() / 86400.0 + 2440587.5, Ephemeris.MIN_JD, Ephemeris.MAX_JD))
	status = Label.new()
	status.text = "Drag to orbit • Wheel to zoom • Click a planet\nDistances / sizes compressed separately • JPL approximate orbits\nMaps: Solar System Scope / INOVE • CC BY 4.0"
	status.add_theme_font_size_override("font_size", 12)
	bottom.add_child(status)

func material(texture_name: String, kind: int = 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/planet_shell.gdshader") if kind >= 3 else preload("res://assets/planet_surface.gdshader")
	mat.set_shader_parameter("day_map", load("res://assets/planets/2k_%s.%s" % [texture_name, "png" if texture_name == "saturn_ring_alpha" else "jpg"]))
	mat.set_shader_parameter("kind", kind)
	if kind == 2: mat.set_shader_parameter("night_map", load("res://assets/planets/2k_earth_nightmap.jpg"))
	return mat

func sphere(parent: Node3D, radius: float, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 64
	ball.rings = 32
	mesh.mesh = ball
	mesh.material_override = mat
	parent.add_child(mesh)
	return mesh

func make_body(name: String, radius: float, mat: Material, tilt: float) -> void:
	var anchor := Node3D.new()
	anchor.name = name
	scene.add_child(anchor)
	var axis := Node3D.new()
	axis.rotation.z = deg_to_rad(tilt)
	anchor.add_child(axis)
	var globe := sphere(axis, radius, mat)
	var label := Label3D.new()
	label.text = name
	label.position.y = radius + 1.0
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.0008
	label.fixed_size = true
	label.no_depth_test = false
	anchor.add_child(label)
	bodies[name] = {"anchor": anchor, "axis": axis, "globe": globe, "radius": radius, "label": label}

func build_system() -> void:
	scene = Node3D.new()
	viewport.add_child(scene)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/planets/2k_stars_milky_way.jpg")
	sky.sky_material = panorama
	environment.sky = sky
	environment.background_energy_multiplier = 0.35
	env.environment = environment
	scene.add_child(env)
	var light := OmniLight3D.new()
	light.omni_range = 1200
	light.omni_attenuation = 0.0
	light.light_energy = 1.5
	scene.add_child(light)
	camera = Camera3D.new()
	camera.near = 0.03
	camera.far = 2500.0
	camera.fov = 48
	scene.add_child(camera)
	camera.current = true
	orbit_root = Node3D.new()
	orbit_root.name = "OrbitPaths"
	scene.add_child(orbit_root)
	for name in META:
		var radius := 12.0 if name == "Sun" else 1.5 + pow(META[name][0] / 6371.0, 0.4) * 2.0
		make_body(name, radius, material(TEXTURES[name], 1 if name == "Sun" else (2 if name == "Earth" else 0)), META[name][2])
		if name in ["Earth", "Venus", "Mars", "Uranus", "Neptune", "Sun"]:
			var mat := material(TEXTURES[name], 4)
			mat.set_shader_parameter("tint", Color(1.0, 0.45, 0.06) if name == "Sun" else (Color(0.6, 0.35, 0.15) if name in ["Venus", "Mars"] else Color(0.12, 0.4, 0.9)))
			sphere(bodies[name].axis, radius * 1.035, mat)
		if name == "Earth": bodies[name]["clouds"] = sphere(bodies[name].axis, radius * 1.012, material("earth_clouds", 3))
		if name == "Saturn": add_rings(bodies[name].axis, radius)
	for record in records:
		var points := PackedVector3Array()
		for i in 257: points.append(Ephemeris.display_position(Ephemeris.orbital_position(record.elements, i / 256.0 * TAU)))
		add_orbit(points)
	for name in MOONS:
		var data: Array = MOONS[name]
		var radius := maxf(0.22, pow(data[1] / 1737.4, 0.5) * 0.95)
		var mat: Material
		if name == "Moon": mat = material("moon")
		else:
			# Other moons use labeled illustrative mineral/ice surfaces, not lunar imagery.
			var rock := StandardMaterial3D.new()
			rock.albedo_color = Color(0.78, 0.68, 0.39) if name in ["Io", "Titan"] else Color(0.63, 0.66, 0.68)
			var noise := NoiseTexture2D.new()
			var generator := FastNoiseLite.new()
			generator.seed = int(name.hash() % 100000)
			generator.frequency = 0.04
			noise.noise = generator
			noise.width = 256
			noise.height = 128
			noise.seamless = true
			rock.albedo_texture = noise
			mat = rock
		make_body(name, radius, mat, 0.0)
	add_asteroids()
	select_body("Earth")

func add_orbit(points: PackedVector3Array) -> void:
	var line := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in points: mesh.surface_add_vertex(p)
	mesh.surface_end()
	line.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.09, 0.22, 0.28)
	line.material_override = mat
	orbit_root.add_child(line)

func add_rings(parent: Node3D, radius: float) -> void:
	var ring := MeshInstance3D.new()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 192:
		for pair in [[i, 0], [i+1, 0], [i, 1], [i+1, 0], [i+1, 1], [i, 1]]:
			var a: float = pair[0] / 192.0 * TAU
			var r: float = radius * (1.25 if pair[1] == 0 else 2.35)
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(float(pair[1]), pair[0] / 192.0))
			tool.add_vertex(Vector3(cos(a) * r, 0, sin(a) * r))
	ring.mesh = tool.commit()
	ring.material_override = material("saturn_ring_alpha", 5)
	parent.add_child(ring)

func add_asteroids() -> void:
	var instance := MultiMeshInstance3D.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	var rock := SphereMesh.new()
	rock.radius = 0.12
	rock.height = 0.24
	rock.radial_segments = 6
	rock.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.21, 0.19, 0.17)
	rock.material = mat
	multi.mesh = rock
	multi.instance_count = 1600
	var rng := RandomNumberGenerator.new()
	rng.seed = 6011
	for i in multi.instance_count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(2.15, 3.4)) * 80.0
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(cos(a) * r, rng.randf_range(-1.8, 1.8), sin(a) * r)))
	instance.multimesh = multi
	scene.add_child(instance)

func select_body(name: String) -> void:
	selected = name
	target_distance = bodies[name].radius * (5.5 if name == "Saturn" else 4.5)
	var sunward: Vector3 = -bodies[name].anchor.position
	for record in records:
		if record.name == name: sunward = -Ephemeris.position_au(record, jd)
	yaw = atan2(sunward.z, sunward.x) + 0.35 if sunward.length() > 0 else 0.5
	pitch = 0.2
	update_info()

func overview() -> void:
	selected = "Sun"
	target_distance = 1150.0
	pitch = 0.9
	update_info()

func update_info() -> void:
	if selected in META:
		var data: Array = META[selected]
		var speed := Ephemeris.circular_speed(data[1], data[0] + orbit_altitude_km)
		var period: float = TAU * (data[0] + orbit_altitude_km) / speed / 60.0
		info.text = "%s\n\n%s\n\nMean radius   %s km\nAxial tilt   %.2f°\nRotation   %.2f h\n\nIDEAL VACUUM ORBIT / %.0f km\nSpeed   %.2f km/s\nEscape speed   %.2f km/s\nPeriod   %.1f min" % [selected.to_upper(), data[4], str(data[0]), data[2], absf(data[3]), orbit_altitude_km, speed, speed * sqrt(2.0), period]
	else:
		var data: Array = MOONS[selected]
		info.text = "%s\n\nMajor moon of %s\n\nMean radius   %.1f km\nOrbital radius   %.0f km\nPeriod   %.3f days\n\n%s\n\nMoon distances enlarged. Circular paths are illustrative; other moon surfaces are procedural." % [selected.to_upper(), data[0], data[1], data[2], absf(data[3]), "Retrograde orbit" if data[3] < 0 else "Prograde orbit"]

func _process(delta: float) -> void:
	if not active: return
	jd = clampf(jd + delta * days_per_second, Ephemeris.MIN_JD, Ephemeris.MAX_JD)
	if jd >= Ephemeris.MAX_JD: days_per_second = 0.0
	for record in records:
		bodies[record.name].anchor.position = Ephemeris.display_position(Ephemeris.position_au(record, jd))
	for name in MOONS:
		var data: Array = MOONS[name]
		var parent: Dictionary = bodies[data[0]]
		var r: float = parent.radius * 2.8 + sqrt(data[2] / 100000.0) * 3.0
		var angle := fposmod((jd - Ephemeris.J2000) / data[3], 1.0) * TAU
		var relative := Vector3(cos(angle) * r, 0, -sin(angle) * r).rotated(Vector3.RIGHT, deg_to_rad(data[4]))
		if data[0] != "Earth": relative = relative.rotated(Vector3.BACK, deg_to_rad(META[data[0]][2]))
		bodies[name].anchor.position = parent.anchor.position + relative
	for name in META:
		# Obliquity above 90° already makes Venus/Uranus retrograde in the ecliptic.
		bodies[name].globe.rotation.y = fposmod((jd - Ephemeris.J2000) * 24.0 / absf(META[name][3]), 1.0) * TAU
		if bodies[name].has("clouds"): bodies[name].clouds.rotation.y = bodies[name].globe.rotation.y * 0.96
	var focus: Vector3 = bodies[selected].anchor.position
	distance = lerpf(distance, target_distance, 1.0 - exp(-delta * 7.0))
	camera.position = focus + Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * distance
	camera.look_at(focus)
	for name in bodies:
		var related: bool = name == selected or (name in MOONS and MOONS[name][0] == selected) or (selected in MOONS and MOONS[selected][0] == name)
		bodies[name].anchor.visible = distance > 150.0 or related
		bodies[name].label.visible = labels_enabled and distance <= 150.0 and name == selected
	orbit_root.visible = orbits_enabled and distance > 150.0
	label_overlay.queue_redraw()
	var date := Time.get_datetime_string_from_unix_time(int((jd - 2440587.5) * 86400.0)).substr(0, 10)
	var au := 0.0
	for record in records:
		if record.name == selected: au = Ephemeris.position_au(record, jd).length()
	clock.text = "%s    •    %.1f days/s    •    %s" % [date, days_per_second, "%.3f AU from Sun" % au if au > 0 else selected]

func view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if event.pressed: pick_body(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP: target_distance = maxf(bodies[selected].radius * 1.5, target_distance * 0.85)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: target_distance = minf(1500.0, target_distance / 0.85)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, -1.45, 1.45)

func pick_body(pixel: Vector2) -> void:
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var nearest := INF
	var found := ""
	for name in bodies:
		if not bodies[name].anchor.visible: continue
		var offset: Vector3 = origin - bodies[name].anchor.position
		var b := offset.dot(direction)
		var c: float = offset.length_squared() - pow(bodies[name].radius, 2)
		var disc := b * b - c
		if disc < 0: continue
		var hit := -b - sqrt(disc)
		if hit > 0 and hit < nearest:
			nearest = hit
			found = name
	if found != "": select_body(found)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: dragging = false
