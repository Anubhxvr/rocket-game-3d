extends PanelContainer
## Engine isolation panel mirrors actual cluster state, including automatic throttle.
var manager: Node
var buttons: Array[Button] = []
var diagram: Control
var heading: Label
var state_label: Label
var last_cluster: EngineCluster

func _ready() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	heading = Label.new()
	box.add_child(heading)
	diagram = Control.new()
	diagram.custom_minimum_size = Vector2(236, 220)
	box.add_child(diagram)
	state_label = Label.new()
	state_label.add_theme_font_size_override("font_size", 12)
	box.add_child(state_label)

func _process(_delta: float) -> void:
	var vehicle = manager.selected_vehicle
	if not is_instance_valid(vehicle): return
	var cluster: EngineCluster = vehicle.engine_cluster
	if not is_instance_valid(cluster): return
	if last_cluster != cluster:
		for button in buttons: button.queue_free()
		buttons.clear()
		last_cluster = cluster
		for i in cluster.enabled.size():
			var button := Button.new()
			button.toggle_mode = true
			button.text = str(i + 1)
			button.add_theme_font_size_override("font_size", 10)
			button.add_theme_constant_override("outline_size", 0)
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.12,0.26,0.32)
			style.set_corner_radius_all(12)
			style.set_content_margin_all(0)
			button.add_theme_stylebox_override("normal", style)
			var on := style.duplicate() as StyleBoxFlat
			on.bg_color = Color(0.14,0.7,0.6)
			button.add_theme_stylebox_override("pressed", on)
			button.add_theme_stylebox_override("hover_pressed", on)
			button.position = Vector2(108,100) + Vector2(cluster.positions[i].x, cluster.positions[i].z) * 26.0
			button.size = Vector2(22,22)
			button.tooltip_text = "Engine %02d / click to isolate or enable. Changes thrust and propellant flow." % (i + 1)
			button.pressed.connect(_toggle.bind(i))
			diagram.add_child(button)
			buttons.append(button)
	var operating: bool = vehicle.current_throttle > 0.01 and vehicle.available_thrust() > 0
	heading.text = "%s / %d RAPTORS" % [vehicle.vehicle_name.to_upper(), cluster.enabled.size()]
	for i in buttons.size():
		buttons[i].set_pressed_no_signal(cluster.enabled[i])
		buttons[i].modulate = Color.WHITE if operating else Color(0.65,0.75,0.8)
		buttons[i].disabled = manager.view_only or vehicle.recovery_result != "" or vehicle.vehicle_name == "Booster"
	state_label.text = "%d enabled · %.0f%% throttle\nAvailable %.2f MN · %s" % [cluster.enabled.count(true), vehicle.current_throttle * 100, vehicle.available_thrust() / 1e6, "FIRING" if operating else "STANDBY"]

func _toggle(index: int) -> void:
	var vehicle = manager.selected_vehicle
	if not is_instance_valid(vehicle) or manager.view_only or manager.is_paused or vehicle.vehicle_name == "Booster": return
	vehicle.engine_cluster.set_enabled(index, not vehicle.engine_cluster.enabled[index])
