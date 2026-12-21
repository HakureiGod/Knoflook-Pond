class_name SellScreen
extends Control
## The market stall's sell screen: every fish in the bag with its price, a Sell button per fish,
## and "Sell all". Prices shown here come from the same EconomyRules the authority uses, but the
## authority decides the actual sale (request_sell) and the screen just refreshes afterwards.

## The screen opened or closed (GameWorld locks the player's movement while it is open).
signal open_changed(is_open: bool)

const ROW_HEIGHT := 56.0
const LIST_SIZE := Vector2(620.0, 330.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_ROW := Color("2c3b43")
const COLOR_TEXT := Color("f2ede0")
const COLOR_COINS := Color("ffd166")
const COLOR_SHADOW := Color("2a1d0e")

var _title: Label
var _list: VBoxContainer
var _sell_all: Button
var _empty_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	GameSession.authority.inventory_changed.connect(_on_changed)
	GameSession.authority.wallet_changed.connect(func(_money: int) -> void: _on_changed())


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_refresh()
	visible = true
	open_changed.emit(true)


func close() -> void:
	if visible:
		visible = false
		open_changed.emit(false)


func _on_changed() -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var authority := GameSession.authority
	var settings := ContentDB.fishing_settings()
	_title.text = "Fish Stall    %d coins" % authority.player.money
	for child: Node in _list.get_children():
		child.queue_free()
	var fish_list := authority.player.inventory.all_fish()
	fish_list.reverse()  # newest first, like the bag
	for fish: CaughtFish in fish_list:
		var fish_def := ContentDB.fish(fish.fish_id)
		if fish_def != null:
			_list.add_child(_make_row(fish, fish_def, EconomyRules.sell_price(fish_def, fish.weight_kg, settings)))
	var total := EconomyRules.sale_total(fish_list, settings)
	_sell_all.text = "Sell all (%d coins)" % total
	_sell_all.disabled = fish_list.is_empty()
	_empty_label.visible = fish_list.is_empty()


func _sell(uids: Array[int]) -> void:
	GameSession.authority.request_sell(uids)


func _sell_everything() -> void:
	var uids: Array[int] = []
	for fish: CaughtFish in GameSession.authority.player.inventory.all_fish():
		uids.append(fish.uid)
	_sell(uids)


func _make_row(fish: CaughtFish, fish_def: FishDef, price: int) -> Control:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_ROW
	style.set_corner_radius_all(4)
	style.border_color = CatchCard.RARITY_COLORS[fish_def.rarity]
	style.border_width_left = 5
	style.set_content_margin_all(6)
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)

	var sprite := TextureRect.new()
	sprite.texture = ContentDB.fish_sprite(fish_def)
	sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
	sprite.custom_minimum_size = Vector2(72.0, 40.0)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	line.add_child(sprite)

	var name_label := _make_label("%s   %.2f kg" % [fish_def.display_name, fish.weight_kg], 18, COLOR_TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_child(name_label)
	line.add_child(_make_label("%d coins" % price, 18, COLOR_COINS))

	var button := Button.new()
	button.text = "Sell"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(80.0, 40.0)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(_sell.bind([fish.uid] as Array[int]))
	line.add_child(button)
	return row


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color("d8433a")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(16)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _make_label("Fish Stall", 26, COLOR_TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	header.add_child(_make_button("Close", close))
	column.add_child(RequestCard.make("stall"))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = LIST_SIZE
	column.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_empty_label = _make_label("Nothing to sell. Your bag is empty.", 18, COLOR_TEXT.darkened(0.25))
	stack.add_child(_empty_label)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_child(_list)

	_sell_all = _make_button("Sell all", _sell_everything)
	_sell_all.custom_minimum_size = Vector2(0.0, 48.0)
	column.add_child(_sell_all)


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(96.0, 40.0)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_pressed)
	return button


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_SHADOW)
	label.add_theme_constant_override("outline_size", 4)
	return label
