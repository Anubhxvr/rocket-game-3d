extends CanvasLayer
## Render adapter for the explicit, seeded LEO operations fixture.
const SCALE := 0.001
var manager: Node
var model: OrbitalSession
var external_simulation := false
var campaign_mode := false
var active := false
var screen: Control
var viewport: SubViewport
var scene: Node3D
var camera: Camera3D
var earth: MeshInstance3D
var cloud_layer: MeshInstance3D
var ships: Dictionary = {}
var hatch_pivots: Dictionary = {}
var readouts: Label
var heading: Label
var notice: Label
var controls: Label
var clock: Label
var autopilot_button: Button
var hatch_button: Button
var engine_buttons: Array[Button] = []
var view_only := false
var previous_paused := false
var previous_game_paused := false
var audio_pause: Array[bool] = []
var distance := 350.0
var yaw := 0.8
var pitch := 0.25
var dragging := false
var planet_view := false
var solar_map_mode := false
var solar_map: Node3D
var shown_center := ""
var sun_marker: MeshInstance3D
var path_mesh: MeshInstance3D
var path_timer := 0.0
var mars_panel: PanelContainer
var mars_details: Label
var mars_plan: Dictionary = {}
var departure_button: Button
var transfer_title: Label
var descent_button: Button
var navigation_card: PanelContainer
var navigation_title: Label
var navigation_text: Label
var navigation_caution: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 8
	if model == null:
		model = preload("res://scripts/orbital_session.gd").new()
		model.seed_earth_orbit()
	_build_screen()
	_build_scene()
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.process_mode = Node.PROCESS_MODE_DISABLED

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size",13)
	button.custom_minimum_size.y = 30
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07,0.17,0.22)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(5)
	button.add_theme_stylebox_override("normal",style)
	var selected := style.duplicate() as StyleBoxFlat
	selected.bg_color = Color(0.12,0.34,0.39)
	for state in ["pressed","hover_pressed","hover"]: button.add_theme_stylebox_override(state,selected)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _panel(rect: Rect2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = rect.position
	panel.size = rect.size
	screen.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	return box

func _build_screen() -> void:
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preload("res://scripts/interface_style.gd").apply(screen)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280,720)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(container)
	container.add_child(viewport)
	var header := _panel(Rect2(16,16,1248,66))
	clock = Label.new()
	clock.add_theme_font_size_override("font_size",18)
	header.add_child(clock)
	var brief := _panel(Rect2(330,96,600,150))
	navigation_card = brief.get_parent()
	navigation_title = Label.new(); navigation_title.add_theme_font_size_override("font_size",14)
	navigation_title.modulate = Color(0.45,0.9,1)
	brief.add_child(navigation_title)
	navigation_text = Label.new(); navigation_text.add_theme_font_size_override("font_size",14)
	brief.add_child(navigation_text)
	navigation_caution = Label.new(); navigation_caution.add_theme_font_size_override("font_size",13)
	navigation_caution.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	navigation_caution.custom_minimum_size.x = 570
	brief.add_child(navigation_caution)
	navigation_card.hide()
	var column := _panel(Rect2(16,96,292,520))
	heading = Label.new()
	heading.text = "EXPEDITION / EARTH ORBIT" if campaign_mode else "ORBITAL OPERATIONS\nSeeded LEO training fixture"
	heading.add_theme_font_size_override("font_size",18)
	column.add_child(heading)
	readouts = Label.new()
	readouts.add_theme_font_size_override("font_size",13)
	column.add_child(readouts)
	autopilot_button = _button(column,"PROXIMITY AUTOPILOT [G]",_toggle_autopilot)
	hatch_button = _button(column,"OPEN BELLY HATCHES [H]",_toggle_hatch)
	var engines := HBoxContainer.new()
	column.add_child(engines)
	for i in 6:
		var button := _button(engines,str(i+1),_toggle_engine.bind(i))
		button.toggle_mode = true
		button.tooltip_text = "Isolate / enable engine %d" % (i+1)
		engine_buttons.append(button)
	var ownership := HBoxContainer.new()
	column.add_child(ownership)
	_button(ownership,"View other craft",func(): _switch_ship(false))
	_button(ownership,"Take control",_take_control)
	var transfer := HBoxContainer.new()
	column.add_child(transfer)
	_button(transfer,"Receive fuel",func(): _set_transfer(1))
	_button(transfer,"Send fuel",func(): _set_transfer(-1))
	_button(transfer,"Stop",func(): model.transfer_rate = 0)
	_button(column,"UNDOCK",model.undock)
	var right := _panel(Rect2(950,96,314,330))
	controls = Label.new()
	controls.text = "ORBITAL CONTROLS\nW / S  throttle increase / decrease\nArrows  pitch / yaw · Q / E  roll\nI / K  forward / back RCS\nJ / L  left / right RCS\nU / O  up / down RCS\nSpace  engine toggle · X  cutoff\nH  hatches · G  rendezvous pilot\nDrag  camera · wheel  zoom\n\nCyan: actual orbit\nGold: target orbit (planet view)"
	controls.add_theme_font_size_override("font_size",14)
	right.add_child(controls)
	_button(right,"Chase / 200 m",func(): planet_view = false; solar_map_mode = false; distance = 200)
	_button(right,"Relative view",func(): planet_view = false; solar_map_mode = false; distance = maxf(300,model.relative_metrics().get("distance",200)*1.8))
	_button(right,"Planet / orbital trajectories",func(): planet_view = true; solar_map_mode = false; path_timer = 0)
	if campaign_mode:
		_button(right,"Solar transfer map",func(): solar_map_mode = true)
		_button(right,"Plan interplanetary transfer",_plan_mars_transfer)
		_button(right,"View Mars outpost / rover",func(): manager.campaign.open_outpost(model.selected_id))
		descent_button = _button(right,"Land / surface view",func():
			if not view_only: manager.campaign.begin_surface_descent())
	var bottom := _panel(Rect2(330,628,934,76))
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(notice)
	var actions := HBoxContainer.new()
	bottom.add_child(actions)
	for factor in [1,10,100,1000,10000,100000,1000000]:
		_button(actions,"%d×" % factor,func(): model.set_warp(factor))
	if not campaign_mode: _button(actions,"Reset seeded LEO",_reset)
	_button(actions,"Return [Esc]",close)

