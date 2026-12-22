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
## A setting of the selected thing was changed in the panel.
signal object_setting_changed(object: MapObject, setting: String, value: Variant)
signal object_turned(object: MapObject, degrees: float)
signal object_deleted(object: MapObject)
signal fish_from_shore_changed(on: bool)
## The selected tree or plant: a new size (0: take it away).
signal plant_size_changed(size: float)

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
	[Sculpt.Tool.HIGH_POND, "High pond", "Digs a pond at any height. Its water lies just below the ground where you start, and it gets a bank where the land is lower. Start inside a high pond to make it bigger."],
	[Sculpt.Tool.CLIFF, "Cliff", "Raises the ground in one go, with a steep edge. Click on top of it to add another level. With Shift: cuts down instead."],
]

var tool := Sculpt.Tool.NONE
var radius := 5.0
var strength := 0.5
var softness := 0.7
## How high the Cliff tool goes, in metres.
var cliff_height := 4.0
## The Trees or the Objects tab is open (otherwise the Land tab).
var placing_things := false
## What to put down: an id from MapCatalog.PLANTS or OBJECTS, or "" (just moving things).
var item := ""
## For your own models: which file.
var item_model := ""
## Dragging scatters plants (otherwise a click puts down one).
var scatter := false
## The size of a plant put down by itself.
var plant_size := 1.0
var erasing := false
var scatter_radius := 5.0
var crowding := 1.0
## Where new signposts lead.
var new_destination := "forest_pond"

var _open: OptionButton
var _editing: VBoxContainer
var _none: Label
var _map_label: Label
var _help: Label
var _radius_slider: HSlider
var _brush_box: VBoxContainer
var _cliff_box: VBoxContainer
var _width_row: HBoxContainer
var _width_spin: SpinBox
var _height_row: HBoxContainer
var _height_spin: SpinBox
var _water: SpinBox
var _tool_buttons: Dictionary = {}
var _tabs: TabBar
var _land_page: VBoxContainer
var _things_page: VBoxContainer
var _things_help: Label
var _scatter_box: VBoxContainer
var _one_button: Button
var _many_button: Button
var _many_box: VBoxContainer
var _one_box: VBoxContainer
var _plant_box: VBoxContainer
var _plant_name: Label
var _plant_spin: SpinBox
var _scatter_slider: HSlider
var _shelf: VBoxContainer
var _move_button: Button
var _erase_button: Button
var _item_buttons: Dictionary = {}
var _shore_check: CheckBox
var _picked: MapObject
var _picked_box: VBoxContainer
var _picked_name: Label
var _size_row: HBoxContainer
var _size_spin: SpinBox
var _length_row: HBoxContainer
var _length_spin: SpinBox
var _place_row: HBoxContainer
var _place_pick: OptionButton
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
	_tabs = TabBar.new()
	_tabs.add_tab("Land")
	_tabs.add_tab("Trees")
	_tabs.add_tab("Objects")
	_tabs.focus_mode = Control.FOCUS_NONE
	_tabs.tab_changed.connect(func(tab: int) -> void: show_tab(tab))
	_editing.add_child(_tabs)
	_land_page = VBoxContainer.new()
	_land_page.add_theme_constant_override("separation", 8)
	_editing.add_child(_land_page)
	_things_page = VBoxContainer.new()
	_things_page.add_theme_constant_override("separation", 8)
	_editing.add_child(_things_page)
	_build_things()
	var grid := GridContainer.new()
	grid.columns = 2
	_land_page.add_child(grid)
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
	_land_page.add_child(_help)
	_radius_slider = _slider(_land_page, "Brush size", 1.0, 25.0, 0.5, radius, " m", func(value: float) -> void: radius = value)
	_cliff_box = VBoxContainer.new()
	_land_page.add_child(_cliff_box)
	_slider(_cliff_box, "Cliff height", 1.0, 12.0, 0.5, cliff_height, " m", func(value: float) -> void: cliff_height = value)
	_brush_box = VBoxContainer.new()
	_land_page.add_child(_brush_box)
	_slider(_brush_box, "Strength", 0.05, 1.0, 0.05, strength, "", func(value: float) -> void: strength = value)
	_slider(_brush_box, "Soft edge", 0.0, 1.0, 0.05, softness, "", func(value: float) -> void: softness = value)
	_land_page.add_child(HSeparator.new())
	var water_row := HBoxContainer.new()
	_land_page.add_child(water_row)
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
	_land_page.add_child(HSeparator.new())
	var keys := _text("[ and ] change the brush size. Ctrl+Z undoes. Hold the right mouse button and use WASD to fly.")
	keys.modulate = Color(1, 1, 1, 0.6)
	_land_page.add_child(keys)
	_build_dialog()
	pick_tool(Sculpt.Tool.NONE)
	show_map(null)
	list_maps([])
	show_tab(0)
	show_picked(null)
	pick_item("")


