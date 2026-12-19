class_name RotateHint
extends CanvasLayer
## Covers the game with "Turn your phone sideways" while a phone is held upright (the game is made
## for landscape). Added by GameSession on the web version and touch devices; its Full screen button
## also locks the browser to landscape where the phone allows it.

var _cover: ColorRect


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.color = Color("1f2a30")
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_cover)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 60)
	_cover.add_child(column)
	var label := Label.new()
	label.text = "Turn your phone sideways\nto play Knoflook Pond"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 80)  # big: upright, the 1280-wide game screen is shrunk a lot
	label.add_theme_color_override("font_color", Color("f2ede0"))
	column.add_child(label)
	var button := Button.new()
	button.text = "Full screen"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(640, 170)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 64)
	button.pressed.connect(Fullscreen.enter)
	column.add_child(button)
	get_viewport().size_changed.connect(_update)
	_update()


func _update() -> void:
	visible = Fullscreen.is_portrait()
