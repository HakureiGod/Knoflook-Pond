class_name CharacterCreator
extends Control
## Choose your character: a type (human, garlic folk or an animal) and two colours on the "Look"
## tab, and what to wear (owned clothes, one per slot) on the "Clothes" tab, with a swaying 3D
## preview. Opens by itself the first time (when the player has no character yet) and from the
## Character button. "Done" asks the authority to apply it (request_appearance).

## The screen opened or closed (GameWorld pauses walking and fishing while it is open).
signal open_changed(is_open: bool)

const PREVIEW_SIZE := Vector2i(300, 380)
const SWATCH_SIZE := Vector2(34.0, 34.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")

var _appearance := Appearance.new()
var _first_time := false
var _preview: CharacterPreview
var _species_buttons: Dictionary = {}
var _body_swatches: Array[Button] = []
var _accent_swatches: Array[Button] = []
var _title: Label
var _cancel: Button
var _look_tab: Button
var _clothes_tab: Button
var _look_box: VBoxContainer
var _clothes_box: VBoxContainer
## Slot id -> the HFlowContainer holding that slot's buttons (rebuilt when opened).
var _slot_rows: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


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
	if _first_time:  # starter clothes on, so new players see that clothes exist
		for item_id: StringName in ContentDB.cosmetic_options().starter_ids():
			var item := ContentDB.cosmetic_options().item(item_id)
			if _appearance.worn(item.slot).is_empty():
				_appearance.set_worn(item.slot, item_id)
	_show_tab(false)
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
	var suggested := ContentDB.character_options().suggested(id)  # with colours that suit it
	_appearance.species = suggested.species
	_appearance.body = suggested.body
	_appearance.accent = suggested.accent
	_refresh()


func _pick_item(slot: StringName, item_id: StringName) -> void:
	_appearance.set_worn(slot, item_id)
	_refresh()


func _show_tab(clothes: bool) -> void:
	_look_box.visible = not clothes
	_clothes_box.visible = clothes
	_look_tab.button_pressed = not clothes
	_clothes_tab.button_pressed = clothes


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
	_refresh_clothes()
	_preview.show_appearance(_appearance)


## One row per slot: "None" and every owned item for that slot, the worn one pressed.
func _refresh_clothes() -> void:
	var cosmetics := ContentDB.cosmetic_options()
	var owned := GameSession.authority.player.owned_cosmetics
	for slot: StringName in _slot_rows:
		var row: HFlowContainer = _slot_rows[slot]
		for child: Node in row.get_children():
			row.remove_child(child)
			child.queue_free()
		var choices: Array = [{"id": &"", "name": "None"}]
		for item: Dictionary in cosmetics.items_in_slot(slot):
			if item.id in owned:
				choices.append(item)
		for choice: Dictionary in choices:
			var button := _button(choice.name, _pick_item.bind(slot, choice.id))
			button.toggle_mode = true
			button.custom_minimum_size = Vector2(0, 38)
			button.add_theme_font_size_override("font_size", 16)
			button.button_pressed = _appearance.worn(slot) == choice.id
			row.add_child(button)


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
	_preview = CharacterPreview.new(PREVIEW_SIZE)
	row.add_child(_preview)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size = Vector2(440, 0)
	row.add_child(column)
	_title = _label("Your character", 28)
	column.add_child(_title)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	_look_tab = _button("Look", _show_tab.bind(false))
	_clothes_tab = _button("Clothes", _show_tab.bind(true))
	for tab: Button in [_look_tab, _clothes_tab]:
		tab.toggle_mode = true
		tabs.add_child(tab)
	_look_box = VBoxContainer.new()
	_look_box.add_theme_constant_override("separation", 10)
	column.add_child(_look_box)
	_clothes_box = VBoxContainer.new()
	_clothes_box.add_theme_constant_override("separation", 10)
	_clothes_box.custom_minimum_size = Vector2(0, 330)
	column.add_child(_clothes_box)
	for slot: Dictionary in ContentDB.cosmetic_options().slots:
		_clothes_box.add_child(_label(slot.name, 18))
		var slot_row := HFlowContainer.new()
		slot_row.add_theme_constant_override("h_separation", 6)
		slot_row.add_theme_constant_override("v_separation", 6)
		_clothes_box.add_child(slot_row)
		_slot_rows[slot.id] = slot_row
	var hint := _label("Buy more at the clothes stall, or earn some with achievements.", 15)
	hint.modulate = Color(1, 1, 1, 0.7)
	_clothes_box.add_child(hint)
	column = _look_box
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
	_look_box.get_parent().add_child(buttons)
	_cancel = _button("Cancel", close)
	buttons.add_child(_cancel)
	buttons.add_child(_button("Done", _done))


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
