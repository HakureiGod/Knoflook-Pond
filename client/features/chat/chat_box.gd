class_name ChatBox
extends Control
## Online room chat: a small log in the lower left (the last few messages, fading after a while)
## and a text field that opens with Enter. Enter sends, Esc cancels. While typing, GameWorld pauses
## walking, fishing and the camera keys (typing_changed). Speech bubbles are drawn by OnlinePresence.
## Hidden while offline.

## Typing started (true) or ended (false).
signal typing_changed(is_typing: bool)
## "/wave", "/cheer", "/dance" or "/nap" was typed: an emote, not a message.
signal emote_typed(emote_name: StringName)

const MAX_LINES := 6
const LINE_SECONDS := 12.0
const FADE_SECONDS := 1.5
const MAX_LENGTH := 120
const WIDTH := 460.0
## Distance from the lower left corner (above the hint line and touch buttons).
const MARGIN := Vector2(16.0, 120.0)
const COLOR_NAME := Color("ffd166")
const COLOR_SELF := Color("9fd8ff")
const COLOR_TEXT := Color("f2ede0")

## Returns false while a menu is open, so Enter doesn't open chat behind it. Set by GameWorld.
var can_open: Callable = func() -> bool: return true

var _log: VBoxContainer
var _field: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	GameSession.authority.chat_received.connect(_on_chat)
	visible = GameSession.authority.is_online()


func is_typing() -> bool:
	return _field.visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and not is_typing() and event.is_action_pressed("chat") and can_open.call():
		get_viewport().set_input_as_handled()
		_open()


## Opens the chat field (the touch Chat button). Same rules as the Enter key.
func open() -> void:
	if visible and not is_typing() and can_open.call():
		_open()


func _open() -> void:
	_field.text = ""
	_field.visible = true
	_field.grab_focus()
	typing_changed.emit(true)


func _close() -> void:
	if not _field.visible:
		return
	_field.release_focus()
	_field.visible = false
	typing_changed.emit(false)


func _on_submitted(text: String) -> void:
	var message := text.strip_edges()
	var command := StringName(message.substr(1).to_lower())
	if message.begins_with("/") and command in Poses.EMOTES:
		emote_typed.emit(command)
	elif not message.is_empty():
		GameSession.authority.send_chat(message)
	_close()


func _on_field_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_field.accept_event()
		_close()


func _on_chat(_id: String, player_name: String, text: String, is_self: bool) -> void:
	if not is_self:
		Sound.play(&"chat_pop", 0.8)
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(WIDTH, 0.0)
	line.add_theme_font_size_override("normal_font_size", 18)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	line.add_theme_constant_override("outline_size", 6)
	var name_color := COLOR_SELF if is_self else COLOR_NAME
	line.text = "[color=#%s]%s:[/color] [color=#%s]%s[/color]" % [name_color.to_html(false),
		_escape(player_name), COLOR_TEXT.to_html(false), _escape(text)]
	_log.add_child(line)
	while _log.get_child_count() > MAX_LINES:
		var oldest := _log.get_child(0)
		_log.remove_child(oldest)
		oldest.queue_free()
	var tween := line.create_tween()
	tween.tween_interval(LINE_SECONDS)
	tween.tween_property(line, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(line.queue_free)


## Chat is plain text: square brackets must not be read as formatting codes.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


func _build() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.anchor_top = 1.0
	column.anchor_bottom = 1.0
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.offset_left = MARGIN.x
	column.offset_right = MARGIN.x + WIDTH
	column.offset_top = -MARGIN.y
	column.offset_bottom = -MARGIN.y
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	_log = VBoxContainer.new()
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_constant_override("separation", 2)
	column.add_child(_log)
	_field = LineEdit.new()
	_field.visible = false
	_field.max_length = MAX_LENGTH
	_field.placeholder_text = "Say something... (Enter to send, Esc to cancel)"
	_field.custom_minimum_size = Vector2(WIDTH, 40.0)
	_field.add_theme_font_size_override("font_size", 18)
	_field.text_submitted.connect(_on_submitted)
	_field.gui_input.connect(_on_field_input)
	_field.focus_exited.connect(_close)
	column.add_child(_field)
	# Phone browsers: typing happens in a web text box (it brings up the phone keyboard).
	var web_input := WebTextInput.attach(_field, "Say something")
	if web_input != null:
		web_input.confirmed.connect(_on_submitted)
