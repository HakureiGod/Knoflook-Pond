@tool
extends VBoxContainer
## The Pond Maps panel: make or open a map, pick a brush, set the water, test the map. The plugin
## does the work; this holds the settings and says which button was pressed.

const Sculpt := preload("res://addons/pond_maps/sculpt.gd")

signal new_map_wanted(map_name: String, squares: int, start: PondMapData.Start)
signal open_map_wanted(path: String)
signal test_wanted()
signal water_level_changed(level: float)
signal tool_changed()

const SIZES := [["Small (45 m)", 30], ["Medium (60 m, like Forest Pond)", 40], ["Large (90 m)", 60], ["Huge (120 m)", 80]]
const STARTS := [["A pond in the middle", PondMapData.Start.POND], ["Gentle hills", PondMapData.Start.HILLS], ["Flat", PondMapData.Start.FLAT]]
const TOOLS := [
	[Sculpt.Tool.NONE, "Move things", "The normal Godot tools: click things in the map to move or turn them."],
	[Sculpt.Tool.RAISE, "Raise", "Hold the mouse to raise the ground. With Shift: lower it."],
	[Sculpt.Tool.LOWER, "Lower", "Hold the mouse to lower the ground. With Shift: raise it."],
	[Sculpt.Tool.FLATTEN, "Flatten", "Levels the ground to the height where you start. Good for paths and buildings."],
	[Sculpt.Tool.SMOOTH, "Smooth", "Softens bumps and sharp edges."],
	[Sculpt.Tool.BUMPS, "Bumps", "Roughens the ground, so it looks less tidy."],
	[Sculpt.Tool.DIG, "Dig pond", "Digs down to pond depth with a gentle shore. Drag to make lakes and streams."],
]

var tool := Sculpt.Tool.NONE
var radius := 5.0
var strength := 0.5
var softness := 0.7

var _open: OptionButton
var _editing: VBoxContainer
var _none: Label
var _map_label: Label
var _help: Label
var _radius_slider: HSlider
var _water: SpinBox
var _tool_buttons: Dictionary = {}
var _dialog: ConfirmationDialog
var _name_edit: LineEdit
var _size_pick: OptionButton
var _start_pick: OptionButton


func _init() -> void:
	name = "Pond Maps"
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	add_child(row)
	var new_button := _button("New map...", func() -> void:
		_dialog.popup_centered()
		_name_edit.grab_focus())
	row.add_child(new_button)
	_open = OptionButton.new()
	_open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_open.fit_to_longest_item = false
	_open.item_selected.connect(func(index: int) -> void:
		var path := str(_open.get_item_metadata(index))
		_open.select(0)
		if not path.is_empty():
			open_map_wanted.emit(path))
	row.add_child(_open)
	_none = _text("Make a new map or open one to start.")
	add_child(_none)

	_editing = VBoxContainer.new()
	_editing.add_theme_constant_override("separation", 8)
	add_child(_editing)
	_map_label = _text("")
	_editing.add_child(_map_label)
	_editing.add_child(_button("Test map", func() -> void: test_wanted.emit()))
	_editing.add_child(HSeparator.new())
	_editing.add_child(_text("Shape the land"))
	var grid := GridContainer.new()
	grid.columns = 2
	_editing.add_child(grid)
	for entry: Array in TOOLS:
		var button := _button(entry[1], pick_tool.bind(entry[0]))
		button.toggle_mode = true
		button.tooltip_text = entry[2]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(button)
		_tool_buttons[entry[0]] = button
	_help = _text("")
	_help.custom_minimum_size.y = 66
	_help.modulate = Color(1, 1, 1, 0.75)
	_editing.add_child(_help)
	_radius_slider = _slider("Brush size", 1.0, 25.0, 0.5, radius, " m", func(value: float) -> void: radius = value)
	_slider("Strength", 0.05, 1.0, 0.05, strength, "", func(value: float) -> void: strength = value)
	_slider("Soft edge", 0.0, 1.0, 0.05, softness, "", func(value: float) -> void: softness = value)
	_editing.add_child(HSeparator.new())
	var water_row := HBoxContainer.new()
	_editing.add_child(water_row)
	var water_label := Label.new()
	water_label.text = "Water level"
	water_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	water_row.add_child(water_label)
	_water = SpinBox.new()
	_water.min_value = PondMapData.LOWEST
	_water.max_value = 15.0
	_water.step = 0.1
	_water.suffix = "m"
	_water.tooltip_text = "Higher floods more land. The water stays still; the land moves."
	_water.value_changed.connect(func(value: float) -> void: water_level_changed.emit(value))
	water_row.add_child(_water)
	_editing.add_child(HSeparator.new())
	var keys := _text("[ and ] change the brush size. Ctrl+Z undoes. Hold the right mouse button and use WASD to fly.")
	keys.modulate = Color(1, 1, 1, 0.6)
	_editing.add_child(keys)
	_build_dialog()
	pick_tool(Sculpt.Tool.NONE)
	show_map(null)
	list_maps([])


