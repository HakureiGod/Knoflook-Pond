class_name NetworkAuthority
extends GameAuthority
## Online authority: the Colyseus server decides; this forwards intents and turns the server's
## state and messages into GameAuthority signals. All SDK details stay in NetworkClient.
##
## Joining a location room, other players, our position, the world clock, and fishing: the
## server picks the fish and decides bites, hooks and reel fights; our bag and XP come from it
## (`progress`). Selling and travel online arrive in the next steps; until then those requests just
## show a short message.

## Joined the room (or failed to); the online menu waits for one of these.
signal joined()
signal join_failed(message: String)
## The connection was lost or closed.
signal left(reason: String)

const PING_INTERVAL := 2.0
const NOT_YET := "%s online arrives in a coming update."

var net := NetworkClient.new()
var ping_ms := -1
var _players_here := 0
var _others: Dictionary = {}
var _ping_timer := 0.0


func _init() -> void:
	net.connected.connect(_on_connected)
	net.connection_failed.connect(_on_connection_failed)
	net.disconnected.connect(_on_disconnected)
	net.entity_added.connect(_on_entity_added)
	net.entity_changed.connect(_on_entity_changed)
	net.entity_removed.connect(_on_entity_removed)
	net.room_field_changed.connect(_on_room_field_changed)
	net.message_received.connect(_on_message)


## Connects to `endpoint` and joins the room for `new_location_id`.
func join(endpoint: String, player_name: String, guest_key: String, new_location_id: StringName) -> void:
	location_id = new_location_id
	player.location_id = new_location_id
	net.join(endpoint, Protocol.LOCATION_ROOM, LocationSchema.RoomState, [&"players"], {
		"location": String(new_location_id),
		"name": player_name,
		"guestKey": guest_key,
		"protocol": Protocol.VERSION,
	})


func leave() -> void:
	net.leave()


func is_online() -> bool:
	return true


func other_players() -> Dictionary:
	return _others.duplicate()


func online_status() -> String:
	var ping := " · %d ms" % ping_ms if ping_ms >= 0 else ""
	return "Online · %d here%s" % [_players_here, ping]


func tick(delta: float) -> void:
	if not net.is_room_connected():
		return
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = PING_INTERVAL
		net.send(Protocol.PING, {"t": Time.get_ticks_msec()})


func report_position(position: Vector3, yaw: float) -> void:
	net.send(Protocol.MOVE, {"x": position.x, "y": position.y, "z": position.z, "yaw": yaw})


## Only the room we are in, for now (travel online comes in step 6).
func request_travel(new_location_id: StringName) -> void:
	if new_location_id == location_id:
		travel_completed.emit(new_location_id)
	else:
		travel_refused.emit(new_location_id, NOT_YET % "Travelling")


func request_cast(spot_id: StringName, _bait_id: StringName, landing := Vector3.ZERO) -> void:
	net.send(Protocol.CAST, {"spot": String(spot_id), "x": landing.x, "z": landing.z})


func cancel_cast() -> void:
	net.send(Protocol.CANCEL_CAST, {})


## The server times the reaction itself; the reported time is not sent.
func submit_hook(_reaction_ms: int) -> void:
	net.send(Protocol.HOOK, {})


func submit_reel(summary: ReelSummary) -> void:
	net.send(Protocol.REEL, {"toggles": Array(summary.toggle_ticks)})


func request_sell(_fish_uids: Array[int]) -> void:
	EventBus.toast_requested.emit(NOT_YET % "Selling")


func request_buy(_item_id: StringName) -> void:
	EventBus.toast_requested.emit(NOT_YET % "Buying")


func _on_connected(_session_id: String) -> void:
	joined.emit()


func _on_connection_failed(message: String) -> void:
	# The SDK adds " (code 4002)"; players only need the server's sentence.
	join_failed.emit(RegEx.create_from_string(" \\(code -?\\d+\\)$").sub(message, ""))


func _on_disconnected(reason: String) -> void:
	_players_here = 0
	_others.clear()
	left.emit(reason)


func _on_entity_added(collection: StringName, key: String, data: Dictionary) -> void:
	if collection != &"players":
		return
	_players_here += 1
	if key != net.session_id():
		_others[key] = data
		other_player_added.emit(key, data)


func _on_entity_changed(collection: StringName, key: String, data: Dictionary) -> void:
	if collection == &"players" and key != net.session_id():
		_others[key] = data
		other_player_changed.emit(key, data)


func _on_entity_removed(collection: StringName, key: String) -> void:
	if collection != &"players":
		return
	_players_here = maxi(_players_here - 1, 0)
	if key != net.session_id():
		_others.erase(key)
		other_player_removed.emit(key)


func _on_room_field_changed(field: StringName, value: Variant) -> void:
	if field == &"timeOfDay" and (value is float or value is int):
		clock.time_of_day = float(value)


func _on_message(type: String, data: Variant) -> void:
	match type:
		Protocol.PONG:
			if data is Dictionary:
				ping_ms = Time.get_ticks_msec() - int(data.get("t", 0))
		Protocol.MOVE_REJECTED:
			if data is Dictionary:
				position_corrected.emit(Vector3(float(data.get("x", 0)), float(data.get("y", 0)), float(data.get("z", 0))))
		Protocol.PROBE:
			if data is Dictionary:
				net.send(Protocol.PROBE_REPLY, {"t": data.get("t", 0)})
		Protocol.CAST_REFUSED:
			cast_refused.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.BITE:
			var bite := BiteInfo.new()
			if data is Dictionary:
				bite.reaction_window_ms = int(data.get("window_ms", bite.reaction_window_ms))
			bite_started.emit(bite)
		Protocol.BITE_MISSED:
			bite_missed.emit()
		Protocol.REEL_STARTED:
			if data is Dictionary:
				reel_started.emit(ReelChallenge.from_server(data))
		Protocol.PROGRESS:
			if data is Dictionary:
				_apply_progress(data)
		Protocol.CATCH_RESULT:
			if data is Dictionary:
				_on_catch_result(data)
		Protocol.CAUGHT:
			if data is Dictionary:
				other_player_caught.emit(str(data.get("id", "")), str(data.get("name", "")),
					StringName(str(data.get("fish_id", ""))), float(data.get("weight_kg", 0)), int(data.get("rarity", 0)))


## Our bag, coins and XP as the server has them.
func _apply_progress(data: Dictionary) -> void:
	var state := PlayerState.from_dict(data)
	player.inventory = state.inventory
	player.money = state.money
	player.xp = state.xp
	inventory_changed.emit()
	wallet_changed.emit(player.money)
	xp_changed.emit(player.xp)


func _on_catch_result(data: Dictionary) -> void:
	var result := CatchResult.new()
	result.landed = bool(data.get("landed", false))
	if result.landed:
		result.fish_id = StringName(str(data.get("fish_id", "")))
		result.weight_kg = float(data.get("weight_kg", 0))
		result.caught_fish = player.inventory.get_fish(int(data.get("uid", 0)))
		result.released_bag_full = bool(data.get("released_bag_full", false))
		result.xp_gained = int(data.get("xp_gained", 0))
		result.new_level = int(data.get("new_level", 0))
	catch_resolved.emit(result)
	if result.new_level > 0:
		EventBus.level_reached.emit(result.new_level)
