class_name JournalScreen
extends Control
## The fish journal: every fish in the game, grouped by place. Caught ones show their sprite, how
## many and the heaviest; the rest are a dark silhouette with "???" and a hint of when they bite.
## Opened with J or the Journal button in the bag; reads `player.journal` (the authority fills it).

signal open_changed(is_open: bool)

const COLUMNS := 7
const SLOT_SIZE := Vector2(112.0, 112.0)
const SPRITE_BOX := Vector2(92.0, 44.0)
const COLOR_PANEL := Color("1f2a30f0")
const COLOR_SLOT := Color("2c3b43")
const COLOR_UNKNOWN := Color("26333a")
const COLOR_TEXT := Color("f2ede0")
const COLOR_SHADOW := Color("2a1d0e")
const COLOR_SILHOUETTE := Color(0.0, 0.0, 0.0, 0.8)
const CONDITION_TEXT := {&"dawn": "At dawn", &"dusk": "At dusk", &"night": "At night", &"rain": "In the rain"}

var _title: Label
var _list: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false
	GameSession.authority.inventory_changed.connect(func() -> void:
		if visible:
			_refresh())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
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
	open_changed.emit(true)


func close() -> void:
	if not visible:
		return
	visible = false
	open_changed.emit(false)


## "At night · In the rain", or "Any time".
static func hint_for(fish_def: FishDef) -> String:
	if fish_def.conditions.is_empty():
		return "Any time"
	return " · ".join(Array(fish_def.conditions).map(func(c: StringName) -> String: return CONDITION_TEXT.get(c, String(c))))


func _refresh() -> void:
	var journal := GameSession.authority.player.journal
	var all_fish := ContentDB.all_fish()
	_title.text = "Fish journal  %d/%d found" % [journal.found_count(), all_fish.size()]
	for child: Node in _list.get_children():
		child.queue_free()
	for location: LocationDef in ContentDB.all_locations():
		var here := all_fish.filter(func(f: FishDef) -> bool: return location.id in f.locations)
		if here.is_empty():
			continue
		var found := here.filter(func(f: FishDef) -> bool: return journal.has_caught(f.id)).size()
		var heading := "%s  %d/%d" % [location.display_name, found, here.size()]
		if location.unlock_level > 1:
			heading += "   (level %d)" % location.unlock_level
		var label := _make_label(heading, 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(label)
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		_list.add_child(grid)
		for fish_def: FishDef in here:
			grid.add_child(_make_slot(fish_def, journal.entry(fish_def.id)))


func _make_slot(fish_def: FishDef, entry: Dictionary) -> Control:
	var caught := not entry.is_empty()
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_SLOT if caught else COLOR_UNKNOWN
	style.set_border_width_all(3 if caught else 0)
	style.set_corner_radius_all(4)
	style.border_color = CatchCard.RARITY_COLORS[fish_def.rarity]
	var slot := PanelContainer.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.add_theme_stylebox_override("panel", style)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 1)
	slot.add_child(column)
	var sprite := TextureRect.new()
	sprite.texture = ContentDB.fish_sprite(fish_def)
	if caught:
		sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
	else:
		sprite.modulate = COLOR_SILHOUETTE
	sprite.custom_minimum_size = SPRITE_BOX
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	column.add_child(sprite)
	if caught:
		column.add_child(_make_label(fish_def.display_name, 14))
		column.add_child(_make_label("x%d  ·  %.2f kg" % [int(entry.count), float(entry.heaviest_kg)], 12))
		var first := Time.get_date_string_from_unix_time(int(entry.first_at))
		slot.tooltip_text = "%s (%s)\nCaught %d · heaviest %.2f kg\nFirst caught %s\n%s" % [fish_def.display_name,
			String(FishDef.Rarity.keys()[fish_def.rarity]).capitalize(), int(entry.count), float(entry.heaviest_kg),
			first, hint_for(fish_def)]
	else:
		column.add_child(_make_label("???", 14))
		var hint := _make_label(hint_for(fish_def), 12)
		hint.add_theme_color_override("font_color", COLOR_TEXT.darkened(0.35))
		column.add_child(hint)
		slot.tooltip_text = "Not caught yet. %s" % hint_for(fish_def)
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
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _make_label("Fish journal", 26)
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
	scroll.custom_minimum_size = Vector2(SLOT_SIZE.x * COLUMNS + 8.0 * (COLUMNS - 1) + 12.0, 500.0)
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)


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
