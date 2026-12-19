class_name PropsPanel
extends PanelContainer
## A small panel (Emotes > Props, or key 6) listing the player's props: "Put down" puts one just in
## front of the player, "Pick up" takes it back, and "Play" plays an instrument. Refusals (too close to another prop, in the water)
## show at the bottom.

const COLOR_PANEL := Color("1f2a30e8")
const COLOR_TEXT := Color("f2ede0")
const COLOR_REFUSED := Color("ff9a8a")

## "Play" was pressed for this instrument (GameWorld starts playing).
signal instrument_chosen(instrument: StringName)

var player: Player
var _list: VBoxContainer
var _status: Label


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _label("Props", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_button("x", close))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	column.add_child(_list)
	_status = _label("", 14)
	_status.add_theme_color_override("font_color", COLOR_REFUSED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(260, 0)
	column.add_child(_status)
	visible = false
	var authority := GameSession.authority
	authority.props_changed.connect(_refresh)
	authority.item_bought.connect(func(_id: StringName) -> void: _refresh())
	authority.prop_refused.connect(func(reason: String) -> void:
		_status.text = reason
		visible = true)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	_status.text = ""
	_refresh()
	visible = true


func close() -> void:
	visible = false


func _refresh() -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	var authority := GameSession.authority
	var owned := authority.player.owned_props
	if owned.is_empty():
		var none := _label("No props yet. The General Store at Forest Pond sells them.", 14)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size = Vector2(260, 0)
		_list.add_child(none)
		return
	var out := authority.props_out()
	for item: Dictionary in ContentDB.prop_catalog().items:
		if not item.id in owned:
			continue
		var row := HBoxContainer.new()
		var name_label := _label(item.name, 15)
		name_label.custom_minimum_size = Vector2(150, 0)
		row.add_child(name_label)
		var prop_id: StringName = item.id
		if item.instrument:
			row.add_child(_button("Play", func() -> void:
				close()
				instrument_chosen.emit(prop_id)))
		elif prop_id in out:
			row.add_child(_button("Pick up", func() -> void: _pick_up(prop_id)))
		else:
			row.add_child(_button("Put down", func() -> void: _put_down(prop_id)))
		_list.add_child(row)


func _put_down(prop_id: StringName) -> void:
	if player == null:
		return
	_status.text = ""
	var spot := PropLayer.spot_in_front(player)
	var forward := player.facing()
	GameSession.authority.request_place_prop(prop_id, spot.x, spot.z, atan2(-forward.x, -forward.z), player.global_position)


func _pick_up(prop_id: StringName) -> void:
	var authority := GameSession.authority
	for entry: Dictionary in authority.placed_props:
		if authority.is_mine(entry) and StringName(str(entry.prop)) == prop_id:
			authority.request_pickup_prop(entry.key)
			return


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
	button.custom_minimum_size = Vector2(0, 34)
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(on_pressed)
	return button
