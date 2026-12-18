class_name BagScreen
extends Control
## The bag: a grid of the fish the player carries, with sprite, name, weight and a frame in the
## fish's rarity colour. Opened and closed with the "bag" action (B, Tab, gamepad Y) or the Bag
## button. Display only for now; selling at the market stall comes next.

const COLUMNS := 5
const SLOT_SIZE := Vector2(120.0, 104.0)
const SPRITE_BOX := Vector2(96.0, 48.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_SLOT := Color("2c3b43")
const COLOR_EMPTY_SLOT := Color("26333a")
const COLOR_TEXT := Color("f2ede0")
const COLOR_SHADOW := Color("2a1d0e")

var _title: Label
var _grid: GridContainer
var _hint: Label
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	GameSession.authority.inventory_changed.connect(_on_inventory_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("bag"):
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	_refresh()
	visible = true


func close() -> void:
	visible = false


func _on_inventory_changed() -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var inventory := GameSession.authority.player.inventory
	_title.text = "Bag  %d/%d" % [inventory.size(), inventory.capacity]
	for child: Node in _grid.get_children():
		child.queue_free()
	var fish_list := inventory.all_fish()
	fish_list.reverse()  # newest first
	for fish: CaughtFish in fish_list:
		_grid.add_child(_make_slot(fish))
	for i: int in inventory.capacity - fish_list.size():
		_grid.add_child(_make_empty_slot())
	_hint.text = "Your bag is empty. Go catch something!" if fish_list.is_empty() else "Sell fish at the market stall (coming soon)."


func _make_slot(fish: CaughtFish) -> Control:
	var fish_def := ContentDB.fish(fish.fish_id)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_SLOT
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.border_color = CatchCard.RARITY_COLORS[fish_def.rarity] if fish_def != null else Color.GRAY
	var slot := PanelContainer.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.add_theme_stylebox_override("panel", style)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	slot.add_child(column)
	if fish_def != null:
		var sprite := TextureRect.new()
		sprite.texture = ContentDB.fish_sprite(fish_def)
		sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
		sprite.custom_minimum_size = SPRITE_BOX
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		column.add_child(sprite)
	column.add_child(_make_label(fish_def.display_name if fish_def != null else String(fish.fish_id), 15))
	column.add_child(_make_label("%.2f kg" % fish.weight_kg, 13))
	slot.tooltip_text = "%s, %.2f kg" % [fish_def.display_name if fish_def != null else fish.fish_id, fish.weight_kg]
	return slot


func _make_empty_slot() -> Control:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_EMPTY_SLOT
	style.set_corner_radius_all(4)
	var slot := PanelContainer.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.add_theme_stylebox_override("panel", style)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent) -> void:
		var mouse := event as InputEventMouseButton
		if mouse != null and mouse.pressed:
			close())
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color("e8e2d0")
	style.set_border_width_all(4)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(16)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _make_label("Bag", 26)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(96, 40)
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(SLOT_SIZE.x * COLUMNS + 8.0 * (COLUMNS - 1) + 12.0, 440.0)
	column.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)

	_hint = _make_label("", 15)
	_hint.add_theme_color_override("font_color", COLOR_TEXT.darkened(0.25))
	column.add_child(_hint)


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", COLOR_SHADOW)
	label.add_theme_constant_override("outline_size", 4)
	label.clip_text = true
	return label
