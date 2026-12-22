class_name NetworkClient
extends RefCounted
## The only place the game talks to the Colyseus SDK.
##
## The SDK is in beta and may change, so everything SDK-specific stays in this file.
## The rest of the game sees plain Dictionaries and these signals, nothing from Colyseus.
##
## Known SDK issues (0.18.10 with Godot 4.8), worked around here:
## - Room.connected is broken: the SDK's is_connected() clashes with Godot's Object.is_connected().
##   We track the connection state ourselves from the room's signals instead.
## - Colyseus.Callbacks.of() is broken: the SDK's get() clashes with Godot's Object.get().
##   We compare the room state after every state_changed and report differences ourselves.
##
## Usage:
##     var net := NetworkClient.new()
##     net.entity_added.connect(_on_player_added)
##     net.join("ws://localhost:2567", Protocol.LOCATION_ROOM, LocationSchema.RoomState, [&"players"], {...})

## Joined the room. `session_id` identifies this client in the room's collections.
signal connected(session_id: String)
## Could not join (server down, room full, refused).
signal connection_failed(message: String)
## Left the room or lost the connection for good.
signal disconnected(reason: String)
## The connection dropped; the SDK is trying to get it back.
signal connection_dropped()
## The connection came back after a drop.
signal reconnected()
## An entry appeared in a watched collection (e.g. a player joined).
signal entity_added(collection: StringName, key: String, data: Dictionary)
## An entry in a watched collection changed (e.g. a player moved).
signal entity_changed(collection: StringName, key: String, data: Dictionary)
## An entry left a watched collection.
signal entity_removed(collection: StringName, key: String)
## A message the server sent to this client only.
signal message_received(type: String, data: Variant)
## A top-level field of the room state (not a watched collection) changed, e.g. the time of day.
signal room_field_changed(field: StringName, value: Variant)

enum State { IDLE, JOINING, CONNECTED, DROPPED }

var _state := State.IDLE
var _client: Colyseus.Client
var _room: Colyseus.Room
var _watched_collections: Array[StringName] = []
## Last reported contents per watched collection: collection -> {key -> Dictionary}
var _known: Dictionary[StringName, Dictionary] = {}
## Last reported top-level fields that are not watched collections.
var _known_fields: Dictionary = {}
var _session_id := ""


## Connects to `endpoint` and joins (or creates) the room `room_name`.
## `state_type` is the room's schema class (null for a room without state); entries of `collections` are reported via entity_* signals.
func join(endpoint: String, room_name: String, state_type: Variant,
		collections: Array[StringName], options: Dictionary = {}) -> void:
	leave()
	_watched_collections = collections
	_client = Colyseus.Client.new(endpoint)
	_room = _client.join_or_create(room_name, options)
	if _room == null:
		connection_failed.emit("Could not create the connection (is the Colyseus extension loaded?).")
		return
	_state = State.JOINING
	if state_type != null:
		_room.set_state_type(state_type)
	# Each handler checks the signal comes from the current room: a room we already left (for
	# example after a drop) can still send a late `left` that must not touch the new connection.
	var room: Variant = _room
	room.joined.connect(func() -> void:
		if room == _room: _on_joined())
	room.state_changed.connect(func() -> void:
		if room == _room: _on_state_changed())
	room.error.connect(func(code: int, message: String) -> void:
		if room == _room: _on_error(code, message))
	room.left.connect(func(code: int, reason: String) -> void:
		if room == _room: _on_left(code, reason))
	room.dropped.connect(func(code: int, reason: String) -> void:
		if room == _room: _on_dropped(code, reason))
	room.reconnected.connect(func() -> void:
		if room == _room: _on_reconnected())
	room.message_received.connect(func(type: Variant, data: Variant) -> void:
		if room == _room: _on_message(type, data))


## Sends a message to the server. `data` must be a Dictionary, Array, number, string or null.
## While the connection is dropped, the SDK queues messages and sends them after reconnecting.
func send(type: String, data: Variant = null) -> void:
	if _state == State.CONNECTED or _state == State.DROPPED:
		_room.send_message(type, data)


## Leaves the room if connected. Safe to call any time.
func leave() -> void:
	if _room != null and _state != State.IDLE:
		_room.leave()
	_state = State.IDLE
	_room = null
	_known.clear()
	_known_fields.clear()
	_session_id = ""


func is_room_connected() -> bool:
	return _state == State.CONNECTED


## This client's id in the room ("" when not connected).
func session_id() -> String:
	return _session_id


func _on_joined() -> void:
	_state = State.CONNECTED
	_session_id = _room.get_session_id()
	connected.emit(_session_id)


## Compares each watched collection with what was last reported and emits the differences.
func _on_state_changed() -> void:
	var state: Variant = _room.get_state()
	if state == null:
		return
	var snapshot: Dictionary = _plain(state)
	for collection: StringName in _watched_collections:
		var current: Dictionary = snapshot.get(String(collection), {})
		var known: Dictionary = _known.get(collection, {})
		for key: Variant in current:
			var entity_key := str(key)
			var data: Dictionary = current[key]
			if not known.has(entity_key):
				entity_added.emit(collection, entity_key, data)
			elif known[entity_key] != data:
				entity_changed.emit(collection, entity_key, data)
		for key: Variant in known:
			if not current.has(key):
				entity_removed.emit(collection, str(key))
		_known[collection] = current
	for field: Variant in snapshot:
		if StringName(field) in _watched_collections:
			continue
		var value: Variant = snapshot[field]
		if not _known_fields.has(field) or _known_fields[field] != value:
			_known_fields[field] = value
			room_field_changed.emit(StringName(field), value)


func _on_message(type: Variant, data: Variant) -> void:
	message_received.emit(str(type), data)


func _on_error(code: int, message: String) -> void:
	if _state == State.JOINING:
		_state = State.IDLE
		connection_failed.emit("%s (code %d)" % [message, code])
	else:
		push_warning("NetworkClient: room error %d: %s" % [code, message])


func _on_dropped(_code: int, _reason: String) -> void:
	_state = State.DROPPED
	connection_dropped.emit()


func _on_reconnected() -> void:
	_state = State.CONNECTED
	reconnected.emit()


func _on_left(code: int, reason: String) -> void:
	_state = State.IDLE
	_known.clear()
	_known_fields.clear()
	_session_id = ""
	disconnected.emit("%s (code %d)" % [reason, code])


## Converts SDK state objects (schemas, maps, live dictionaries) into plain, independent data.
static func _plain(value: Variant) -> Variant:
	if value is Colyseus.Schema or value is Colyseus.Map:
		return _plain(value.to_dictionary())
	if value is Colyseus.ArraySchema:
		return _plain(value.to_array())
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[str(key)] = _plain(value[key])
		return result
	if value is Array:
		return value.map(func(item: Variant) -> Variant: return _plain(item))
	return value
