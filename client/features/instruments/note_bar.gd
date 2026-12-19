class_name NoteBar
extends PanelContainer
## The row of note buttons shown while playing an instrument (1 to 8, low to high) and "Stop".
## On PC the keys 1 to 8 do the same; on a phone the buttons are how you play.

signal note_pressed(index: int)
signal stop_pressed()

var _title: Label


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1f2a30d8")
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color("f2ede0"))
	column.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	column.add_child(row)
	for i: int in InstrumentVisuals.SCALE.size():
		var button := Button.new()
		button.text = str(i + 1)
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(56, 56)
		button.add_theme_font_size_override("font_size", 20)
		button.add_theme_color_override("font_color", InstrumentVisuals.NOTE_COLORS[i])
		button.button_down.connect(func() -> void: note_pressed.emit(i))  # on press, not release: on time
		row.add_child(button)
	var stop := Button.new()
	stop.text = "Stop"
	stop.focus_mode = Control.FOCUS_NONE
	stop.custom_minimum_size = Vector2(80, 56)
	stop.add_theme_font_size_override("font_size", 18)
	stop.pressed.connect(func() -> void: stop_pressed.emit())
	row.add_child(stop)
	visible = false


func show_for(instrument_name: String) -> void:
	_title.text = "Playing the %s  ·  keys 1-8 or tap  ·  move or Esc to stop" % instrument_name.to_lower()
	visible = true
