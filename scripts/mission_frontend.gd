extends Control
## Front-end composition; simulation and launch sequencing stay in GameManager.
var menu: Control
var manager: Node
var settings: PlayerSettings
var settings_panel: PanelContainer
var world_panel: PanelContainer
var world_name: LineEdit
var flight_mode: OptionButton
var mission_mode: OptionButton
var status: Label
var localized: Array[Dictionary] = []
var fps_option: OptionButton
var language_option: OptionButton
var modal_shade: ColorRect
var fleet_panel: PanelContainer

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings = preload("res://scripts/player_settings.gd").new()
	settings.load_from()
	_build_title()
	modal_shade = ColorRect.new()
	modal_shade.color = Color(0,0.015,0.025,0.65)
	modal_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(modal_shade)
	modal_shade.hide()
	_build_world()
	_build_settings()
	fleet_panel = preload("res://scripts/fleet_panel.gd").new()
	fleet_panel.manager = manager
	menu.add_child(fleet_panel)
	fleet_panel.position = Vector2(360,120)
	fleet_panel.size = Vector2(560,440)
	fleet_panel.hide()
	settings.apply(manager)
	_translate()
	var options: VBoxContainer = menu.get_node("PauseMenu/Panel/VBox")
	for child in options.get_children():
		if child.name not in ["Title", "BtnResume", "BtnRestart", "BtnControls"]: child.hide()
	var config_button := _button(options, "Settings", "Inställningar", show_settings)
	config_button.name = "Settings"
	menu.get_node("PauseMenu/Panel/VBox/BtnRestart").text = "New launch / clear current fleet"
	_button(options, "New launch / keep existing vehicles", "Ny start / behåll farkoster", func(): manager.restart_mission(true))
	_button(options, "Fleet / view and manage vehicles", "Flotta / hantera farkoster", fleet_panel.open)
	_button(options, "Orbital flight view", "Orbitalvy", manager.open_campaign_orbit)
	var pause_panel: PanelContainer = menu.get_node("PauseMenu/Panel")
	pause_panel.offset_top = -300
	pause_panel.offset_bottom = 300
	_button(options, "Save world", "Spara värld", func():
		if manager.save_world() == OK: manager.hud_controller.show_notification("World saved."))
	_button(options, "Return to menu", "Till huvudmenyn", manager.return_to_menu)
	var result_options: VBoxContainer = menu.get_node("ResultsScreen/Panel/VBox")
	_button(result_options, "New launch / keep existing vehicles", "Ny start / behåll farkoster", func(): manager.restart_mission(true))
	_button(result_options, "Return to menu", "Till huvudmenyn", manager.return_to_menu)

func _process(_delta: float) -> void:
	modal_shade.visible = settings_panel.visible or world_panel.visible or fleet_panel.visible

func _panel(parent: Node, rect: Rect2) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var surface := menu.theme.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	surface.bg_color.a = 1.0
	panel.add_theme_stylebox_override("panel", surface)
	panel.position = rect.position
	panel.size = rect.size
	return panel

func _box(parent: Node) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	return box

func _label(parent: Node, english: String, swedish: String, font_size: int = 16) -> Label:
	var label := Label.new()
	label.text = english
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	localized.append({"node": label, "en": english, "sv": swedish})
	return label

func _button(parent: Node, english: String, swedish: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = english
	button.custom_minimum_size.y = 38
	button.pressed.connect(action)
	parent.add_child(button)
	localized.append({"node": button, "en": english, "sv": swedish})
	return button

func _build_title() -> void:
	menu.get_node("TitleScreen/Panel").hide()
	var title := menu.get_node("TitleScreen")
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.015,0.035,0.055,0.98), Color(0.015,0.035,0.055,0.78), Color(0.015,0.035,0.055,0)])
	gradient.offsets = PackedFloat32Array([0, 0.48, 1])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0,0)
	texture.fill_to = Vector2(1,0)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.add_child(shade)
	title.move_child(shade, 0)
	var card := _panel(title, Rect2(48, 70, 470, 570))
	card.name = "MissionHome"
	var box := _box(card)
	_label(box, "C O A S T A L   /   F L I G H T", "C O A S T A L   /   F L I G H T", 15).modulate = Color(0.35,0.8,0.9)
	_label(box, "Your next\ngiant leap.", "Ditt nästa\nstora språng.", 44)
	_label(box, "Launch. Separate. Bring them home.", "Starta. Separera. Landa säkert.", 18)
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	box.add_child(gap)
	_button(box, "START GAME", "STARTA SPEL", show_world_setup)
	_button(box, "SETTINGS", "INSTÄLLNINGAR", show_settings)
	_button(box, "SOLAR ATLAS", "SOLSYSTEMSATLAS", manager.toggle_solar_atlas)
	_button(box, "CONTROLS", "KONTROLLER", func(): menu.show_controls(true))
	_button(box, "ORBITAL OPERATIONS / SEEDED LEO", "ORBITALTRÄNING / LEO", manager.open_orbital_operations)
	_button(box, "REENTRY LAB", "ÅTERINTRÄDESLABB", manager.start_thermal_test)
	_label(box, "EARTH / COASTAL LAUNCH COMPLEX\n135 km suborbital flight · independent stage recovery", "JORDEN / KUSTNÄRA UPPSKJUTNINGSBAS\n135 km suborbital flygning · separat steglandning", 13).modulate = Color(0.6,0.72,0.8)

