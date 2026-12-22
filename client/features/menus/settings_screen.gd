class_name SettingsScreen
extends Control
## Online there is also a button for a code to play the same character on another device.
## Sound settings: a slider per volume channel (master, music, ambience, effects). Changes are
## heard right away and saved when the screen closes. Opened from the start screen and the
## Settings button in the top bar.

## The screen opened or closed (GameWorld pauses walking and fishing while it is open).
signal open_changed(is_open: bool)

const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")
const CHANNELS := [[&"Master", "Master volume"], [&"Music", "Music"], [&"Ambience", "Ambience"], [&"Effects", "Effects"]]

var _sliders: Dictionary = {}
var _music_note: Label


var _controllers: Label
## Online: the button for a move code, and the code once it's here.
var _move_box: VBoxContainer
var _move_button: Button
var _move_code: Label
var _move_help: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _controllers != null:
		_controllers.text = controllers_text()
	for bus_name: StringName in _sliders:
		(_sliders[bus_name] as HSlider).set_value_no_signal(Sound.volumes[bus_name] * 100.0)
	_music_note.visible = not Sound.has_music()
	_move_box.visible = GameSession.authority.is_online()
	_move_button.visible = true
	_move_code.visible = false
	_move_help.visible = false
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		Sound.save_settings()
		visible = false
		open_changed.emit(false)


func _build() -> void:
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
	style.set_content_margin_all(20)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(460, 0)
	panel.add_child(column)
	column.add_child(_label("Settings", 28))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	column.add_child(grid)
	for channel: Array in CHANNELS:
		grid.add_child(_label(channel[1], 18))
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.custom_minimum_size = Vector2(260, 32)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.focus_mode = Control.FOCUS_NONE
		var bus_name: StringName = channel[0]
		slider.value_changed.connect(func(value: float) -> void: Sound.set_volume(bus_name, value / 100.0))
		slider.drag_ended.connect(func(_changed: bool) -> void: Sound.play(&"ui_click"))  # hear the new level
		grid.add_child(slider)
		_sliders[bus_name] = slider
	_music_note = _label("No music yet: put .ogg or .mp3 tracks in client/assets/music.", 15)
	_music_note.modulate = Color(1, 1, 1, 0.7)
	_music_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_music_note)
	_controllers = _label(controllers_text(), 14)
	_controllers.modulate = Color(1, 1, 1, 0.6)
	_controllers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_controllers)
	_move_box = VBoxContainer.new()
	_move_box.add_theme_constant_override("separation", 4)
	column.add_child(_move_box)
	_move_button = Button.new()
	_move_button.text = "Play on another device"
	_move_button.focus_mode = Control.FOCUS_NONE
	_move_button.custom_minimum_size = Vector2(0, 44)
	_move_button.add_theme_font_size_override("font_size", 18)
	_move_button.pressed.connect(func() -> void: GameSession.authority.request_move_code())
	_move_box.add_child(_move_button)
	_move_code = _label("", 40)
	_move_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_move_code.add_theme_color_override("font_color", Color("ffd166"))
	_move_box.add_child(_move_code)
	_move_help = _label("", 15)
	_move_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_move_box.add_child(_move_help)
	GameSession.authority.move_code_received.connect(_show_move_code)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	var fullscreen_button := Button.new()
	fullscreen_button.text = Fullscreen.button_text()
	fullscreen_button.focus_mode = Control.FOCUS_NONE
	fullscreen_button.custom_minimum_size = Vector2(170, 44)
	fullscreen_button.add_theme_font_size_override("font_size", 18)
	fullscreen_button.pressed.connect(func() -> void:
		Fullscreen.toggle()
		await get_tree().process_frame
		fullscreen_button.text = Fullscreen.button_text())
	buttons.add_child(fullscreen_button)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(110, 44)
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.pressed.connect(close)
	buttons.add_child(close_button)


func _show_move_code(code: String, minutes: int) -> void:
	_move_button.visible = false
	_move_code.text = code
	_move_code.visible = true
	_move_help.text = "On your other device: Play online > I have a code from another device. The code works once, for %d minutes. Then both devices play as this character, one at a time. Keep the code to yourself: whoever uses it plays as you." % minutes
	_move_help.visible = true


## Which controllers the game can see (handy when the camera or the character moves by itself).
static func controllers_text() -> String:
	var names: Array[String] = []
	for device: int in Input.get_connected_joypads():
		names.append("%s (stick: %.2f, %.2f)" % [Input.get_joy_name(device),
			Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)])
	var touch := "touchscreen" if DisplayServer.is_touchscreen_available() else "no touchscreen"
	return "Controllers: %s · %s" % [", ".join(names) if not names.is_empty() else "none", touch]


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	return label
