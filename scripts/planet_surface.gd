class_name PlanetSurface
extends CanvasLayer
## Independent local Jolt world; Earth recovery remains in the main World3D.
var campaign: EarthCampaign
var ship_id := 0
var site_id := 0
var frame := SurfaceFrame.new()
var viewport: SubViewport
var screen: Control
var region: Node3D
var terrain: LandingTerrain
var body: FlightController
var guide: Node
var camera: Camera3D
var sun_light: DirectionalLight3D
var environment_node: WorldEnvironment
var readout: Label
var pilot_button: Button
var launch_button: Button
var rover_button: Button
var plant_button: Button
var refuel_button: Button
var rover_view_button: Button
var panel_button: Button
var engine_buttons: Array[Button] = []
var scan_panel: PanelContainer
var scan_viewport: SubViewport
var scan_camera: Camera3D
var site: Dictionary = {}
var yaw := 0.7
var camera_distance := 160.0
var dragging := false
var ready_for_flight := false
var cargo: CargoDeployment
var driving_rover := false
var ground_ship_present := true
var departing_render := false
var launch_pending := false
var anchor_transform := Transform3D.IDENTITY
var world_body := "Mars"
var plant := preload("res://scripts/surface_propellant_plant.gd").new()
func setup(owner_campaign: EarthCampaign, ship: OrbitalCraft, vehicle: FlightController, saved: Dictionary = {}) -> bool:
	campaign = owner_campaign
	ship_id = ship.id
	body = vehicle
	world_body = saved.get("body_name",ship.center)
	frame.body_radius = CelestialBodies.radius(world_body)
	frame.rotation_rate = CelestialBodies.rotation(world_body)
	frame.latitude = asin(ship.state.z/ship.state.radius())
	frame.longitude = atan2(ship.state.y,ship.state.x)-frame.rotation_rate*ship.state.epoch
	ground_ship_present = saved.get("ground_ship",true)
	departing_render = saved.get("departing_render",false)
	launch_pending = saved.get("launch_pending",false)
	if not saved.is_empty():
		frame.latitude = saved.latitude
		frame.longitude = saved.longitude
	layer = 10
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	preload("res://scripts/interface_style.gd").apply(screen)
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
	terrain.world_body = world_body
	terrain.surface_frame = frame
	terrain.scan_epoch = ship.state.epoch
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
	anchor_transform = Transform3D(frame.basis_at(ship.state.epoch).transposed()*Basis(ship.orientation),position-(frame.basis_at(ship.state.epoch).transposed()*Basis(ship.orientation))*body.center_of_mass)
	if saved.has("anchor_position"):
		anchor_transform = Transform3D(Basis(preload("res://scripts/campaign_save.gd").quaternion_from(saved.anchor_orientation)),preload("res://scripts/campaign_save.gd").vector_from(saved.anchor_position))
	if ground_ship_present:
		body.reparent(region,false)
		body.central_body = ship.center
		body.global_basis = frame.basis_at(ship.state.epoch).transposed()*Basis(ship.orientation)
		body.global_position = position-body.global_basis*body.center_of_mass
		body.linear_velocity = Vector3.ZERO if body.is_touchdown else velocity
		body.angular_velocity = Vector3.ZERO if body.is_touchdown else frame.basis_at(ship.state.epoch).transposed()*ship.angular_velocity
		body.propellant_mass = ship.fuel
		body.max_propellant = ship.max_fuel
		body.max_thrust = ship.max_thrust
		body.mass = body.dry_mass+ship.fuel
		body.visible = true
		body.freeze = body.is_touchdown
		body.collision_layer = 2; body.collision_mask = 3
		body.set_physics_process(true)
		body.is_autopilot = ship.autopilot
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
	else:
		guide = preload("res://scripts/recovery_guidance.gd").new()
		region.add_child(guide)
		guide.set_physics_process(false)
		if departing_render:
			body.reparent(region,false)
			campaign._proxy(body)
	cargo = preload("res://scripts/cargo_deployment.gd").new()
	region.add_child(cargo)
	cargo.setup(self,saved.get("cargo",{}))
	plant.restore(saved.get("plant",{}))
	if plant.deployed: _build_plant_visuals()
	_build_hud()
	ready_for_flight = true
	campaign.session.message = "Terrain scan selected a reachable site / 25 m clear radius. Independent local landing physics active."
	return true