## The map being edited (null: none).
func show_map(map: PondMap) -> void:
	var usable := map != null and map.data != null
	_editing.visible = usable
	_none.visible = not usable
	if not usable:
		return
	_map_label.text = "%s, %d by %d m" % [map.map_name, roundi(map.data.size()), roundi(map.data.size())]
	_water.set_value_no_signal(map.data.water_level)


func list_maps(paths: Array) -> void:
	_open.clear()
	_open.add_item("Open map...")
	_open.set_item_metadata(0, "")
	for path: String in paths:
		_open.add_item(path.get_file().get_basename().capitalize())
		_open.set_item_metadata(-1, path)
	_open.disabled = paths.is_empty()


func pick_tool(new_tool: Sculpt.Tool) -> void:
	tool = new_tool
	for key: int in _tool_buttons:
		(_tool_buttons[key] as Button).set_pressed_no_signal(key == tool)
	for entry: Array in TOOLS:
		if entry[0] == tool:
			_help.text = entry[2]
	tool_changed.emit()


func change_radius(factor: float) -> void:
	_radius_slider.value = _radius_slider.value * factor


func _build_dialog() -> void:
	_dialog = ConfirmationDialog.new()
	_dialog.title = "New map"
	_dialog.ok_button_text = "Make it"
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 340
	_dialog.add_child(column)
	column.add_child(_text("Name"))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Willow Creek"
	column.add_child(_name_edit)
	column.add_child(_text("Size"))
	_size_pick = OptionButton.new()
	for entry: Array in SIZES:
		_size_pick.add_item(entry[0])
	_size_pick.select(1)
	column.add_child(_size_pick)
	column.add_child(_text("Start with"))
	_start_pick = OptionButton.new()
	for entry: Array in STARTS:
		_start_pick.add_item(entry[0])
	column.add_child(_start_pick)
	_dialog.register_text_enter(_name_edit)
	_dialog.confirmed.connect(func() -> void:
		var wanted := _name_edit.text.strip_edges()
		_name_edit.text = ""
		new_map_wanted.emit(wanted if not wanted.is_empty() else "New map",
			int(SIZES[_size_pick.selected][1]), STARTS[_start_pick.selected][1]))
	add_child(_dialog)


func _slider(text: String, from: float, to: float, step: float, value: float, unit: String, changed: Callable) -> HSlider:
	var label := Label.new()
	_editing.add_child(label)
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.value = value
	var show_value := func(now: float) -> void:
		label.text = "%s: %s" % [text, ("%.1f%s" % [now, unit]) if not unit.is_empty() else "%d%%" % roundi(now * 100.0)]
	show_value.call(value)
	slider.value_changed.connect(func(now: float) -> void:
		show_value.call(now)
		changed.call(now))
	_editing.add_child(slider)
	return slider


func _button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
