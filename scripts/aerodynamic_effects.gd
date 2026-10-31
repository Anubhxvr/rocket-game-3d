extends Node3D
## Presentation driven by live SI telemetry. No forces or flight-state writes.
var body: RigidBody3D
var vapor: MeshInstance3D
var bow: MeshInstance3D
var intensity := 0.0
var nose_pressure_ratio := 1.0
var height := 50.0
var peak_confirmed := false
var peak_announced := false
var peak_dwell := 0.0

static func sample(pressure_pa: float, mach: float, density: float) -> Dictionary:
	var load_factor := smoothstep(5000.0, 40000.0, pressure_pa)
	var transonic := exp(-pow((mach - 1.0) / 0.24, 2.0))
	# A visual humidity assumption, not a humidity/condensation thermodynamics solver.
	var vapor_strength := load_factor * transonic * smoothstep(0.015, 0.15, density)
	var shock := smoothstep(1.0, 1.25, mach) * load_factor * smoothstep(0.001, 0.02, density)
	# Perfect-gas normal-shock pressure ratio, gamma=1.4; diagnostic only.
	var ratio := 1.0 + 7.0 / 6.0 * maxf(0.0, mach * mach - 1.0)
	return {"buffet": load_factor * (0.35 + 0.65 * transonic), "vapor": vapor_strength, "shock": shock, "pressure_ratio": ratio}

func _ready() -> void:
	body = get_parent()
	height = 120.0 if body.vehicle_name == "Stack" else (70.0 if body.vehicle_name == "Booster" else 50.0)
	vapor = shell("Condensation", false)
	var cone := CylinderMesh.new()
	cone.top_radius = 4.6
	cone.bottom_radius = 12.0
	cone.height = 13.0
	cone.radial_segments = 48
	cone.cap_top = false
	cone.cap_bottom = false
	vapor.mesh = cone
	vapor.position.y = height - 22.0
	bow = shell("NoseCompression", true)
	var dome := SphereMesh.new()
	dome.radius = 5.2
	dome.height = 10.4
	dome.is_hemisphere = true
	dome.radial_segments = 48
	dome.rings = 16
	bow.mesh = dome
	bow.scale = Vector3(1.0, 0.65, 1.0)
	bow.position.y = height + 0.2

func shell(label: String, compression: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/aerodynamic_shell.gdshader")
	mat.set_shader_parameter("compression", compression)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node

func _process(delta: float) -> void:
	var state := sample(body.dynamic_pressure, body.mach_number, preload("res://scripts/atmosphere.gd").get_density(body.altitude_asl))
	var nose_on := maxf(0.0, body.global_basis.y.dot(body.linear_velocity.normalized()))
	var gain := nose_on * nose_on if body.recovery_result == "" else 0.0
	intensity = lerpf(intensity, state.buffet * gain, 1.0 - exp(-delta * 8.0))
	nose_pressure_ratio = state.pressure_ratio
	for pair in [[vapor, state.vapor], [bow, state.shock]]:
		var mesh: MeshInstance3D = pair[0]
		var strength: float = pair[1] * gain
		mesh.visible = strength > 0.01
		mesh.material_override.set_shader_parameter("intensity", strength)
	# The Mach angle narrows as supersonic speed rises; compress the bow envelope.
	bow.scale.x = clampf(1.6 / maxf(body.mach_number, 1.0), 0.3, 1.0)
	bow.scale.z = bow.scale.x

func _physics_process(delta: float) -> void:
	# A peak is known only after Q falls; do not confuse Mach 1 with maximum Q.
	if peak_confirmed or body.recovery_result != "": return
	if body.vertical_speed > 0 and body.peak_dynamic_pressure > 10000 and body.dynamic_pressure < body.peak_dynamic_pressure * 0.92:
		peak_dwell += delta
		if peak_dwell >= 0.5: peak_confirmed = true
	else: peak_dwell = 0.0