func _build_environment() -> void:
	environment_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.38,0.23,0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72,0.55,0.42)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.55,0.34,0.23)
	env.fog_density = 0.00012
	if world_body == "Earth":
		env.background_color = Color(0.25,0.45,0.67)
		env.fog_light_color = Color(0.48,0.62,0.72)
	environment_node.environment = env
	region.add_child(environment_node)
	sun_light = DirectionalLight3D.new()
	sun_light.rotation = Vector3(-0.9,0.5,0)
	sun_light.light_color = Color(1,0.88,0.73)
	sun_light.light_energy = 1.2
	sun_light.shadow_enabled = true
	region.add_child(sun_light)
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
	pilot_button = _button(column,"Autopilot / manual [G]",_toggle_pilot)
	rover_button = _button(column,"Deploy rover / unfold ramp",func():
		if cargo.begin(): yaw = atan2(body.global_basis.z.x,body.global_basis.z.z)+0.6)
	rover_view_button = _button(column,"View / drive rover",func():
		if cargo.ground_rover(): driving_rover = not driving_rover)
	panel_button = _button(column,"Rover solar panels",func(): cargo.rover.panels_deployed = not cargo.rover.panels_deployed)
	plant_button = _button(column,"Deploy solar fuel plant (18 t kit)",_deploy_plant)
	refuel_button = _button(column,"Transfer produced propellant to ship",func():
		if not ground_ship_present: return
		var amount: float = plant.refuel(body)
		campaign.session.craft[ship_id].fuel = body.propellant_mass
		campaign.session.message = "Surface tank transferred %.1f t propellant." % (amount/1000))
	launch_button = _button(column,"Take off to Mars orbit",begin_ascent)
	_button(column,"Fleet / orbital view",hide_surface)
	var engines := HBoxContainer.new(); column.add_child(engines)
	for i in 6:
		var index: int = i
		engine_buttons.append(_button(engines,"E%d" % (i+1),func(): _toggle_engine(index)))
	_build_scanner()
