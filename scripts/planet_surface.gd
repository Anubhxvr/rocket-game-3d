class_name PlanetSurface
extends CanvasLayer
## Independent local Jolt world; Earth recovery remains in the main World3D.
var campaign: EarthCampaign
var ship_id := 0
var frame := SurfaceFrame.new()
var viewport: SubViewport
var screen: Control
var region: Node3D
var terrain: LandingTerrain
var body: FlightController
var guide: Node
var camera: Camera3D
var readout: Label
var site: Dictionary = {}
var yaw := 0.7
var camera_distance := 160.0
var dragging := false
var ready_for_flight := false
func setup(owner_campaign: EarthCampaign, ship: OrbitalCraft, vehicle: FlightController, saved: Dictionary = {}) -> bool:
	campaign = owner_campaign
	ship_id = ship.id
	body = vehicle
	frame.body_radius = CelestialBodies.radius(ship.center)
	frame.rotation_rate = CelestialBodies.rotation(ship.center)
	frame.latitude = asin(ship.state.z/ship.state.radius())
	frame.longitude = atan2(ship.state.y,ship.state.x)-frame.rotation_rate*ship.state.epoch
	if not saved.is_empty():
		frame.latitude = saved.latitude
		frame.longitude = saved.longitude
	layer = 10
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	screen.add_child(container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280,720)
	viewport.own_world_3d = true
	container.add_child(viewport)
	region = Node3D.new()
	viewport.add_child(region)
	terrain = preload("res://scripts/landing_terrain.gd").new()
	region.add_child(terrain)
	terrain.build()
	var position := frame.position_at(ship.state,ship.state.epoch)
	var velocity := frame.velocity_at(ship.state,ship.state.epoch)
	var time := maxf(1,position.y/maxf(1,-velocity.y))
	if saved.is_empty():
		site = terrain.scan(Vector3(position.x+velocity.x*time,0,position.z+velocity.z*time))
	else:
		site = {"position":preload("res://scripts/campaign_save.gd").vector_from(saved.site),"variation":saved.variation,"clearance_radius":25.0,"samples":12}
		terrain.landing_target = site.position
	if site.is_empty():
		campaign.session.message = "Terrain scan found no reachable site with 25 m clearance. Descent cannot continue safely."
		return false
	_build_environment()
	body.reparent(region,false)
	body.central_body = ship.center
	body.global_basis = frame.basis_at(ship.state.epoch).transposed()*Basis(ship.orientation)
	body.global_position = position-body.global_basis*body.center_of_mass
	body.linear_velocity = velocity
	body.angular_velocity = frame.basis_at(ship.state.epoch).transposed()*ship.angular_velocity
	body.propellant_mass = ship.fuel
	body.max_propellant = ship.max_fuel
	body.max_thrust = ship.max_thrust
	body.mass = body.dry_mass+ship.fuel
	body.visible = true
	body.freeze = body.is_touchdown
	body.collision_layer = 2; body.collision_mask = 3
	body.set_physics_process(true)
	body.is_autopilot = true
	body.has_flown = true
	body.previous_velocity = velocity
	body.engine_cluster.enabled.assign(ship.engines)
	body.deploy_legs(true)
	guide = preload("res://scripts/recovery_guidance.gd").new()
	region.add_child(guide)
	guide.setup(body,site.position)
	guide.current_phase = guide.Phase.LANDING_BURN
	if not saved.is_empty():
		guide.current_phase = int(saved.guide_phase)
		guide.elapsed = saved.guide_elapsed
		guide.phase_timer = saved.guide_timer
	if ship.id not in campaign.session.external_ids: campaign.session.external_ids.append(ship.id)
	ship.navigation.phase = "SURFACE_ACTIVE"
	_build_hud()
	ready_for_flight = true
	campaign.session.message = "Terrain scan selected a reachable site / 25 m clear radius. Independent local landing physics active."
	return true