func _plan_mars_transfer() -> void:
	var ship := model.active()
	var orbit := OrbitalMechanics.elements(ship.state,model.craft_mu(ship))
	if ship.center not in ["Earth","Mars"] or orbit.periapsis < model.craft_radius(ship)+140000 or orbit.eccentricity > 0.02:
		model.message = "Reach a near-circular planetary orbit above 140 km before planning a transfer."
		return
	if mars_panel == null:
		var column := _panel(Rect2(330,96,600,490))
		mars_panel = column.get_parent()
		var surface := mars_panel.get_theme_stylebox("panel","PanelContainer").duplicate() as StyleBoxFlat
		surface.bg_color.a = 1
		mars_panel.add_theme_stylebox_override("panel",surface)
		transfer_title = Label.new()
		transfer_title.add_theme_font_size_override("font_size",20)
		column.add_child(transfer_title)
		mars_details = Label.new()
		mars_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mars_details.custom_minimum_size = Vector2(570,340)
		column.add_child(mars_details)
		departure_button = _button(column,"Begin guided departure",_begin_mars_departure)
		_button(column,"Close",func(): mars_panel.hide())
	var destination := "Mars" if ship.center == "Earth" else "Earth"
	transfer_title.text = "%s → %s / TRANSFER" % [ship.center.to_upper(),destination.to_upper()]
	var plan := InterplanetaryGuidance.plan_transfer(model,ship,destination)
	mars_plan = plan
	departure_button.disabled = view_only or plan.is_empty() or ship.docked_to != 0 or ship.fuel < plan.get("guided_fuel",INF)
	if plan.is_empty():
		mars_details.text = "No transfer window was found within the supported planetary dates."
	else:
		solar_map.preview = plan
		solar_map.path_timer = 0
		var needed: float = maxf(0,plan.guided_fuel-ship.fuel)
		mars_details.text = "Approximate departure window: in %.0f days\nTransit to destination: %.0f days\n\nPlanetary escape burn: %.0f m/s\nPowered arrival orbit capture: %.0f m/s\n\nIdeal propellant needed: %.1f t\nGuided budget with orbit geometry: %.1f t\nCurrent propellant: %.1f t\nAdditional refueling: %.1f t\n\nEstimate includes a 100 t landing reserve and powered orbit capture. Allow additional fuel for steering and flight losses. Guided budget includes parking-orbit alignment and at least 12%% maneuver margin." % [plan.wait_days,plan.duration/86400,plan.injection_dv,plan.capture_dv,plan.required_fuel/1000,plan.guided_fuel/1000,ship.fuel/1000,needed/1000]
	if destination == "Earth": mars_details.text = mars_details.text.replace("100 t","50 t")
	mars_panel.show()
	mars_panel.move_to_front()