func _button(parent: Node, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 30
	button.add_theme_font_size_override("font_size",13)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
func hide_surface() -> void:
	driving_rover = false
	cargo.rover.throttle_input = 0; cargo.rover.steering_input = 0
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	campaign.open_orbit_view(ship_id,false)
func show_surface() -> void:
	if campaign.manager.orbital_operations and campaign.manager.orbital_operations.active: campaign.manager.orbital_operations.close()
	screen.show()
	if not ground_ship_present and not departing_render: driving_rover = cargo.has_rover
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if ground_ship_present or departing_render:
		campaign.manager.selected_vehicle = body
		campaign.manager.view_only = false
		campaign.manager.hud_controller.active_vehicle = body
func _physics_process(_dt: float) -> void:
	if not ready_for_flight or not is_instance_valid(body) or campaign.manager.is_paused: return
	if cargo.ground_rover(): cargo.rover.warp_locked = campaign.session.warp > 1
	var ship: OrbitalCraft = campaign.session.craft.get(ship_id)
	if not ship: return
	if launch_pending and cargo.stage == cargo.Stage.RETRACTED: _finalize_launch()
	if screen.visible:
		if driving_rover:
			cargo.rover.throttle_input = _key(KEY_W)-_key(KEY_S)
			cargo.rover.steering_input = _key(KEY_A)-_key(KEY_D)
		elif departing_render and not ship.autopilot:
			ship.throttle_target = clampf(ship.throttle_target+(_key(KEY_W)-_key(KEY_S))*_dt*0.25,0,1)
			ship.rotation_input = Vector3(_key(KEY_DOWN)-_key(KEY_UP),_key(KEY_RIGHT)-_key(KEY_LEFT),_key(KEY_E)-_key(KEY_Q))
		elif ground_ship_present and not body.is_autopilot and not body.is_touchdown:
			body.cmd_pitch = _key(KEY_DOWN)-_key(KEY_UP)
			body.cmd_yaw = _key(KEY_RIGHT)-_key(KEY_LEFT)
			body.cmd_roll = _key(KEY_E)-_key(KEY_Q)
			body.target_throttle = clampf(body.target_throttle+(_key(KEY_W)-_key(KEY_S))*_dt*0.25,0,1)
			body.engine_ignited = body.target_throttle > 0
	else:
		cargo.rover.throttle_input = 0; cargo.rover.steering_input = 0
	if not ground_ship_present: return
	var center := body.global_position+body.global_basis*body.center_of_mass
	ship.state = frame.to_inertial(center,Vector3.ZERO if body.is_touchdown else body.linear_velocity,campaign.epoch)
	ship.state.epoch = campaign.epoch
	ship.fuel = body.propellant_mass
	ship.dry_mass = body.dry_mass
	ship.orientation = (frame.basis_at(campaign.epoch)*body.global_basis).get_rotation_quaternion()
	ship.autopilot = body.is_autopilot
	ship.throttle = body.current_throttle
	ship.engines.assign(body.engine_cluster.enabled)
	if body.recovery_result != "":
		var result := "LANDED" if body.is_touchdown else "COLLISION"
		if ship.status != result: campaign.session.message = world_body+" surface / "+body.recovery_result
		ship.status = result
func _process(_dt: float) -> void:
	if not ready_for_flight or not is_instance_valid(body) or not screen.visible: return
	_update_sun()
	scan_panel.visible = ground_ship_present and not body.is_touchdown
	scan_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if scan_panel.visible else SubViewport.UPDATE_DISABLED
	pilot_button.visible = ground_ship_present or departing_render
	launch_button.visible = ground_ship_present and world_body == "Mars"
	launch_button.disabled = not body.is_touchdown or launch_pending
	rover_button.disabled = not ground_ship_present or not body.is_touchdown or not body.rover_payload_available or cargo.stage != cargo.Stage.STOWED
	rover_view_button.disabled = not cargo.has_rover or not cargo.ground_rover()
	panel_button.disabled = rover_view_button.disabled
	plant_button.disabled = world_body != "Mars" or not ground_ship_present or not body.is_touchdown or not body.plant_payload_available or plant.deployed or not cargo.ground_rover()
	refuel_button.disabled = not ground_ship_present or not body.is_touchdown or plant.propellant <= 0 or body.propellant_mass >= body.max_propellant
	for i in engine_buttons.size():
		engine_buttons[i].visible = ground_ship_present or departing_render
		engine_buttons[i].text = "E%d %s" % [i+1,"●" if body.engine_cluster.enabled[i] else "○"]
	var target: Vector3 = cargo.rover.global_position+Vector3.UP if driving_rover else (body.global_position+Vector3.UP*22 if ground_ship_present or departing_render else site.position+Vector3.UP*22)
	var distance := 12.0 if driving_rover else camera_distance
	if cargo.transition_active():
		target = cargo.rover.global_position+Vector3.UP*1.5
		distance = 45
	camera.position = target+Vector3(sin(yaw)*distance,distance*0.28,cos(yaw)*distance)
	camera.look_at(target)
	readout.text = world_body.to_upper()+" / TERRAIN LANDING\nAltitude %.0f m · speed %.1f m/s\nPropellant %.1f t · skin %.0f K\nSite clearance 25 m · variation %.2f m\n%s" % [body.ground_clearance,body.total_speed,body.propellant_mass/1000,body.surface_temperature,site.variation,body.recovery_result if body.recovery_result != "" else ("AUTOPILOT" if body.is_autopilot else "MANUAL")]
	if not ground_ship_present and not departing_render:
		readout.text = world_body.to_upper()+" OUTPOST\nRover and solar fuel plant\nSpacecraft continues independently.\nCargo: "+cargo.Stage.keys()[cargo.stage]
	if driving_rover:
		readout.text = world_body.to_upper()+" / ROVER\nW / S drive · A / D steer\nSpeed %.1f m/s · battery %.0f%%\nSolar panels %s · contacts %d / 6" % [cargo.rover.linear_velocity.length(),cargo.rover.battery/800000, "DEPLOYED" if cargo.rover.panels_deployed else "FOLDED",cargo.rover.contact_count]
	else:
		readout.text += "\nW / S throttle · arrows steer · Q / E roll\nCargo: "+(cargo.Stage.keys()[cargo.stage] if cargo.has_rover else "BAY EMPTY / rover deployed on Mars")
	if plant.deployed:
		readout.text += "\n\nSOLAR FUEL PLANT\nBuffer %.1f t · produced %.1f t\nIce remaining %.0f t · output %.0f kg/day" % [plant.propellant/1000,plant.produced/1000,plant.water_remaining/1000,plant.output_rate*86400]
func _input(event: InputEvent) -> void:
	if not ready_for_flight or not screen.visible: return
	if event is InputEventKey and event.pressed:
		if event.physical_keycode == KEY_G: _toggle_pilot()
		if event.physical_keycode == KEY_ESCAPE: hide_surface()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT: dragging = event.pressed
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: camera_distance = maxf(30,camera_distance*0.85)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: camera_distance = minf(1500,camera_distance/0.85)
	if event is InputEventMouseMotion and dragging: yaw -= event.relative.x*0.005
	if event is InputEventKey: get_viewport().set_input_as_handled()
func _key(key: Key) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0

func serialize() -> Dictionary:
	if ground_ship_present: anchor_transform = body.global_transform
	return {"site_id":site_id,"body_name":world_body,"ground_ship":ground_ship_present,"departing_render":departing_render,"launch_pending":launch_pending,"anchor_position":preload("res://scripts/campaign_save.gd").vector_data(anchor_transform.origin),"anchor_orientation":preload("res://scripts/campaign_save.gd").quaternion_data(anchor_transform.basis.get_rotation_quaternion()),"plant":plant.serialize(),"cargo":cargo.serialize(),"id":ship_id,"latitude":frame.latitude,"longitude":frame.longitude,"site":preload("res://scripts/campaign_save.gd").vector_data(site.position),"variation":site.variation,"guide_phase":guide.current_phase,"guide_elapsed":guide.elapsed,"guide_timer":guide.phase_timer}

func advance_resources(dt: float, epoch: float) -> void:
	if not ready_for_flight: return
	plant.tick(dt,epoch,frame,campaign.session.navigator)
	if ground_ship_present and body.is_touchdown and dt > 0.1: body.cool_in_vacuum(dt)
	if cargo.ground_rover():
		var solar := SurfacePropellantPlant.generated_joules(dt,epoch,frame,campaign.session.navigator,1500,world_body) if cargo.rover.panels_deployed else 0.0
		cargo.rover.battery = clampf(cargo.rover.battery+solar-100*dt,0,80000000)
		cargo.rover.solar_watts = solar/maxf(1e-9,dt)

func _deploy_plant() -> void:
	if world_body != "Mars" or plant.deployed or not body.plant_payload_available or not ground_ship_present or not body.is_touchdown or not cargo.ground_rover(): return
	plant.deployed = true
	body.plant_payload_available = false
	body.dry_mass -= SurfacePropellantPlant.KIT_MASS
	campaign.session.craft[ship_id].dry_mass = body.dry_mass
	_build_plant_visuals()
	campaign.session.message = "Solar ISRU deployed / finite ice, atmospheric CO2 and solar energy feed the surface tank."

func _build_plant_visuals() -> void:
	var base := body.global_position if ground_ship_present else anchor_transform.origin
	var field := MultiMeshInstance3D.new()
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	var panel := BoxMesh.new(); panel.size = Vector3(10,0.12,5)
	instances.mesh = panel; instances.instance_count = 400
	field.multimesh = instances
	var material := StandardMaterial3D.new(); material.albedo_color = Color(0.035,0.085,0.17); material.metallic = 0.45; material.roughness = 0.35
	field.material_override = material
	region.add_child(field)
	for z in 20:
		for x in 20:
			var p := base+Vector3(80+x*12,0,80+z*7)
			p.y = terrain.surface_height(p.x,p.z)+2
			instances.set_instance_transform(z*20+x,Transform3D(Basis.IDENTITY,p))
	var housing := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(4,4,8)
	housing.mesh = box
	var metal := StandardMaterial3D.new(); metal.albedo_color = Color(0.63,0.65,0.63); metal.metallic = 0.5
	housing.material_override = metal
	housing.position = base+Vector3(28,0,10)
	housing.position.y = terrain.surface_height(housing.position.x,housing.position.z)+2
	region.add_child(housing)

func _toggle_pilot() -> void:
	if not ground_ship_present and not departing_render: return
	if ground_ship_present: body.is_autopilot = not body.is_autopilot
	else: campaign.session.craft[ship_id].autopilot = not campaign.session.craft[ship_id].autopilot

func begin_ascent() -> void:
	if not ground_ship_present or not body.is_touchdown or cargo.transition_active(): return
	if body.propellant_mass < 500000:
		campaign.session.message = "Produce and transfer at least 500 t propellant before Mars ascent."
		return
	if cargo.ground_rover() and not cargo.rover.parked:
		campaign.session.message = "Park the rover before retracting the delivery ramp."
		return
	launch_pending = true
	if cargo.stage == cargo.Stage.DEPLOYED:
		cargo.stage = cargo.Stage.RETRACTING; cargo.elapsed = 0
	else: _finalize_launch()

func _finalize_launch() -> void:
	var ship: OrbitalCraft = campaign.session.craft[ship_id]
	ship.fuel = body.propellant_mass; ship.dry_mass = body.dry_mass
	var automatic := body.is_autopilot
	var error := PlanetAscent.start(ship)
	launch_pending = false
	if error != "": campaign.session.message = error; return
	ship.autopilot = automatic
	anchor_transform = body.global_transform
	ground_ship_present = false; departing_render = true
	cargo.prepare_launch()
	guide.set_physics_process(false)
	body.recovery_result = ""; body.is_touchdown = false; body.contact_time = 0
	campaign._proxy(body)
	campaign.session.external_ids.erase(ship_id)
	campaign.session.warp = 1
	body.visible = true

func render_ascent(ship: OrbitalCraft) -> void:
	body.global_basis = frame.basis_at(campaign.epoch).transposed()*Basis(ship.orientation)
	body.global_position = frame.position_at(ship.state,campaign.epoch)-body.global_basis*body.center_of_mass
	body.visible = true
	if ship.state.radius()-frame.body_radius > 2500:
		departing_render = false
		body.reparent(campaign.manager.world_node,false)
		body.visible = false
		hide_surface()

func _toggle_engine(index: int) -> void:
	if ground_ship_present: body.engine_cluster.set_enabled(index,not body.engine_cluster.enabled[index])
	elif departing_render:
		var ship: OrbitalCraft = campaign.session.craft[ship_id]
		ship.engines[index] = not ship.engines[index]

func _update_sun() -> void:
	var planet: OrbitalState = campaign.session.navigator.state_at(world_body,campaign.epoch)
	if not planet: return
	var inertial := Vector3(-planet.x,-planet.y,-planet.z).normalized()
	var direction := frame.basis_at(campaign.epoch).transposed()*inertial
	sun_light.look_at(-direction,Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP)
	var daylight := clampf(direction.y*3+0.3,0,1)
	sun_light.light_energy = 1.2 if direction.y > -0.02 else 0.0
	var env := environment_node.environment
	env.ambient_light_energy = lerpf(0.08,0.45,daylight)
	var sky := Color(0.25,0.45,0.67) if world_body == "Earth" else Color(0.38,0.23,0.16)
	env.background_color = Color(0.015,0.018,0.025).lerp(sky,daylight)
	env.fog_light_color = Color(0.025,0.03,0.04).lerp(Color(0.48,0.62,0.72) if world_body == "Earth" else Color(0.55,0.34,0.23),daylight)

func _build_scanner() -> void:
	scan_panel = PanelContainer.new(); scan_panel.position = Vector2(930,18); scan_panel.custom_minimum_size = Vector2(330,240); screen.add_child(scan_panel)
	var column := VBoxContainer.new(); scan_panel.add_child(column)
	var title := Label.new(); title.text = "TERRAIN CAMERA / SITE ACQUIRED"; title.add_theme_font_size_override("font_size",14); column.add_child(title)
	var container := SubViewportContainer.new(); container.custom_minimum_size = Vector2(306,170); container.stretch = true; column.add_child(container)
	scan_viewport = SubViewport.new(); scan_viewport.size = Vector2i(306,170); scan_viewport.world_3d = region.get_world_3d(); container.add_child(scan_viewport)
	scan_camera = Camera3D.new(); scan_camera.projection = Camera3D.PROJECTION_ORTHOGONAL; scan_camera.size = 180; scan_camera.far = 4000
	scan_viewport.add_child(scan_camera); scan_camera.position = site.position+Vector3.UP*1500; scan_camera.look_at(site.position,Vector3.FORWARD); scan_camera.current = true
	var report := Label.new(); report.text = "25 m clear radius / slope < 5°\nSurface roughness %.2f m" % site.variation; report.add_theme_font_size_override("font_size",13); column.add_child(report)