## The map being edited (null: none).
func show_map(map: PondMap) -> void:
	var usable := map != null and map.data != null
	_editing.visible = usable
	_none.visible = not usable
	if not usable:
		return
	_map_label.text = "%s, %d by %d m" % [map.map_name, roundi(map.data.size()), roundi(map.data.size())]
	_water.set_value_no_signal(map.data.water_level)
	_shore_check.set_pressed_no_signal(map.fish_from_shore)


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
	_cliff_box.visible = tool == Sculpt.Tool.CLIFF
	_brush_box.visible = tool != Sculpt.Tool.CLIFF
	tool_changed.emit()


func change_radius(factor: float) -> void:
	var slider := _scatter_slider if placing_things else _radius_slider
	slider.value = slider.value * factor


# --- The Things tab ---------------------------------------------------------------------------

## 0: the land, 1: trees and plants, 2: objects.
func show_tab(tab: int) -> void:
	placing_things = tab > 0
	_land_page.visible = tab == 0
	_things_page.visible = tab > 0
	_shelf.get_child(0).visible = tab == 1
	_shelf.get_child(1).visible = tab == 2
	_shore_check.visible = tab == 2
	_tabs.set_current_tab(tab)
	if (tab == 1 and MapCatalog.OBJECTS.has(item)) or (tab == 2 and MapCatalog.PLANTS.has(item)):
		pick_item("")  # that one is on the other shelf
	tool_changed.emit()


func _build_things() -> void:
	var row := HBoxContainer.new()
	_things_page.add_child(row)
	_move_button = _button("Move things", pick_item.bind(""))
	_move_button.toggle_mode = true
	_move_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_move_button)
	_erase_button = _button("Eraser", start_erasing)
	_erase_button.toggle_mode = true
	_erase_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_erase_button)
	_things_help = _text("")
	_things_help.custom_minimum_size.y = 66
	_things_help.modulate = Color(1, 1, 1, 0.75)
	_things_page.add_child(_things_help)
	_scatter_box = VBoxContainer.new()
	_things_page.add_child(_scatter_box)
	var ways := HBoxContainer.new()
	_scatter_box.add_child(ways)
	_one_button = _button("One at a time", _set_scatter.bind(false))
	_many_button = _button("Paint many", _set_scatter.bind(true))
	for button: Button in [_one_button, _many_button]:
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ways.add_child(button)
	_one_box = VBoxContainer.new()
	_scatter_box.add_child(_one_box)
	_slider(_one_box, "Size", 0.4, 2.5, 0.05, plant_size, "", func(value: float) -> void:
		plant_size = value
		tool_changed.emit())
	_many_box = VBoxContainer.new()
	_scatter_box.add_child(_many_box)
	_scatter_slider = _slider(_many_box, "Brush size", 1.0, 25.0, 0.5, scatter_radius, " m", func(value: float) -> void: scatter_radius = value)
	_slider(_many_box, "How close together", 0.3, 2.0, 0.1, crowding, "", func(value: float) -> void: crowding = value)
	_build_picked_box()
	_build_plant_box()
	_shelf = VBoxContainer.new()
	_things_page.add_child(_shelf)
	fill_shelf()
	_shore_check = CheckBox.new()
	_shore_check.text = "Fish from the whole shore"
	_shore_check.tooltip_text = "On: players can fish wherever land meets water. Off: only from docks."
	_shore_check.focus_mode = Control.FOCUS_NONE
	_shore_check.toggled.connect(func(on: bool) -> void: fish_from_shore_changed.emit(on))
	_things_page.add_child(_shore_check)