func _begin_mars_departure() -> void:
	if view_only: return
	var error := InterplanetaryGuidance.start(model,model.active(),mars_plan)
	model.message = error if error != "" else "Interplanetary navigation armed / coast to alignment, then finite escape burn."
	if error == "": mars_panel.hide()

func _sphere(radius: float, material: Material) -> MeshInstance3D:
	var globe := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius*2
	mesh.radial_segments = 128
	mesh.rings = 64
	globe.mesh = mesh
	globe.material_override = material
	scene.add_child(globe)
	return globe

func _build_scene() -> void:
	scene = Node3D.new()
	viewport.add_child(scene)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_SKY
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.35,0.45,0.65)
	environment.environment.ambient_light_energy = 0.3
	var sky := Sky.new()
	var stars := PanoramaSkyMaterial.new()
	stars.panorama = preload("res://assets/planets/2k_stars_milky_way.jpg")
	sky.sky_material = stars
	environment.environment.sky = sky
	environment.environment.background_energy_multiplier = 0.4
	scene.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30,-40,0)
	sun.light_energy = 1.6
	scene.add_child(sun)
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://assets/planets/2k_earth_daymap.jpg")
	material.roughness = 0.85
	earth = _sphere(model.planet_radius*SCALE,material)
	var clouds := ShaderMaterial.new()
	clouds.shader = preload("res://assets/orbit_clouds.gdshader")
	clouds.set_shader_parameter("clouds",preload("res://assets/planets/2k_earth_clouds.jpg"))
	cloud_layer = _sphere((model.planet_radius+10000)*SCALE,clouds)
	camera = Camera3D.new()
	camera.current = true
	camera.near = 0.01
	camera.far = 18000
	camera.fov = 55
	scene.add_child(camera)
	solar_map = preload("res://scripts/solar_flight_map.gd").new()
	solar_map.model = model
	scene.add_child(solar_map)
	solar_map.hide()
	sun_marker = _sphere(1,material.duplicate())
	var sun_material := StandardMaterial3D.new()
	sun_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_material.albedo_texture = preload("res://assets/planets/2k_sun.jpg")
	sun_marker.material_override = sun_material
	for id in model.craft: _add_ship(id)
	path_mesh = MeshInstance3D.new()
	path_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(path_mesh)

func _add_ship(id: int) -> void:
	var body: FlightController = preload("res://scenes/ship.tscn").instantiate()
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_physics_process(false)
	scene.add_child(body)
	body.scale = Vector3.ONE*SCALE
	ships[id] = body
	_add_hatches(body,id)