func _build_world() -> void:
	world_panel = _panel(menu, Rect2(335, 40, 610, 640))
	world_panel.name = "WorldSetup"
	var box := _box(world_panel)
	box.add_theme_constant_override("separation",8)
	_label(box, "CREATE A WORLD", "SKAPA EN VÄRLD", 28)
	_label(box, "World name", "Världsnamn")
	world_name = LineEdit.new()
	world_name.max_length = 48
	world_name.text = "Coastal Expedition"
	box.add_child(world_name)
	_label(box, "Solar system", "Solsystem")
	var system := OptionButton.new()
	system.add_item("Sol / default")
	box.add_child(system)
	_label(box, "Mission", "Uppdrag")
	mission_mode = OptionButton.new()
	mission_mode.add_item("Coastal recovery / suborbital")
	mission_mode.add_item("Earth orbit expedition / 200 km LEO")
	box.add_child(mission_mode)
	_label(box, "Flight control", "Flygkontroll")
	flight_mode = OptionButton.new()
	flight_mode.add_item("Automatic launch and recovery")
	flight_mode.add_item("Manual ship / automatic booster recovery")
	box.add_child(flight_mode)
	_label(box, "Enter the space center first. Start the countdown when ready.", "Besök basen först. Starta nedräkningen när du är redo.", 13)
	status = _label(box, "", "", 13)
	_button(box, "ENTER SPACE CENTER", "TILL UPPSKJUTNINGSBASEN", _enter_world)
	_button(box, "RESUME SAVED WORLD WITH THIS NAME", "FORTSÄTT SPARAD VÄRLD MED DETTA NAMN", func():
		if manager.load_world(world_name.text.strip_edges()): world_panel.hide()
		else: status.text = "No valid saved world found with that name.")
	_button(box, "Back", "Tillbaka", func(): world_panel.hide())
	world_panel.hide()

func show_world_setup() -> void:
	if not manager.launch_prepared: return
	world_panel.show()
	world_panel.move_to_front()
	world_name.grab_focus()

func _enter_world() -> void:
	var clean := world_name.text.strip_edges()
	if clean.is_empty():
		status.text = "Enter a world name." if settings.values.language == 0 else "Ange ett världsnamn."
		return
	if FileAccess.file_exists(manager.fleet.world_path(clean)):
		status.text = "A world with this name exists. Resume it or choose a new name."
		return
	world_panel.hide()
	manager.enter_space_center(clean, flight_mode.selected == 1, mission_mode.selected == 1)

func _build_settings() -> void:
	settings_panel = _panel(menu, Rect2(360, 38, 560, 644))
	settings_panel.name = "Settings"
	var box := _box(settings_panel)
	box.add_theme_constant_override("separation", 8)
	_label(box, "SETTINGS", "INSTÄLLNINGAR", 28)
	for entry in [["Master volume", "Huvudvolym", "master"], ["Engine volume", "Motorvolym", "engines"], ["Effects volume", "Effektvolym", "effects"], ["Announcer volume", "Röstvolym", "voice"]]:
		var row := HBoxContainer.new()
		box.add_child(row)
		_label(row, entry[0], entry[1], 14).custom_minimum_size.x = 180
		var slider := HSlider.new()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.max_value = 1
		slider.step = 0.01
		slider.value = settings.values[entry[2]]
		slider.value_changed.connect(func(value: float): _change(entry[2], value))
		row.add_child(slider)
	_label(box, "Graphics", "Grafik", 14)
	var graphics := OptionButton.new()
	graphics.add_item("Economy / no shadows")
	graphics.add_item("Balanced / shadows + 2× MSAA")
	graphics.select(settings.values.graphics)
	graphics.item_selected.connect(func(index: int): _change("graphics", index))
	box.add_child(graphics)
	_label(box, "Frame limit", "Bildfrekvensgräns", 14)
	fps_option = OptionButton.new()
	for value in [30,60,120,0]: fps_option.add_item("%d FPS" % value if value else "Unlimited")
	fps_option.select([30,60,120,0].find(settings.values.fps))
	fps_option.item_selected.connect(func(index: int): _change("fps", [30,60,120,0][index]))
	box.add_child(fps_option)
	for entry in [["Camera shake", "Kameraskakning", "shake"], ["Mute audio", "Tysta ljud", "mute"], ["Flight announcer", "Flyguppläsare", "announcer"]]:
		var check := CheckBox.new()
		check.text = entry[0]
		localized.append({"node": check, "en": entry[0], "sv": entry[1]})
		check.button_pressed = settings.values[entry[2]]
		check.toggled.connect(func(value: bool): _change(entry[2], value))
		box.add_child(check)
	_label(box, "Menu language / Menyspråk", "Menu language / Menyspråk", 14)
	language_option = OptionButton.new()
	language_option.add_item("English")
	language_option.add_item("Svenska / menus")
	language_option.select(settings.values.language)
	language_option.item_selected.connect(func(index: int): _change("language", index))
	box.add_child(language_option)
	_button(box, "Done", "Klar", func(): settings_panel.hide())
	settings_panel.hide()

func show_settings() -> void:
	settings_panel.show()
	settings_panel.move_to_front()

func _change(key: String, value: Variant) -> void:
	settings.values[key] = value
	settings.apply(manager)
	var error := settings.save_to()
	if error != OK: manager.hud_controller.show_notification("Could not save settings: %s" % error_string(error))
	_translate()

func _translate() -> void:
	for entry in localized: entry.node.text = entry.en if settings.values.language == 0 else entry.sv

func close_top_panel() -> bool:
	if fleet_panel.visible:
		fleet_panel.close()
		return true
	if settings_panel.visible:
		settings_panel.hide()
		return true
	if world_panel.visible:
		world_panel.hide()
		return true
	return false

func has_modal() -> bool:
	return settings_panel.visible or world_panel.visible or fleet_panel.visible or menu.get_node("ControlsPanel").visible