func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.38,0.23,0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72,0.55,0.42)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.55,0.34,0.23)
	env.fog_density = 0.00012
	world_environment.environment = env
	region.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9,0.5,0)
	sun.light_color = Color(1,0.88,0.73)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	region.add_child(sun)
	camera = Camera3D.new()
	camera.near = 0.2; camera.far = 20000
	region.add_child(camera)
	camera.current = true
	var marker := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 23; ring.outer_radius = 25
	marker.mesh = ring
	marker.position = site.position+Vector3.UP*0.2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.25,0.9,0.78)
	marker.material_override = mat
	region.add_child(marker)
func _build_hud() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(18,18)
	panel.custom_minimum_size = Vector2(340,200)
	screen.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	readout = Label.new()
	column.add_child(readout)
	_button(column,"Autopilot / manual [G]",func(): body.is_autopilot = not body.is_autopilot)
	_button(column,"Fleet / orbital view",hide_surface)
	for i in 6:
		var index: int = i
		_button(column,"Toggle engine %d" % (i+1),func(): body.engine_cluster.set_enabled(index,not body.engine_cluster.enabled[index]))
func _button(parent: Node, title: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
func hide_surface() -> void:
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	campaign.open_orbit_view(ship_id,false)
func show_surface() -> void:
	if campaign.manager.orbital_operations and campaign.manager.orbital_operations.active: campaign.manager.orbital_operations.close()
	screen.show()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
func _physics_process(_dt: float) -> void:
	if not ready_for_flight or not is_instance_valid(body) or campaign.manager.is_paused: return
	var ship: OrbitalCraft = campaign.session.craft.get(ship_id)
	if not ship: return
	var center := body.global_position+body.global_basis*body.center_of_mass
	ship.state = frame.to_inertial(center,body.linear_velocity,campaign.epoch)
	ship.state.epoch = campaign.epoch
	ship.fuel = body.propellant_mass
	ship.orientation = (frame.basis_at(campaign.epoch)*body.global_basis).get_rotation_quaternion()
	ship.autopilot = body.is_autopilot
	ship.throttle = body.current_throttle
	ship.engines.assign(body.engine_cluster.enabled)
	if body.recovery_result != "":
		ship.status = "LANDED" if body.is_touchdown else "COLLISION"
		campaign.session.message = "Mars surface / "+body.recovery_result
func _process(_dt: float) -> void:
	if not ready_for_flight or not is_instance_valid(body): return
	var target := body.global_position+Vector3.UP*22
	camera.position = target+Vector3(sin(yaw)*camera_distance,camera_distance*0.28,cos(yaw)*camera_distance)
	camera.look_at(target)
	readout.text = "MARS / TERRAIN LANDING\nAltitude %.0f m · speed %.1f m/s\nPropellant %.1f t · skin %.0f K\nSite clearance 25 m · variation %.2f m\n%s" % [body.ground_clearance,body.total_speed,body.propellant_mass/1000,body.surface_temperature,site.variation,body.recovery_result if body.recovery_result != "" else ("AUTOPILOT" if body.is_autopilot else "MANUAL")]
func _input(event: InputEvent) -> void:
	if not ready_for_flight or not screen.visible: return
	if event is InputEventKey and event.pressed:
		if event.physical_keycode == KEY_G: body.is_autopilot = not body.is_autopilot
		if event.physical_keycode == KEY_ESCAPE: hide_surface()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT: dragging = event.pressed
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: camera_distance = maxf(30,camera_distance*0.85)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: camera_distance = minf(1500,camera_distance/0.85)
	if event is InputEventMouseMotion and dragging: yaw -= event.relative.x*0.005
	if event is InputEventKey: get_viewport().set_input_as_handled()

func serialize() -> Dictionary:
	return {"id":ship_id,"latitude":frame.latitude,"longitude":frame.longitude,"site":preload("res://scripts/campaign_save.gd").vector_data(site.position),"variation":site.variation,"guide_phase":guide.current_phase,"guide_elapsed":guide.elapsed,"guide_timer":guide.phase_timer}
