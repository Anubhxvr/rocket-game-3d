extends Node3D
## Linear heliocentric distance map; marker sizes are deliberately enlarged for navigation.
const DISPLAY_SCALE := 100.0/SolarNavigator.AU
var model: OrbitalSession
var planets: Dictionary = {}
var markers: Dictionary = {}
var paths: MeshInstance3D
var preview: Dictionary = {}
var path_timer := 0.0
var arrival_marker: MeshInstance3D

func _ready() -> void:
	_label(_sphere(5,"res://assets/planets/2k_sun.jpg",Color.WHITE),"Sun")
	for name in ["Earth","Mars"]:
		planets[name] = _sphere(2.0,"res://assets/planets/2k_%s.jpg" % ("earth_daymap" if name == "Earth" else "mars"),Color.WHITE)
		_label(planets[name],name)
	arrival_marker = _sphere(1,"",Color(1,0.7,0.2))
	_label(arrival_marker,"Planned Mars arrival")
	arrival_marker.hide()
	paths = MeshInstance3D.new()
	add_child(paths)

func _label(parent: Node3D, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.position.y = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.0008
	label.fixed_size = true
	label.no_depth_test = true
	parent.add_child(label)

func _sphere(radius: float, texture: String, color: Color) -> MeshInstance3D:
	var body := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius; ball.height = radius*2
	body.mesh = ball
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if texture != "": material.albedo_texture = load(texture)
	else: material.no_depth_test = true
	body.material_override = material
	add_child(body)
	return body

static func display(state: OrbitalState) -> Vector3:
	return Vector3(state.x,state.z,-state.y)*DISPLAY_SCALE

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	for name in planets:
		var state: OrbitalState = model.navigator.state_at(name,model.epoch)
		planets[name].visible = state != null
		if state: planets[name].position = display(state)
	for id in model.craft:
		if not markers.has(id): markers[id] = _sphere(0.9,"",Color(0.2,0.9,1))
		var state := model.heliocentric(model.craft[id])
		markers[id].visible = state != null
		if state: markers[id].position = display(state)
	arrival_marker.visible = not preview.is_empty()
	if not preview.is_empty(): arrival_marker.position = display(preview.mars)
	path_timer -= dt
	if path_timer <= 0:
		path_timer = 2
		_build_paths()

func _line(mesh: ImmediateMesh, points: PackedVector3Array, color: Color) -> void:
	if points.size() < 2: return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,material)
	for point in points: mesh.surface_add_vertex(point)
	mesh.surface_end()

func _build_paths() -> void:
	var mesh := ImmediateMesh.new()
	for name in planets:
		var initial: OrbitalState = model.navigator.state_at(name,model.epoch)
		if not initial: continue
		var orbit := OrbitalMechanics.elements(initial,SolarNavigator.SUN_MU)
		var point := initial.copy()
		var points := PackedVector3Array()
		for i in 129:
			points.append(display(point))
			OrbitalMechanics.coast(point,orbit.period/128,SolarNavigator.SUN_MU)
		_line(mesh,points,Color(0.3,0.4,0.5))
	for ship: OrbitalCraft in model.craft.values():
		if ship.center != "Sun": continue
		var point := ship.state.copy()
		var orbit := OrbitalMechanics.elements(point,SolarNavigator.SUN_MU)
		var duration: float = minf(orbit.period,500*86400.0) if is_finite(orbit.period) else 300*86400.0
		var points := PackedVector3Array()
		for i in 129:
			points.append(display(point))
			OrbitalMechanics.coast(point,duration/128,SolarNavigator.SUN_MU)
		_line(mesh,points,Color(0.2,0.85,1))
	if not preview.is_empty():
		var earth: OrbitalState = preview.earth
		var point := OrbitalState.new([earth.x,earth.y,earth.z],Array(preview.solution.departure))
		var points := PackedVector3Array()
		for i in 129:
			points.append(display(point))
			OrbitalMechanics.coast(point,preview.duration/128,SolarNavigator.SUN_MU)
		_line(mesh,points,Color(1,0.7,0.2))
	paths.mesh = mesh
