class_name EmoteBar
extends HBoxContainer
## A small "Emotes" button under the top bar that opens a row of emote buttons (wave, cheer,
## dance, nap) and "Bread" to feed the ducks. On PC the keys 1 to 5 do the same, and online
## "/wave" and friends work in chat. "Props" opens the props panel (key 6).

signal emote_chosen(emote_name: StringName)
signal bread_chosen()
signal props_chosen()

var _row: HBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var toggle := _button("Emotes", 18)
	toggle.toggle_mode = true
	toggle.toggled.connect(func(on: bool) -> void: _row.visible = on)
	add_child(toggle)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_row.visible = false
	add_child(_row)
	for i: int in Poses.EMOTES.size():
		var emote_name := Poses.EMOTES[i]
		var button := _button("%d  %s" % [i + 1, Poses.EMOTE_NAMES[emote_name]], 16)
		button.pressed.connect(func() -> void: emote_chosen.emit(emote_name))
		_row.add_child(button)
	var bread := _button("%d  Bread" % (Poses.EMOTES.size() + 1), 16)
	bread.pressed.connect(func() -> void: bread_chosen.emit())
	_row.add_child(bread)
	var props := _button("%d  Props" % (Poses.EMOTES.size() + 2), 16)
	props.pressed.connect(func() -> void: props_chosen.emit())
	_row.add_child(props)


func _button(text: String, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", font_size)
	return button
