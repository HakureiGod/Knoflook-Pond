class_name CharacterCreator
extends Control
## Choose your character: a type (human, garlic folk or an animal) and two colours, with a turning
## 3D preview. Opens by itself the first time (when the player has no character yet) and from the
## Character button. "Done" asks the authority to apply it (request_appearance).

## The screen opened or closed (GameWorld pauses walking and fishing while it is open).
signal open_changed(is_open: bool)

const PREVIEW_SIZE := Vector2i(300, 380)
const SWATCH_SIZE := Vector2(34.0, 34.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")

var _appearance := Appearance.new()
var _first_time := false
var _preview_root: Node3D
var _model: CharacterModel
var _species_buttons: Dictionary = {}
var _body_swatches: Array[Button] = []
var _accent_swatches: Array[Button] = []
var _title: Label
var _sway_time := 0.0
var _cancel: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


func _process(delta: float) -> void:
	if visible and _model != null:
		# Sway gently around the front, so the face is mostly in view.
		_sway_time += delta
		_model.rotation.y = PI + sin(_sway_time * 0.9) * 0.75


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _first_time and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Opens with the player's current character, or a suggested one the first time.
func open(current: Appearance) -> void:
	var options := ContentDB.character_options()
	_first_time = current == null
	_appearance = current.duplicate_appearance() if options.is_valid(current) else options.suggested(options.species[0].id)
	_title.text = "Create your character" if _first_time else "Your character"
	_cancel.visible = not _first_time  # the first time, a character has to be chosen
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


func _done() -> void:
	GameSession.authority.request_appearance(_appearance)
	close()


func _pick_species(id: StringName) -> void:
	_appearance = ContentDB.character_options().suggested(id)  # with colours that suit it
	_refresh()


func _pick_body(index: int) -> void:
	_appearance.body = index
	_refresh()


func _pick_accent(index: int) -> void:
	_appearance.accent = index
	_refresh()


func _refresh() -> void:
	for id: StringName in _species_buttons:
		(_species_buttons[id] as Button).button_pressed = id == _appearance.species
	for i: int in _body_swatches.size():
		_body_swatches[i].button_pressed = i == _appearance.body
	for i: int in _accent_swatches.size():
		_accent_swatches[i].button_pressed = i == _appearance.accent
	if _model != null:
		_model.queue_free()
	_model = CharacterModel.create(_appearance)
	_model.rotation.y = PI + sin(_sway_time * 0.9) * 0.75
	_preview_root.add_child(_model)


func _build() -> void:
	var options := ContentDB.character_options()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color("9fd8ff")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(18)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	panel.add_child(row)
	row.add_child(_build_preview())

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size = Vector2(440, 0)
	row.add_child(column)
	_title = _label("Your character", 28)
	column.add_child(_title)
	column.add_child(_label("Type", 18))
	var species_grid := GridContainer.new()
	species_grid.columns = 4
	species_grid.add_theme_constant_override("h_separation", 6)
	species_grid.add_theme_constant_override("v_separation", 6)
	column.add_child(species_grid)
	for entry: Dictionary in options.species:
		var button := Button.new()
		button.text = entry.name
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(104, 40)
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(_pick_species.bind(entry.id))
		species_grid.add_child(button)
		_species_buttons[entry.id] = button
	column.add_child(_label("Main colour", 18))
	column.add_child(_swatches(options.body_colors, _body_swatches, _pick_body))
	column.add_child(_label("Second colour", 18))
	column.add_child(_swatches(options.accent_colors, _accent_swatches, _pick_accent))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	_cancel = _button("Cancel", close)
	buttons.add_child(_cancel)
	buttons.add_child(_button("Done", _done))


## A little stage of its own (separate 3D world) with a light, a camera and the model.
func _build_preview() -> Control:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = PREVIEW_SIZE
	container.stretch = true
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.size = PREVIEW_SIZE
	container.add_child(viewport)
	_preview_root = Node3D.new()
	viewport.add_child(_preview_root)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.5
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_preview_root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	_preview_root.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.0, 2.6)
	camera.rotation_degrees.x = -8
	camera.fov = 45
	camera.current = true
	_preview_root.add_child(camera)
	return container


func _swatches(colors: Array[Color], into: Array[Button], on_pick: Callable) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	for i: int in colors.size():
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = SWATCH_SIZE
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = colors[i]
			box.set_corner_radius_all(4)
			box.border_color = Color.WHITE if state.contains("pressed") else Color(0, 0, 0, 0.4)
			box.set_border_width_all(4 if state.contains("pressed") else 2)
			button.add_theme_stylebox_override(state, box)
		button.pressed.connect(on_pick.bind(i))
		flow.add_child(button)
		into.append(button)
	return flow


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	return label


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(110, 44)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_pressed)
	return button