func _add_hatches(body: Node3D, id: int) -> void:
	var hinges: Array[Node3D] = []
	for side in [-1,1]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side*1.1,25,4.5)
		body.add_child(hinge)
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1,2.8,0.12)
		panel.mesh = box
		panel.position.x = -side*0.55
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color(0.18,0.22,0.26)
		metal.metallic = 0.7
		panel.material_override = metal
		hinge.add_child(panel)
		hinges.append(hinge)
	hatch_pivots[id] = hinges
	var port := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.6
	ring.outer_radius = 0.9
	port.mesh = ring
	port.position = Vector3(0,25,4.5)
	port.rotation.x = PI/2
	var magnet := StandardMaterial3D.new()
	magnet.albedo_color = Color(0.1,0.8,0.75)
	magnet.emission_enabled = true
	magnet.emission = Color(0.05,0.4,0.35)
	port.material_override = magnet
	body.add_child(port)

func open() -> void:
	if active: return
	previous_paused = get_tree().paused
	previous_game_paused = manager.is_paused
	if not external_simulation:
		get_tree().paused = true
		manager.is_paused = true
	active = true
	viewport.process_mode = Node.PROCESS_MODE_INHERIT
	screen.show()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	audio_pause.clear()
	if AudioManager.instance:
		for player in [AudioManager.instance.player_engine,AudioManager.instance.player_aero]:
			audio_pause.append(player.stream_paused)
			player.stream_paused = true

func close() -> void:
	if not active: return
	active = false
	screen.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.process_mode = Node.PROCESS_MODE_DISABLED
	if not external_simulation: model.ship_clear_inputs()
	model.warp = 1
	if not external_simulation:
		get_tree().paused = previous_paused
		manager.is_paused = previous_game_paused
	if AudioManager.instance and audio_pause.size() == 2:
		AudioManager.instance.player_engine.stream_paused = audio_pause[0]
		AudioManager.instance.player_aero.stream_paused = audio_pause[1]
	if campaign_mode and manager.campaign: manager.campaign.on_orbit_view_closed()

func _reset() -> void:
	model.seed_earth_orbit()
	view_only = false
	path_timer = 0

func _switch_ship(take_control: bool) -> void:
	model.active().rotation_input = Vector3.ZERO
	model.active().translation_input = Vector3.ZERO
	var ids: Array = model.craft.keys()
	if ids.size() < 2: return
	model.selected_id = ids[(ids.find(model.selected_id)+1)%ids.size()]
	for id in ids:
		if id != model.selected_id:
			model.target_id = id
			break
	view_only = not take_control
	_sync_campaign_selection()
	path_timer = 0

func _sync_campaign_selection() -> void:
	if not campaign_mode: return
	var body = manager.fleet.vehicles.get(model.selected_id)
	if is_instance_valid(body):
		manager.selected_vehicle = body
		manager.hud_controller.active_vehicle = body
		manager.view_only = view_only

func _take_control() -> void:
	view_only = false
	_sync_campaign_selection()

func _toggle_autopilot() -> void:
	if view_only or model.active().status != "FLYING" or not model.link.is_empty(): return
	if model.active().navigation.get("phase") in ["MARS_ORBIT","EARTH_ORBIT"] and model.target() and model.target().center == model.active().center:
		model.active().navigation.clear()
		model.active().autopilot = false
	if model.selected_id not in model.external_ids and model.active().navigation.is_empty():
		if not model.target():
			model.message = "Select another spacecraft before enabling rendezvous guidance."
			return
		model.active().target_id = model.target_id
	model.warp = 1
	model.active().autopilot = not model.active().autopilot
	model.active().maneuver.clear()
	model.active().docking_approach = false

func _toggle_hatch() -> void:
	if view_only or model.active().status != "FLYING" or not model.link.is_empty(): return
	model.active().hatch_target = not model.active().hatch_target
	if model.active().hatch_target and model.target() and model.relative_metrics().distance < 100: model.target().hatch_target = true

