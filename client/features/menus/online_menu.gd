extends Control
## "Play online": pick a name and a server, then join. On success GameSession switches to the
## NetworkAuthority and the game world loads; on failure the server's reason is shown.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const GAME_WORLD_SCENE := "res://features/world/game_world.tscn"
const START_LOCATION := &"forest_pond"

var _identity: OnlineIdentity
var _authority: NetworkAuthority
var _name_edit: LineEdit
var _server_edit: LineEdit
var _public_button: Button
var _connect_button: Button
var _test_guest: CheckBox
var _join_key := ""
var _status: Label
## The part for a code from another device (hidden until asked for).
var _code_button: Button
var _code_row: HBoxContainer
var _code_edit: LineEdit
var _use_code_button: Button
var _swap_button: Button
var _mover: NetworkClient


func _ready() -> void:
	_identity = OnlineIdentity.load_or_create()
	_build()
	_name_edit.text = _identity.player_name
	_server_edit.text = _identity.server
	_show_swap_button()
	var public := OnlineIdentity.public_server()
	_public_button.visible = not public.is_empty()
	if _identity.server == public and not public.is_empty():
		_status.text = "Join to play with everyone on the shared server."
	elif OnlineIdentity.page_is_secure():
		_status.text = "Type the address of a secure server (wss://...)."
	else:
		_status.text = "Start the server on this PC first (server/start_server.bat)."


func _connect() -> void:
	_identity.player_name = _name_edit.text.strip_edges()
	_identity.server = OnlineIdentity.normalize_address(_server_edit.text)
	var problem := OnlineIdentity.address_problem(_identity.server, OnlineIdentity.page_is_secure())
	if not problem.is_empty():
		_status.text = problem
		return
	_server_edit.text = _identity.server
	_identity.save()
	_connect_button.disabled = true
	_status.text = "Connecting to %s..." % _identity.server
	_authority = NetworkAuthority.new()
	_authority.joined.connect(_on_joined, CONNECT_ONE_SHOT)
	_authority.join_failed.connect(_on_join_failed, CONNECT_ONE_SHOT)
	var key := _identity.guest_key
	if _test_guest.button_pressed:
		key = Crypto.new().generate_random_bytes(24).hex_encode()  # this window only, not saved
	_join_key = key
	var start := StringName(_identity.last_location) if ContentDB.location(StringName(_identity.last_location)) != null else START_LOCATION
	_authority.join(_identity.server, _identity.player_name, key, start)


## Trades the typed code for the character on the other device.
func _use_code() -> void:
	var code := _code_edit.text.strip_edges()
	if code.is_empty():
		_status.text = "Type the code first. Get it on your other device: Settings > Play on another device."
		return
	var server := OnlineIdentity.normalize_address(_server_edit.text)
	var problem := OnlineIdentity.address_problem(server, OnlineIdentity.page_is_secure())
	if not problem.is_empty():
		_status.text = problem
		return
	_use_code_button.disabled = true
	_status.text = "Checking the code..."
	_mover = NetworkClient.new()
	_mover.connection_failed.connect(func(message: String) -> void:
		_use_code_button.disabled = false
		_status.text = RegEx.create_from_string(" \\(code -?\\d+\\)$").sub(message, ""))
	_mover.message_received.connect(_on_moved)
	_mover.join(server, Protocol.MOVE_ROOM, null, [], {"protocol": Protocol.VERSION, "code": code})


func _on_moved(type: String, data: Variant) -> void:
	if type != Protocol.MOVED or not data is Dictionary or str(data.get("key", "")).length() < 16:
		return
	_mover.leave()
	_identity.server = OnlineIdentity.normalize_address(_server_edit.text)
	_identity.take_over(str(data.get("name", "")), str(data.key), str(data.get("location", START_LOCATION)))
	_identity.save()
	_name_edit.text = _identity.player_name
	_use_code_button.disabled = false
	_code_edit.text = ""
	_code_row.visible = false
	_code_button.visible = true
	_show_swap_button()
	_status.text = "It worked! This device now plays as %s too. Press Join." % _identity.player_name