## The pictures of everything you can put down, by group; your own models come from their folder.
func fill_shelf() -> void:
	for child: Node in _shelf.get_children():
		_shelf.remove_child(child)
		child.queue_free()
	_item_buttons.clear()
	for page: int in 2:
		_shelf.add_child(VBoxContainer.new())
		_shelf.get_child(-1).visible = _tabs.current_tab == page + 1
	for group: String in MapCatalog.PLANT_GROUPS + MapCatalog.OBJECT_GROUPS:
		var shelf_page := _shelf.get_child(0 if group in MapCatalog.PLANT_GROUPS else 1)
		shelf_page.add_child(_text(group))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		shelf_page.add_child(flow)
		for shelf: Dictionary in [MapCatalog.PLANTS, MapCatalog.OBJECTS]:
			for id: String in shelf:
				if shelf[id].group == group and id != "model" and not shelf[id].has("hidden"):
					flow.add_child(_item_button(id, shelf[id].name, ""))
		if group == "Your models":
			var paths := MapCatalog.model_paths()
			for path: String in paths:
				flow.add_child(_item_button("model", path.get_file().get_basename().capitalize(), path))
			if paths.is_empty():
				var hint := _text("Put .glb files from Blender in assets/models and they appear here.")
				hint.modulate = Color(1, 1, 1, 0.6)
				shelf_page.add_child(hint)


func _item_button(id: String, text: String, path: String) -> Button:
	var button := _button(text, pick_item.bind(id, path))
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(82, 94)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.tooltip_text = text
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_constant_override("icon_max_width", 54)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	var picture := "res://addons/pond_maps/icons/%s.png" % id
	if ResourceLoader.exists(picture):
		button.icon = load(picture)
	_item_buttons[id + path] = button
	return button


func pick_item(id: String, path := "") -> void:
	item = id
	item_model = path
	erasing = false
	_update_things_help()
	tool_changed.emit()


func _set_scatter(on: bool) -> void:
	scatter = on
	_update_things_help()
	tool_changed.emit()


func start_erasing() -> void:
	item = ""
	item_model = ""
	erasing = true
	_update_things_help()
	tool_changed.emit()


func _update_things_help() -> void:
	for key: String in _item_buttons:
		(_item_buttons[key] as Button).set_pressed_no_signal(key == item + item_model and not item.is_empty())
	_move_button.set_pressed_no_signal(item.is_empty() and not erasing)
	_erase_button.set_pressed_no_signal(erasing)
	var is_plant := MapCatalog.PLANTS.has(item)
	_scatter_box.visible = is_plant or erasing
	_one_button.get_parent().visible = is_plant
	_one_button.set_pressed_no_signal(not scatter)
	_many_button.set_pressed_no_signal(scatter)
	_one_box.visible = is_plant and not scatter
	_many_box.visible = erasing or scatter
	if erasing:
		_things_help.text = "Drag to rub out trees, rocks and plants. It also takes away things whose middle it touches."
	elif is_plant:
		var where: String = {"land": "", "shore": " Grows in shallow water.", "water": " Floats on the water."}[MapCatalog.PLANTS[item].on]
		_things_help.text = ("Drag over the land to scatter." if scatter else "Click to put down one.") + where + " Shift rubs out."
	elif not item.is_empty():
		_things_help.text = ("" if MapCatalog.OBJECTS[item].has("span") else "Click to put it down. Hold and drag to choose which way it faces. ") + str(MapCatalog.OBJECTS[item].help)
	else:
		_things_help.text = "Pick a picture below, then click in the map. Or click something in the map to select it: drag a tree to move it, use the arrows for the rest."
	_place_row.visible = item == "signpost" or (_picked != null and _picked.kind == &"signpost")
	_picked_box.visible = _picked != null or item == "signpost"


# --- The selected thing -----------------------------------------------------------------------

