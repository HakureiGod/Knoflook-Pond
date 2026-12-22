class_name PropShop
extends Control
## The General Store's screen: props to buy, with what each is. The authority decides the purchase
## (request_buy, PropRules) and the screen refreshes when it hears back. Bought props are put down
## from the Props panel (Emotes > Props).

signal open_changed(is_open: bool)

const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")
const COLOR_COINS := Color("ffd166")
const COLOR_REFUSED := Color("ff9a8a")

var _title: Label
var _item_name: Label
var _details: Label
var _status: Label
var _buy: Button
var _selected: StringName = &""
var _row_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	var authority := GameSession.authority
	authority.wallet_changed.connect(func(_money: int) -> void: _on_changed())
	authority.item_bought.connect(_on_bought)
	authority.buy_refused.connect(_on_refused)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _selected.is_empty() and not ContentDB.prop_catalog().items.is_empty():
		_selected = ContentDB.prop_catalog().items[0].id
	_status.text = ""
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


func select(item_id: StringName) -> void:
	_selected = item_id
	_status.text = ""
	_refresh()


func _on_changed() -> void:
	if visible:
		_refresh()


func _on_bought(item_id: StringName) -> void:
	var item := ContentDB.prop_catalog().item(item_id)
	if not visible or item.is_empty():
		return
	_status.text = "Bought the %s! Put it down from Emotes > Props." % String(item.name).to_lower()
	_status.add_theme_color_override("font_color", COLOR_COINS)
	_refresh()


func _on_refused(reason: String) -> void:
	if visible:
		_status.text = reason
		_status.add_theme_color_override("font_color", COLOR_REFUSED)


func _refresh() -> void:
	var player := GameSession.authority.player
	_title.text = "General Store    %d coins" % player.money
	for id: StringName in _row_buttons:
		var button: Button = _row_buttons[id]
		var row_item := ContentDB.prop_catalog().item(id)
		button.button_pressed = id == _selected
		button.text = "%s    %s" % [row_item.name, "Owned" if id in player.owned_props else "%d coins" % row_item.price]
	var item := ContentDB.prop_catalog().item(_selected)
	if item.is_empty():
		return
	_item_name.text = item.name
	_details.text = item.about
	_buy.visible = not item.id in player.owned_props
	_buy.text = "Buy for %d coins" % item.price
	_buy.disabled = player.money < int(item.price)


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
	style.border_color = Color("ffd08a")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(18)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_title = _label("General Store", 28, COLOR_TEXT)
	column.add_child(_title)
	column.add_child(RequestCard.make("general_stall"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(340, 0)
	list.add_theme_constant_override("separation", 4)
	row.add_child(list)
	for item: Dictionary in ContentDB.prop_catalog().items:
		if item.reward:
			continue
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 40)
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(select.bind(item.id))
		list.add_child(button)
		_row_buttons[item.id] = button
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(300, 260)
	info.add_theme_constant_override("separation", 10)
	row.add_child(info)
	_item_name = _label("", 24, COLOR_TEXT)
	info.add_child(_item_name)
	_details = _label("", 17, COLOR_TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.custom_minimum_size = Vector2(300, 0)
	info.add_child(_details)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(spacer)
	_status = _label("", 17, COLOR_COINS)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_status)
	_buy = _button("Buy", func() -> void:
		if not _selected.is_empty():
			GameSession.authority.request_buy(_selected))
	info.add_child(_buy)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(bottom)
	var hint := _label("Put props down from Emotes > Props (up to %d at once)." % PropRules.MAX_PLACED, 15, COLOR_TEXT)
	hint.modulate = Color(1, 1, 1, 0.7)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(hint)
	bottom.add_child(_button("Close", close))


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_pressed)
	return button
