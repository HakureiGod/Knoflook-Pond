class_name ClothesShop
extends Control
## The clothes stall's screen: every cosmetic for sale, grouped by slot, with a preview of the
## player's own character wearing the selected item. The authority decides the purchase
## (request_buy, CosmeticRules); the screen refreshes when it hears back. After buying, "Wear it"
## puts the item on straight away (request_appearance).

## The screen opened or closed (GameWorld locks the player's movement while it is open).
signal open_changed(is_open: bool)

const PREVIEW_SIZE := Vector2i(260, 340)
const LIST_SIZE := Vector2(400.0, 340.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_TEXT := Color("f2ede0")
const COLOR_COINS := Color("ffd166")
const COLOR_REFUSED := Color("ff9a8a")

var _title: Label
var _preview: CharacterPreview
var _list: VBoxContainer
var _item_name: Label
var _status: Label
var _buy: Button
var _wear: Button
var _selected: StringName = &""
var _row_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	var authority := GameSession.authority
	authority.wallet_changed.connect(func(_money: int) -> void: _on_changed())
	authority.appearance_changed.connect(_on_changed)
	authority.item_bought.connect(_on_bought)
	authority.buy_refused.connect(_on_refused)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	var items := ContentDB.cosmetic_options().items
	_selected = _first_unowned()
	if _selected.is_empty() and not items.is_empty():
		_selected = items[0].id
	_status.text = ""
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


## Selects an item (shown on the preview). Also used by tests.
func select(item_id: StringName) -> void:
	_selected = item_id
	_status.text = ""
	_refresh()


func _buy_selected() -> void:
	if not _selected.is_empty():
		GameSession.authority.request_buy(_selected)


func _wear_selected() -> void:
	var item := ContentDB.cosmetic_options().item(_selected)
	var current := GameSession.authority.player.appearance
	if item.is_empty() or current == null:
		return
	var look := current.duplicate_appearance()
	look.set_worn(item.slot, _selected)
	GameSession.authority.request_appearance(look)


func _on_changed() -> void:
	if visible:
		_refresh()


func _on_bought(item_id: StringName) -> void:
	if not visible:
		return
	_status.text = "Bought the %s!" % ContentDB.cosmetic_options().item(item_id).get("name", "item").to_lower()
	_status.add_theme_color_override("font_color", COLOR_COINS)
	_refresh()


func _on_refused(reason: String) -> void:
	if not visible:
		return
	_status.text = reason
	_status.add_theme_color_override("font_color", COLOR_REFUSED)


func _first_unowned() -> StringName:
	for item: Dictionary in ContentDB.cosmetic_options().items:
		if not item.reward and not item.id in GameSession.authority.player.owned_cosmetics:
			return item.id
	return &""


func _refresh() -> void:
	var player := GameSession.authority.player
	var cosmetics := ContentDB.cosmetic_options()
	_title.text = "Clothes Stall    %d coins" % player.money
	for id: StringName in _row_buttons:
		var button: Button = _row_buttons[id]
		var item := cosmetics.item(id)
		var owned: bool = id in player.owned_cosmetics
		var worn: bool = player.appearance != null and player.appearance.worn(item.slot) == id
		button.button_pressed = id == _selected
		button.text = "%s    %s" % [item.name, "Wearing" if worn else ("Owned" if owned else "%d coins" % item.price)]
	var item := cosmetics.item(_selected)
	var look := player.appearance.duplicate_appearance() if player.appearance != null \
		else ContentDB.character_options().suggested(ContentDB.character_options().species[0].id)
	if not item.is_empty():
		look.set_worn(item.slot, _selected)
	_preview.show_appearance(look)
	var owned: bool = _selected in player.owned_cosmetics
	var worn: bool = player.appearance != null and not item.is_empty() and player.appearance.worn(item.slot) == _selected
	_item_name.text = item.get("name", "")
	_buy.visible = not owned
	_buy.text = "Buy for %d coins" % item.get("price", 0)
	_buy.disabled = player.money < int(item.get("price", 0))
	_wear.visible = owned and not worn and player.appearance != null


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
	_title = _label("Clothes Stall", 28, COLOR_TEXT)
	column.add_child(_title)
	column.add_child(RequestCard.make("clothes_stall"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	_preview = CharacterPreview.new(PREVIEW_SIZE)
	left.add_child(_preview)
	_item_name = _label("", 20, COLOR_TEXT)
	_item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_item_name)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = LIST_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	var cosmetics := ContentDB.cosmetic_options()
	for slot: Dictionary in cosmetics.slots:
		_list.add_child(_label(slot.name, 18, COLOR_COINS))
		for item: Dictionary in cosmetics.items_in_slot(slot.id):
			if not cosmetics.is_in_shop(item.id):
				continue  # comes with an achievement
			var button := Button.new()
			button.toggle_mode = true
			button.focus_mode = Control.FOCUS_NONE
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.custom_minimum_size = Vector2(0, 38)
			button.add_theme_font_size_override("font_size", 16)
			button.pressed.connect(select.bind(item.id))
			_list.add_child(button)
			_row_buttons[item.id] = button

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	column.add_child(bottom)
	_status = _label("", 17, COLOR_COINS)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_status)
	_buy = _button("Buy", _buy_selected)
	_buy.custom_minimum_size = Vector2(190, 44)
	bottom.add_child(_buy)
	_wear = _button("Wear it", _wear_selected)
	bottom.add_child(_wear)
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