func _set_transfer(direction: int) -> void:
	if view_only or model.link.is_empty():
		model.message = "Take control of a docked craft before transferring fuel."
		return
	model.transfer_rate = direction*1000 if model.active().id == model.link.a else -direction*1000

func _toggle_engine(index: int) -> void:
	if view_only or model.active().status != "FLYING" or not model.link.is_empty(): return
	model.active().engines[index] = not model.active().engines[index]

func _input(event: InputEvent) -> void:
	if not active: return
	if mars_panel and mars_panel.visible:
		if event is InputEventKey:
			if event.pressed and event.physical_keycode == KEY_ESCAPE: mars_panel.hide()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				if mars_panel and mars_panel.visible: mars_panel.hide()
				else: close()
			KEY_G: _toggle_autopilot()
			KEY_H: _toggle_hatch()
			KEY_X:
				if not view_only: model.active().throttle_target = 0
			KEY_SPACE:
				if not view_only: model.active().throttle_target = 0 if model.active().throttle_target > 0 else 0.5
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not active: return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT: dragging = event.pressed
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: distance = maxf(30,distance*0.8)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: distance = minf(5000,distance*1.25)
	if event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x*0.005
		pitch = clampf(pitch+event.relative.y*0.005,-1.4,1.4)

func _key(key: Key) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0

func _physics_process(delta: float) -> void:
	if not active or manager.is_paused or not model.active(): return
	var ship := model.active()
	if mars_panel and mars_panel.visible:
		ship.rotation_input = Vector3.ZERO
		ship.translation_input = Vector3.ZERO
		return
	if not view_only and ship.status == "FLYING" and not ship.autopilot and model.link.is_empty():
		var throttle_input := _key(KEY_W)-_key(KEY_S)
		ship.throttle_target = clampf(ship.throttle_target+throttle_input*delta*0.25,0,1)
		ship.rotation_input = Vector3(_key(KEY_DOWN)-_key(KEY_UP),_key(KEY_RIGHT)-_key(KEY_LEFT),_key(KEY_E)-_key(KEY_Q))
		ship.translation_input = Vector3(_key(KEY_L)-_key(KEY_J),_key(KEY_U)-_key(KEY_O),_key(KEY_I)-_key(KEY_K))
	if not external_simulation: model.tick(delta)

