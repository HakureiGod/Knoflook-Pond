class_name TackleShop
extends Control
## The tackle stall's screen: rods, bobbers, bait and bag upgrades with what each does. The
## authority decides the purchase (request_buy, GearRules) and the screen refreshes when it hears
## back. After buying a rod, bobber or bait, "Use it" switches to it (request_equip).

## The screen opened or closed (GameWorld locks the player's movement while it is open).
signal open_changed(is_open: bool)

const LIST_SIZE := Vector2(420.0, 380.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")
const COLOR_COINS := Color("ffd166")
const COLOR_REFUSED := Color("ff9a8a")
const KIND_NAMES := {&"rod": "Rods", &"bobber": "Bobbers", &"bait": "Bait", &"bag": "Bag upgrades"}

var _title: Label
var _list: VBoxContainer
var _item_name: Label
var _details: Label
var _status: Label
var _buy: Button
var _use: Button
var _selected: StringName = &""
var _row_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	var authority := GameSession.authority
	authority.wallet_changed.connect(func(_money: int) -> void: _on_changed())
	authority.gear_changed.connect(_on_changed)
	authority.item_bought.connect(_on_bought)
	authority.buy_refused.connect(_on_refused)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _selected.is_empty():
		_selected = ContentDB.gear_options().items_of(&"bait")[0].id if not ContentDB.gear_options().items_of(&"bait").is_empty() \
			else ContentDB.gear_options().items[0].id
	_status.text = ""
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


## Selects an item to read about. Also used by tests.
func select(item_id: StringName) -> void:
	_selected = item_id
	_status.text = ""
	_refresh()


## What an item does, in plain words.
static func describe(item: Dictionary, settings: FishingSettings) -> String:
	var lines: Array[String] = []
	match item.kind:
		&"rod":
			if item.zone_bonus > 0.0 or item.reel_power > 1.0:
				lines.append("Bigger catch zone (+%d%% of the bar)." % roundi(item.zone_bonus * 100.0))
				lines.append("The catch meter fills %d%% faster." % roundi((item.reel_power - 1.0) * 100.0))
			else:
				lines.append("A plain rod. Better rods make the reel fight easier.")
		&"bobber":
			if item.hook_bonus_ms > 0:
				lines.append("%.2f s more to hook a bite." % (item.hook_bonus_ms / 1000.0))
			else:
				lines.append("A plain bobber. Better bobbers give you more time to hook a bite.")
		&"bait":
			lines.append("A pack of %d. One is used each time you hook a fish." % item.pack)
			if item.bite_speed < 1.0:
				lines.append("Fish bite %d%% sooner." % roundi((1.0 - item.bite_speed) * 100.0))
			if item.rarity_bonus > 1.0:
				lines.append("Uncommon, rare and legendary fish %s as often." % _times(item.rarity_bonus))
		&"bag":
			lines.append("Your bag holds %d fish (it starts at %d)." % [item.capacity, settings.bag_capacity])
	if item.starter:
		lines.append("Everyone starts with this.")
	return "\n".join(lines)


static func _times(value: float) -> String:
	return ("%d" % roundi(value) if is_equal_approx(value, roundf(value)) else "%.1f" % value) + "×"


func _buy_selected() -> void:
	if not _selected.is_empty():
		GameSession.authority.request_buy(_selected)


func _use_selected() -> void:
	var item := ContentDB.gear_options().item(_selected)
	if not item.is_empty():
		GameSession.authority.request_equip(item.kind, _selected)


func _on_changed() -> void:
	if visible:
		_refresh()


func _on_bought(item_id: StringName) -> void:
	var item := ContentDB.gear_options().item(item_id)
	if not visible or item.is_empty():
		return
	_status.text = "Bought %s!" % (("a pack of %s" % String(item.name).to_lower()) if item.kind == &"bait" else ("the %s" % String(item.name).to_lower()))
	_status.add_theme_color_override("font_color", COLOR_COINS)
	_refresh()


func _on_refused(reason: String) -> void:
	if not visible:
		return
	_status.text = reason
	_status.add_theme_color_override("font_color", COLOR_REFUSED)


func _state_text(item: Dictionary, gear: GearState) -> String:
	match item.kind:
		&"bait":
			var count: int = gear.bait.get(item.id, 0)
			var text := "%d for %d coins" % [item.pack, item.price]
			if count > 0:
				text += "  ·  have %d%s" % [count, ", in use" if gear.bait_in_use == item.id else ""]
			return text
		&"rod", &"bobber":
			if item.id == gear.rod or item.id == gear.bobber:
				return "In use"
	return "Owned" if item.id in gear.owned else "%d coins" % item.price


func _refresh() -> void:
	var player := GameSession.authority.player
	var gear := player.gear
	var options := ContentDB.gear_options()
	_title.text = "Tackle Stall    %d coins" % player.money
	for id: StringName in _row_buttons:
		var button: Button = _row_buttons[id]
		var row_item := options.item(id)
		button.button_pressed = id == _selected
		button.text = "%s    %s" % [row_item.name, _state_text(row_item, gear)]
	var item := options.item(_selected)
	if item.is_empty():
		return
	_item_name.text = item.name
	_details.text = describe(item, ContentDB.fishing_settings())
	var owned: bool = item.id in gear.owned
	var buyable: bool = item.kind == &"bait" or not (owned or item.starter)
	_buy.visible = buyable
	_buy.text = "Buy %d for %d coins" % [item.pack, item.price] if item.kind == &"bait" else "Buy for %d coins" % item.price
	_buy.disabled = player.money < int(item.price)
	var in_use: bool = item.id in [gear.rod, gear.bobber, gear.bait_in_use]
	_use.visible = item.kind != &"bag" and not in_use and GearRules.can_use(gear, item.kind, item.id, options)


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
	style.set_content_margin_all(18)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_title = _label("Tackle Stall", 28, COLOR_TEXT)
	column.add_child(_title)
	column.add_child(RequestCard.make("tackle_stall"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = LIST_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	var options := ContentDB.gear_options()
	for kind: StringName in GearOptions.KINDS:
		_list.add_child(_label(KIND_NAMES.get(kind, String(kind)), 18, COLOR_COINS))
		for item: Dictionary in options.items_of(kind):
			var button := Button.new()
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.custom_minimum_size = Vector2(0, 38)
			button.add_theme_font_size_override("font_size", 16)
			button.pressed.connect(select.bind(item.id))
			_list.add_child(button)
			_row_buttons[item.id] = button

	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(300, 0)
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
	_buy = _button("Buy", _buy_selected)
	info.add_child(_buy)
	_use = _button("Use it", _use_selected)
	info.add_child(_use)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(bottom)
	var hint := _label("Choose what to use any time in your bag.", 15, COLOR_TEXT)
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
	button.custom_minimum_size = Vector2(110, 44)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_pressed)
	return button
