extends PanelContainer
var manager: Node
var list: ItemList
var details: Label
var view_button: Button
var control_button: Button
var delete_button: Button
var ids: Array[int] = []
var selected_id := 0

func _ready() -> void:
	var surface := get_theme_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	surface.bg_color.a = 1
	add_theme_stylebox_override("panel",surface)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var title := Label.new()
	title.text = "WORLD FLEET"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	list = ItemList.new()
	list.custom_minimum_size = Vector2(500,220)
	list.item_selected.connect(_select)
	box.add_child(list)
	details = Label.new()
	details.custom_minimum_size.y = 50
	box.add_child(details)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	view_button = _button(actions, "View only", func(): _view(false))
	control_button = _button(actions, "Take control", func(): _view(true))
	delete_button = _button(actions, "Delete landed / crashed", _delete)
	_button(box, "Close", close)
	visibility_changed.connect(func():
		if visible and is_instance_valid(list): refresh())

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func refresh() -> void:
	list.clear()
	ids.clear()
	for id in manager.fleet.vehicles:
		var body = manager.fleet.vehicles[id]
		if not is_instance_valid(body) or body.is_queued_for_deletion(): continue
		ids.append(id)
		list.add_item("#%03d  %s  /  %s" % [id, body.vehicle_name, body.recovery_result if body.recovery_result != "" else ("AUTOMATIC" if body.is_autopilot else "MANUAL")])
	if not ids.is_empty():
		list.select(0)
		_select(0)
	else:
		selected_id = 0
		details.text = "No vehicles in this world."
		for button in [view_button, control_button, delete_button]: button.disabled = true

func _select(index: int) -> void:
	if index < 0 or index >= ids.size(): return
	selected_id = ids[index]
	var body = manager.fleet.vehicles[selected_id]
	details.text = "Altitude %.1f km · speed %.1f m/s · propellant %.1f t\nViewing a craft does not grant flight control." % [body.altitude_asl / 1000, body.total_speed, body.propellant_mass / 1000]
	view_button.disabled = false
	control_button.disabled = body.recovery_result != "" or body.vehicle_name == "Booster"
	var owns_outpost: bool = manager.campaign != null and manager.campaign.surface_regions.values().any(func(surface): return surface.ship_id == selected_id)
	delete_button.text = "Delete craft + outposts" if owns_outpost else "Delete landed vehicle"
	var terminal_orbit: bool = manager.campaign != null and manager.campaign.session.craft.has(selected_id) and manager.campaign.session.craft[selected_id].status in ["COLLISION","OUTSIDE ENVELOPE"]
	delete_button.disabled = body.recovery_result == "" and not terminal_orbit or body == manager.current_stack
	if terminal_orbit: delete_button.text = "Delete destroyed vehicle"

func _view(take_control: bool) -> void:
	if manager.select_fleet_vehicle(selected_id, take_control): close()

func _delete() -> void:
	if manager.delete_fleet_vehicle(selected_id): refresh()

func open() -> void:
	if not manager.is_game_active: return
	if not manager.is_paused: manager.toggle_pause()
	manager.menu_controller.show_pause(false)
	show()
	move_to_front()
	refresh()

func close() -> void:
	hide()
	if manager.is_paused: manager.toggle_pause()