func _process(delta: float) -> void:
	if not active: return
	if not model.active(): close(); return
	for id in ships.keys():
		if not model.craft.has(id):
			ships[id].queue_free(); ships.erase(id); hatch_pivots.erase(id)
	var ship := model.active()
	var origin := ship.state
	_update_planet(ship)
	earth.rotation = Vector3(0,0,fposmod(CelestialBodies.rotation(ship.center)*model.epoch,TAU))
	cloud_layer.rotation = earth.rotation
	if descent_button: descent_button.visible = ship.center in ["Earth","Mars"]
	for id in model.craft:
		if not ships.has(id): _add_ship(id)
	for id in ships:
		var record: OrbitalCraft = model.craft[id]
		var body: FlightController = ships[id]
		body.quaternion = record.orientation
		var relative := record.state.relative_position(origin) if record.center == ship.center else model.heliocentric(record).relative_position(model.heliocentric(ship))
		body.position = relative*SCALE-Basis(record.orientation).y*25*SCALE
		body.visible = not solar_map_mode
		body.central_body = record.center
		body.current_throttle = record.throttle
		if campaign_mode and manager.fleet.vehicles.has(id):
			var canonical: FlightController = manager.fleet.vehicles[id]
			body.surface_temperature = canonical.surface_temperature
			body.char_fraction = canonical.char_fraction
			body.plasma_intensity = canonical.plasma_intensity
		body.propellant_mass = record.fuel
		body.altitude_asl = record.state.radius()-model.craft_radius(record)
		body.rcs_activity = record.rcs_activity
		for i in 6:
			if body.engine_cluster.enabled[i] != record.engines[i]: body.engine_cluster.set_enabled(i,record.engines[i])
		for i in 2: hatch_pivots[id][i].rotation.y = record.hatch*(1.5 if i == 0 else -1.5)
	earth.position = Vector3(-origin.x,-origin.y,-origin.z)*SCALE
	cloud_layer.position = earth.position
	cloud_layer.rotation.y = model.epoch/86400*TAU*0.96
	solar_map.visible = solar_map_mode
	earth.visible = ship.center != "Sun" and not solar_map_mode
	cloud_layer.visible = ship.center == "Earth" and not solar_map_mode
	sun_marker.visible = not solar_map_mode and not planet_view
	var absolute := model.heliocentric(ship)
	if absolute:
		sun_marker.position = -Vector3(absolute.x,absolute.y,absolute.z).normalized()*10000
		sun_marker.scale = Vector3.ONE*CelestialBodies.radius("Sun")/absolute.radius()*10000
	if solar_map_mode:
		camera.near = 0.1
		camera.far = 2000
		camera.fov = 55
		camera.position = Vector3(0,310,470)
		camera.look_at(Vector3.ZERO,Vector3.UP)
	elif planet_view and ship.center != "Sun":
		camera.near = 100
		camera.far = 150000
		camera.fov = 10
		camera.position = earth.position+Vector3(0,0,100000)
		camera.look_at(earth.position,Vector3.UP)
	else:
		camera.near = 0.01
		camera.far = 18000
		camera.fov = 55
		camera.position = Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance*SCALE
		camera.look_at(Vector3.ZERO,Vector3.UP)
	var elements := OrbitalMechanics.elements(origin,model.craft_mu(ship))
	if campaign_mode: heading.text = "EXPEDITION / "+("SOLAR FLIGHT" if ship.center == "Sun" else ship.center.to_upper()+" ORBIT")
	var metrics := model.relative_metrics()
	clock.text = "ORBITAL OPERATIONS / SEEDED 200 km LEO     T+%.1f s     %d×     %s / %s" % [model.epoch,model.warp,ship.name.to_upper(),"VIEW ONLY" if view_only else "CONTROL"]
	if campaign_mode: clock.text = "%s EXPEDITION     T+%.1f s     %d×     %s / %s" % [ship.center.to_upper(),model.epoch,model.warp,ship.name.to_upper(),"VIEW ONLY" if view_only else "CONTROL"]
	if metrics.is_empty(): metrics = {"distance":0,"port_distance":0,"velocity":0,"closing":0}
	readouts.text = "Altitude %.2f km\nVelocity %.1f m/s\nPeriapsis %.1f km / apoapsis %s\nPropellant %.1f t · throttle %.0f%%\n\nTARGET / %s\nRange %.1f m · ports %.2f m\nRelative %.2f m/s · closing %+.2f\nHatches %.0f%% · %s" % [(origin.radius()-model.craft_radius(ship))/1000,origin.speed(),(elements.periapsis-model.craft_radius(ship))/1000,"%.1f km" % ((elements.apoapsis-model.craft_radius(ship))/1000) if is_finite(elements.apoapsis) else "escape",ship.fuel/1000,ship.throttle*100,(model.target().name if model.target() else "No target selected"),metrics.distance,metrics.port_distance,metrics.velocity,metrics.closing,ship.hatch*100,"DOCKED" if ship.docked_to else "FREE"]
	if not model.target():
		readouts.text = readouts.text.get_slice("\n\nTARGET",0)+"\n\nDocking target: none\nLaunch another spacecraft to refuel."
		if ship.center == "Mars": readouts.text = readouts.text.replace("Launch another spacecraft to refuel.","Deliver a tanker to Mars orbit\nfor additional return propellant.")
	notice.text = model.message
	for i in 6:
		engine_buttons[i].set_pressed_no_signal(ship.engines[i])
		engine_buttons[i].disabled = view_only or ship.status != "FLYING" or ship.docked_to != 0
	autopilot_button.text = ("ASCENT GUIDANCE / %s [G]" if ship.id in model.external_ids else "PROXIMITY PILOT / %s [G]") % ("ON" if ship.autopilot else "OFF")
	if not ship.maneuver.is_empty():
		autopilot_button.text = "AUTO / "+str(ship.maneuver.phase).replace("_"," ")
		if str(ship.maneuver.phase).ends_with("COAST"):
			notice.text = "RENDEZVOUS / Next alignment in %.0f s. Coast time warp is available." % maxf(0,RendezvousGuidance.remaining(ship,model.epoch)-90)
	if not ship.navigation.is_empty():
		autopilot_button.text = ("AUTO / " if ship.autopilot else "GUIDE / ")+str(ship.navigation.phase).replace("_"," ")
		if str(ship.navigation.phase).ends_with("COAST"):
			notice.text = "%s NAVIGATION / Next maneuver in %.1f hours. Coast warp depends on fleet safety locks." % [str(ship.navigation.destination).to_upper(),maxf(0,(float(ship.navigation.deadline)-model.epoch)/3600)]
	if ship.center == "Sun": readouts.text = "Sun distance %.3f AU\nHeliocentric velocity %.2f km/s\nPropellant %.1f t\nThrottle %.0f%%" % [origin.radius()/SolarNavigator.AU,origin.speed()/1000,ship.fuel/1000,ship.throttle*100]
	if not ship.navigation.is_empty() and not ship.autopilot:
		var direction := ship.navigation_direction
		if direction.length_squared() > 0.1:
			var local := Basis(ship.orientation).inverse()*direction
			readouts.text += "\n\nBURN GUIDANCE / manual\nPitch %+.1f° · yaw %+.1f°\nRecommended throttle %.0f%%" % [rad_to_deg(atan2(local.z,local.y)),rad_to_deg(atan2(local.x,local.y)),ship.navigation_throttle*100]
	var brief := preload("res://scripts/navigation_brief.gd").describe(ship,model.epoch)
	navigation_card.visible = not brief.is_empty() and not (mars_panel and mars_panel.visible)
	if navigation_card.visible:
		navigation_title.text = brief.objective+"  /  "+brief.mode
		navigation_text.text = brief.phase+"\n"+brief.next+("\n"+brief.margin if brief.margin != "" else "")
		navigation_caution.text = brief.caution
		navigation_caution.visible = brief.caution != ""
		navigation_caution.modulate = Color(1,0.35,0.3) if brief.critical else Color(1,0.74,0.3)
	path_mesh.visible = planet_view and not solar_map_mode and ship.center != "Sun"
	path_timer -= delta
	if path_mesh.visible and path_timer <= 0:
		path_timer = 1
		_draw_paths()

func _update_planet(ship: OrbitalCraft) -> void:
	if shown_center == ship.center: return
	shown_center = ship.center
	var radius := model.craft_radius(ship)*SCALE
	earth.mesh = PlanetGlobe.build(radius)
	cloud_layer.mesh = PlanetGlobe.build(radius+10)
	if ship.center != "Sun":
		(earth.material_override as StandardMaterial3D).albedo_texture = load("res://assets/planets/2k_%s.jpg" % ("mars" if ship.center == "Mars" else "earth_daymap"))

func _draw_paths() -> void:
	var mesh := ImmediateMesh.new()
	for id in model.craft:
		var ship: OrbitalCraft = model.craft[id]
		if ship.center != model.active().center: continue
		var elements := OrbitalMechanics.elements(ship.state,model.craft_mu(ship))
		if not is_finite(elements.period): continue
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.2,0.85,1) if id == model.selected_id else Color(1,0.7,0.2)
		mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,mat)
		var point := ship.state.copy()
		for i in 129:
			mesh.surface_add_vertex(point.relative_position(model.active().state)*SCALE)
			OrbitalMechanics.coast(point,elements.period/128,model.craft_mu(ship))
		mesh.surface_end()
	path_mesh.mesh = mesh