## Back to the character this device had before the code (and the other way round).
func _swap_character() -> void:
	_identity.swap_back()
	_identity.save()
	_name_edit.text = _identity.player_name
	_show_swap_button()
	_status.text = "You're %s again. Press Join." % _identity.player_name


func _show_swap_button() -> void:
	_swap_button.visible = not _identity.previous.is_empty()
	_swap_button.text = "Switch to %s" % _identity.previous.get("name", "")


func _on_joined() -> void:
	GameSession.go_online(_authority)
	get_tree().change_scene_to_file(GAME_WORLD_SCENE)


func _on_join_failed(message: String) -> void:
	# Last time's location may be locked again (or gone): start at the first location instead.
	if _authority != null and _authority.location_id != START_LOCATION:
		_status.text = "Joining %s instead..." % ContentDB.location(START_LOCATION).display_name
		_authority.join_failed.connect(_on_join_failed, CONNECT_ONE_SHOT)
		_authority.join(_identity.server, _identity.player_name, _join_key, START_LOCATION)
		return
	_authority = null
	_connect_button.disabled = false
	_status.text = "Couldn't join: %s" % message


func _use_public() -> void:
	_server_edit.text = OnlineIdentity.public_server()
	_status.text = "Join to play with everyone on the shared server."


func _back() -> void:
	if _authority != null:
		_authority.leave()
	get_tree().change_scene_to_file(BOOT_SCENE)


func _build() -> void:
	var background := ColorRect.new()
	background.color = Color("1f2a30")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(460, 0)
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	column.add_child(_label("Play online", 32))
	column.add_child(_label("Your name (3 to 16 letters, numbers or spaces)", 18))
	_name_edit = _line_edit("Sleepy Carp")
	_name_edit.max_length = 16
	column.add_child(_name_edit)
	WebTextInput.attach(_name_edit, "Your name (3 to 16 letters, numbers or spaces)")
	column.add_child(_label("Server", 18))
	_server_edit = _line_edit(OnlineIdentity.DEFAULT_SERVER)
	column.add_child(_server_edit)
	WebTextInput.attach(_server_edit, "Server address")
	_public_button = _button("Use the shared server", _use_public)
	_public_button.custom_minimum_size = Vector2(0, 40)
	_public_button.add_theme_font_size_override("font_size", 16)
	column.add_child(_public_button)
	_code_button = _button("I have a code from another device", func() -> void:
		_code_button.visible = false
		_code_row.visible = true)
	_code_button.custom_minimum_size = Vector2(0, 40)
	_code_button.add_theme_font_size_override("font_size", 16)
	column.add_child(_code_button)
	_code_row = HBoxContainer.new()
	_code_row.add_theme_constant_override("separation", 12)
	_code_row.visible = false
	column.add_child(_code_row)
	_code_edit = _line_edit("ABCD-2345")
	_code_edit.max_length = 12
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_row.add_child(_code_edit)
	WebTextInput.attach(_code_edit, "The code from your other device")
	_code_edit.text_submitted.connect(func(_text: String) -> void: _use_code())
	_use_code_button = _button("Use code", _use_code)
	_code_row.add_child(_use_code_button)
	_swap_button = _button("", _swap_character)
	_swap_button.custom_minimum_size = Vector2(0, 40)
	_swap_button.add_theme_font_size_override("font_size", 16)
	column.add_child(_swap_button)
	# Development only: a second game window on the same PC needs its own guest.
	_test_guest = CheckBox.new()
	_test_guest.text = "New test guest (for a second window on this PC)"
	_test_guest.add_theme_font_size_override("font_size", 16)
	_test_guest.visible = OS.is_debug_build()
	column.add_child(_test_guest)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_connect_button = _button("Join", _connect)
	buttons.add_child(_connect_button)
	buttons.add_child(_button("Back", _back))
	_status = _label("", 18)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("e8e2d0"))
	column.add_child(_status)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _connect())


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	return label


func _line_edit(placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(0, 44)
	edit.add_theme_font_size_override("font_size", 20)
	return edit


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(140, 48)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(on_pressed)
	return button
