extends Control
## Milestone 0 connection test: every connected player is a dot in the square.
## Move with the arrow keys or by clicking. Throwaway: deleted after Milestone 0.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const ROOM_NAME := "spike_room"
## Must match AREA on the server.
const AREA_SIZE := 400.0
## Units per second.
const MOVE_SPEED := 200.0
## Seconds between position messages while moving (10 per second).
const SEND_INTERVAL := 0.1
const PING_INTERVAL := 1.0
## How quickly other players' dots catch up with their latest position. Higher = snappier.
const REMOTE_SMOOTHING := 12.0
## If the server's idea of our position is this far from ours, trust the server.
const RECONCILE_DISTANCE := 80.0
const DOT_RADIUS := 8.0
const MY_COLOR := Color("ffd166")

@onready var _endpoint: LineEdit = %Endpoint
@onready var _player_name: LineEdit = %PlayerName
@onready var _connect_button: Button = %ConnectButton
@onready var _back_button: Button = %BackButton
@onready var _status: Label = %Status
@onready var _area: Control = %Area

var _net := NetworkClient.new()
## key -> {"name": String, "target": Vector2, "shown": Vector2}
var _players: Dictionary[String, Dictionary] = {}
var _my_position := Vector2.ZERO
var _click_target := Vector2.ZERO
var _has_click_target := false
var _moved_since_send := false
var _send_timer := 0.0
var _ping_timer := 0.0
var _ping_ms := -1


func _ready() -> void:
	_player_name.text = "Player-%d" % randi_range(100, 999)
	_connect_button.pressed.connect(_on_connect_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_area.draw.connect(_draw_area)
	_area.gui_input.connect(_on_area_input)
	_net.connected.connect(_on_connected)
	_net.connection_failed.connect(_on_connection_failed)
	_net.disconnected.connect(_on_disconnected)
	_net.entity_added.connect(_on_player_added)
	_net.entity_changed.connect(_on_player_changed)
	_net.entity_removed.connect(_on_player_removed)
	_net.message_received.connect(_on_message)
	_status.text = "Not connected. Start the server, then press Connect."


func _exit_tree() -> void:
	_net.leave()


func _process(delta: float) -> void:
	if not _net.is_room_connected():
		return
	_move_local(delta)
	_smooth_remote(delta)

	_send_timer += delta
	if _moved_since_send and _send_timer >= SEND_INTERVAL:
		_net.send("move", {"x": _my_position.x, "y": _my_position.y})
		_moved_since_send = false
		_send_timer = 0.0

	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL:
		_ping_timer = 0.0
		_net.send("ping", {"t": Time.get_ticks_msec()})

	_status.text = "Connected as %s · %d online · ping %s" % [
		_player_name.text, _players.size(), "..." if _ping_ms < 0 else "%d ms" % _ping_ms]
	_area.queue_redraw()


func _move_local(delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction != Vector2.ZERO:
		_has_click_target = false
	elif _has_click_target:
		var to_target := _click_target - _my_position
		if to_target.length() < 2.0:
			_has_click_target = false
		else:
			direction = to_target.normalized()
	if direction == Vector2.ZERO:
		return
	_my_position = (_my_position + direction * MOVE_SPEED * delta).clamp(Vector2.ZERO, Vector2.ONE * AREA_SIZE)
	_moved_since_send = true


func _smooth_remote(delta: float) -> void:
	var weight: float = 1.0 - exp(-REMOTE_SMOOTHING * delta)
	for key: String in _players:
		var player: Dictionary = _players[key]
		player.shown = (player.shown as Vector2).lerp(player.target, weight)


func _draw_area() -> void:
	var font := ThemeDB.fallback_font
	_area.draw_rect(Rect2(Vector2.ZERO, Vector2.ONE * AREA_SIZE), Color("1d3b35"))
	_area.draw_rect(Rect2(Vector2.ZERO, Vector2.ONE * AREA_SIZE), Color("6fa58f"), false, 2.0)
	for key: String in _players:
		var player: Dictionary = _players[key]
		var is_me: bool = key == _net.session_id()
		var position: Vector2 = _my_position if is_me else player.shown
		var color: Color = MY_COLOR if is_me else Color.from_hsv(float(key.hash() % 360) / 360.0, 0.55, 0.95)
		_area.draw_circle(position, DOT_RADIUS, color)
		_area.draw_string(font, position + Vector2(-40, -14), str(player.name),
			HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color.WHITE)


func _on_area_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_click_target = click.position.clamp(Vector2.ZERO, Vector2.ONE * AREA_SIZE)
		_has_click_target = true


func _on_connect_pressed() -> void:
	if _net.is_room_connected():
		_net.leave()
		_on_disconnected("left")
		return
	_status.text = "Connecting to %s ..." % _endpoint.text
	_net.join(_endpoint.text, ROOM_NAME, SpikeSchema.RoomState, [&"players"], {"name": _player_name.text})


func _on_back_pressed() -> void:
	_net.leave()
	get_tree().change_scene_to_file(BOOT_SCENE)


func _on_connected(_session_id: String) -> void:
	_connect_button.text = "Disconnect"


func _on_connection_failed(message: String) -> void:
	_status.text = "Could not connect: %s" % message


func _on_disconnected(reason: String) -> void:
	_players.clear()
	_ping_ms = -1
	_connect_button.text = "Connect"
	_status.text = "Disconnected: %s" % reason
	_area.queue_redraw()


func _on_player_added(_collection: StringName, key: String, data: Dictionary) -> void:
	var position := Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	_players[key] = {"name": data.get("name", "?"), "target": position, "shown": position}
	if key == _net.session_id():
		_my_position = position


func _on_player_changed(_collection: StringName, key: String, data: Dictionary) -> void:
	if not _players.has(key):
		return
	var position := Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	_players[key].target = position
	if key == _net.session_id() and position.distance_to(_my_position) > RECONCILE_DISTANCE:
		_my_position = position  # the server rejected our moves; go back to where it says we are


func _on_player_removed(_collection: StringName, key: String) -> void:
	_players.erase(key)


func _on_message(type: String, data: Variant) -> void:
	if type == "pong" and data is Dictionary:
		_ping_ms = Time.get_ticks_msec() - int(data.get("t", 0))