func _build_picked_box() -> void:
	_picked_box = VBoxContainer.new()
	_things_page.add_child(_picked_box)
	_picked_name = _text("")
	_picked_box.add_child(_picked_name)
	_size_row = _spin_row("Size", 0.25, 5.0, 0.05, "x")
	_size_spin = _size_row.get_child(1)
	_size_spin.value_changed.connect(func(value: float) -> void: _setting_changed("size", value))
	_length_row = _spin_row("Length", 1.5, 40.0, 0.5, "m")
	_length_spin = _length_row.get_child(1)
	_length_spin.value_changed.connect(func(value: float) -> void: _setting_changed("length", value))
	_width_row = _spin_row("Width", 0.5, 12.0, 0.25, "m")
	_width_spin = _width_row.get_child(1)
	_width_spin.value_changed.connect(func(value: float) -> void: _setting_changed("width", value))
	_height_row = _spin_row("Water height", 0.2, PondMapData.HIGHEST, 0.1, "m")
	_height_row.tooltip_text = "Above the normal water. It can't rise over the pond's lowest bank."
	_height_spin = _height_row.get_child(1)
	_height_spin.value_changed.connect(func(value: float) -> void:
		if is_instance_valid(_picked) and _picked.map() != null:
			_setting_changed("water_height", value + _picked.map().data.water_level))
	_place_row = HBoxContainer.new()
	_picked_box.add_child(_place_row)
	var label := Label.new()
	label.text = "Leads to"
	_place_row.add_child(label)
	_place_pick = OptionButton.new()
	_place_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_pick.fit_to_longest_item = false
	var places := MapObject.places()
	for id: String in places:
		_place_pick.add_item(places[id])
		_place_pick.set_item_metadata(-1, id)
	_place_pick.item_selected.connect(func(index: int) -> void:
		new_destination = str(_place_pick.get_item_metadata(index))
		_setting_changed("destination", new_destination))
	_place_row.add_child(_place_pick)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	_picked_box.add_child(row)
	row.add_child(_button("Turn left", func() -> void: object_turned.emit(_picked, 15.0)))
	row.add_child(_button("Turn right", func() -> void: object_turned.emit(_picked, -15.0)))
	row.add_child(_button("Delete", func() -> void: object_deleted.emit(_picked)))


## For a tree or plant that was clicked.
func _build_plant_box() -> void:
	_plant_box = VBoxContainer.new()
	_things_page.add_child(_plant_box)
	_plant_name = _text("")
	_plant_box.add_child(_plant_name)
	var row := HBoxContainer.new()
	_plant_box.add_child(row)
	_plant_spin = SpinBox.new()
	_plant_spin.min_value = 0.3
	_plant_spin.max_value = 3.0
	_plant_spin.step = 0.05
	_plant_spin.prefix = "Size"
	_plant_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plant_spin.value_changed.connect(func(value: float) -> void: plant_size_changed.emit(value))
	row.add_child(_plant_spin)
	row.add_child(_button("Delete", func() -> void: plant_size_changed.emit(0.0)))
	_plant_box.visible = false


## Shows the selected tree or plant ("": none).
func show_plant(kind: String, size := 1.0) -> void:
	_plant_box.visible = not kind.is_empty()
	if not kind.is_empty():
		_plant_name.text = "Selected: %s. Drag it to move it." % str(MapCatalog.PLANTS[kind].name).to_lower()
		_plant_spin.set_value_no_signal(size)


func _setting_changed(setting: String, value: Variant) -> void:
	if _picked != null and is_instance_valid(_picked):
		object_setting_changed.emit(_picked, setting, value)


## Shows the settings of the thing selected in the map (null: nothing).
func show_picked(object: MapObject) -> void:
	_picked = object
	_picked_box.get_node("Buttons").visible = object != null
	_picked_name.visible = object != null
	var settings: Array = object.info().get("settings", []) if object != null else []
	_size_row.visible = "size" in settings
	_length_row.visible = "length" in settings
	_width_row.visible = "width" in settings
	_height_row.visible = "water_height" in settings
	if object != null:
		_picked_name.text = "Selected: %s" % object.info().get("name", object.name)
		_size_spin.set_value_no_signal(object.size)
		_length_spin.set_value_no_signal(object.length)
		_width_spin.set_value_no_signal(object.width)
		if object.kind == &"high_pond":
			_height_spin.set_value_no_signal(object.position.y)
		for i: int in _place_pick.item_count:
			if str(_place_pick.get_item_metadata(i)) == object.destination:
				_place_pick.select(i)
	_update_things_help()


func _spin_row(text: String, from: float, to: float, step: float, unit: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = from
	spin.max_value = to
	spin.step = step
	spin.suffix = unit
	row.add_child(spin)
	_picked_box.add_child(row)
	return row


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


func _slider(page: Control, text: String, from: float, to: float, step: float, value: float, unit: String, changed: Callable) -> HSlider:
	var label := Label.new()
	page.add_child(label)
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
	page.add_child(slider)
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
