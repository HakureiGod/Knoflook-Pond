class_name NetworkAuthority
extends GameAuthority
## Online authority: the Colyseus server decides; this forwards intents and turns the server's
## state and messages into GameAuthority signals. All SDK details stay in NetworkClient.
##
## Joining a location room, other players, our position, the world clock, and fishing: the
## server picks the fish and decides bites, hooks and reel fights; our bag and XP come from it
## (`progress`) and are saved there. Selling happens at the stall (the server checks). If the
## connection drops, it rejoins with the same name and guest key for up to 20 seconds; the bag and
## XP are safe on the server, only a cast in progress is lost. Travel: the server checks the level
## (`travel`), then we leave this room and join the destination's room.

## Joined the room (or failed to); the online menu waits for one of these.
signal joined()
signal join_failed(message: String)
## The connection was lost or closed for good (after reconnecting failed, or by leaving).
signal left(reason: String)
## The connection dropped unexpectedly and reconnecting has started / succeeded.
signal connection_lost()
signal reconnected()

const PING_INTERVAL := 2.0
## How long to keep trying to rejoin after a dropped connection, and how often.
const RECONNECT_SECONDS := 20.0
const RECONNECT_INTERVAL := 2.5

var net := NetworkClient.new()
var ping_ms := -1
var _players_here := 0
var _has_progress := false
var _others: Dictionary = {}
var _ping_timer := 0.0
var _endpoint := ""
var _player_name := ""
var _guest_key := ""
var _leaving := false
var _kicked_reason := ""
var _reconnecting := false
var _reconnect_time_left := 0.0
var _reconnect_timer := 0.0
## While moving to another location's room: where to, and where from (to return on failure).
var _travel_to: StringName = &""
var _travel_from: StringName = &""


func _init() -> void:
	net.connected.connect(_on_connected)
	net.connection_failed.connect(_on_connection_failed)
	net.disconnected.connect(_on_disconnected)
	net.connection_dropped.connect(_on_dropped)
	net.entity_added.connect(_on_entity_added)
	net.entity_changed.connect(_on_entity_changed)
	net.entity_removed.connect(_on_entity_removed)
	net.room_field_changed.connect(_on_room_field_changed)
	net.message_received.connect(_on_message)


## Connects to `endpoint` and joins the room for `new_location_id`.
func join(endpoint: String, player_name: String, guest_key: String, new_location_id: StringName) -> void:
	_endpoint = endpoint
	_player_name = player_name
	_guest_key = guest_key
	_join_room(new_location_id)


func _join_room(new_location_id: StringName) -> void:
	_clear_contest()  # the new room says what's going on there
	if not placed_props.is_empty():  # the new room sends its own list once joined
		placed_props.clear()
		props_changed.emit()
	var endpoint := _endpoint
	var player_name := _player_name
	var guest_key := _guest_key
	location_id = new_location_id
	player.location_id = new_location_id
	net.join(endpoint, Protocol.LOCATION_ROOM, LocationSchema.RoomState, [&"players"], {
		"location": String(new_location_id),
		"name": player_name,
		"guestKey": guest_key,
		"protocol": Protocol.VERSION,
	})


func leave() -> void:
	_leaving = true
	_reconnecting = false
	net.leave()


func is_reconnecting() -> bool:
	return _reconnecting


func has_progress() -> bool:
	return _has_progress


func is_online() -> bool:
	return true


func other_players() -> Dictionary:
	return _others.duplicate()


func online_status() -> String:
	var ping := " · %d ms" % ping_ms if ping_ms >= 0 else ""
	return "%d online%s" % [_players_here, ping]


func tick(delta: float) -> void:
	if _reconnecting:
		_tick_reconnect(delta)
		return
	if not net.is_room_connected():
		return
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = PING_INTERVAL
		net.send(Protocol.PING, {"t": Time.get_ticks_msec()})


func report_position(position: Vector3, yaw: float) -> void:
	net.send(Protocol.MOVE, {"x": position.x, "y": position.y, "z": position.z, "yaw": yaw})


## Asks the server; on `travel_approved` we switch rooms, and travel_completed follows once joined.
func request_travel(new_location_id: StringName) -> void:
	var skip := debug_skip_unlocks
	debug_skip_unlocks = false
	if new_location_id == location_id:
		travel_completed.emit(new_location_id)
	elif String(_travel_to).is_empty():
		net.send(Protocol.TRAVEL, {"location": String(new_location_id), "skip": skip})


func request_cast(spot_id: StringName, _bait_id: StringName, landing := Vector3.ZERO) -> void:
	net.send(Protocol.CAST, {"spot": String(spot_id), "x": landing.x, "z": landing.z})


func cancel_cast() -> void:
	net.send(Protocol.CANCEL_CAST, {})


## The server times the reaction itself; the reported time is not sent.
func submit_hook(_reaction_ms: int) -> void:
	net.send(Protocol.HOOK, {})


func submit_reel(summary: ReelSummary) -> void:
	net.send(Protocol.REEL, {"toggles": Array(summary.toggle_ticks)})


func request_appearance(appearance: Appearance) -> void:
	net.send(Protocol.APPEARANCE, appearance.to_dict())


func send_chat(text: String) -> void:
	net.send(Protocol.CHAT, {"text": text})


func request_sell(fish_uids: Array[int]) -> void:
	net.send(Protocol.SELL, {"uids": Array(fish_uids)})


func request_pose(pose: StringName) -> void:
	net.send(Protocol.POSE, {"pose": String(pose)})


func request_skip(angle: float, power: float, _from: Vector3, direction: Vector3) -> void:
	net.send(Protocol.SKIP, {"angle": angle, "power": power, "dx": direction.x, "dz": direction.z})


func request_place_prop(prop_id: StringName, x: float, z: float, yaw: float, _from: Vector3) -> void:
	net.send(Protocol.PLACE_PROP, {"prop": String(prop_id), "x": x, "z": z, "yaw": yaw})


func request_note(index: int) -> void:
	net.send(Protocol.NOTE, {"n": index})


func request_records() -> void:
	net.send(Protocol.RECORDS, {})


func request_deliver(keeper: String) -> void:
	net.send(Protocol.DELIVER, {"keeper": keeper, "day": request_day})


func request_move_code() -> void:
	net.send(Protocol.MOVE_CODE, {"key": _guest_key})


func request_title(achievement_id: String) -> void:
	net.send(Protocol.TITLE, {"title": achievement_id})


func request_pickup_prop(key: String) -> void:
	net.send(Protocol.PICKUP_PROP, {"key": key})


func is_mine(entry: Dictionary) -> bool:
	return str(entry.get("owner", "")) == net.session_id()


func request_buy(item_id: StringName) -> void:
	net.send(Protocol.BUY, {"item": String(item_id)})


func request_equip(kind: StringName, item_id: StringName) -> void:
	net.send(Protocol.EQUIP, {"kind": String(kind), "item": String(item_id)})


func _on_connected(_session_id: String) -> void:
	if not String(_travel_to).is_empty():
		var arrived := _travel_to
		_travel_to = &""
		OnlineIdentity.remember_location(arrived)
		travel_completed.emit(arrived)
	elif _reconnecting:
		_reconnecting = false
		reconnected.emit()
	else:
		joined.emit()


func _on_connection_failed(message: String) -> void:
	if not String(_travel_to).is_empty():
		# The destination refused us after all: say why and go back to where we were.
		var refused_at := _travel_to
		_travel_to = &""
		travel_refused.emit(refused_at, _clean_error(message))
		location_id = _travel_from
		player.location_id = _travel_from
		_start_reconnecting()
		return
	if _reconnecting:
		return  # the next attempt follows in _tick_reconnect
	# The SDK adds " (code 4002)"; players only need the server's sentence.
	join_failed.emit(_clean_error(message))


## The SDK adds " (code 4002)"; players only need the server's sentence.
func _clean_error(message: String) -> String:
	return RegEx.create_from_string(" \\(code -?\\d+\\)$").sub(message, "")


func _on_disconnected(reason: String) -> void:
	_players_here = 0
	for id: String in _others.keys():
		other_player_removed.emit(id)
	_others.clear()
	if _leaving:
		left.emit(reason)
		return
	# Whatever cast was going on is gone on the server; let the fishing screen reset.
	cast_refused.emit("Connection lost.")
	catch_resolved.emit(CatchResult.new())
	if not _kicked_reason.is_empty():
		left.emit(_kicked_reason)
	elif not _reconnecting:
		_start_reconnecting()
		connection_lost.emit()


func _start_reconnecting() -> void:
	_reconnecting = true
	_reconnect_time_left = RECONNECT_SECONDS
	_reconnect_timer = 0.5


## The SDK reports a drop and would retry on its own (native only, and only while the room still
## exists). We use one way for every case instead: drop that connection and rejoin ourselves, which
## also works on the web and after a server restart. The server keeps the bag and XP either way.
func _on_dropped() -> void:
	net.leave()
	_on_disconnected("The connection dropped.")


func _tick_reconnect(delta: float) -> void:
	_reconnect_time_left -= delta
	if _reconnect_time_left <= 0.0:
		_reconnecting = false
		left.emit("Couldn't reconnect to the server.")
		return
	_reconnect_timer -= delta
	if _reconnect_timer <= 0.0 and not net.is_room_connected():
		_reconnect_timer = RECONNECT_INTERVAL
		_join_room(location_id)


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
	elif field == &"requestDay" and (value is float or value is int):
		set_request_day(int(value))
	elif field == &"weather" and value is String and StringName(value) != weather:
		weather = StringName(value)
		weather_changed.emit(weather)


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
		Protocol.SOLD:
			if data is Dictionary:
				fish_sold.emit(int(data.get("count", 0)), int(data.get("coins", 0)))
		Protocol.SELL_REFUSED:
			EventBus.toast_requested.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.BOUGHT:
			if data is Dictionary:
				item_bought.emit(StringName(str(data.get("item", ""))))
		Protocol.BUY_REFUSED:
			buy_refused.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.TRAVEL_APPROVED:
			if data is Dictionary:
				_switch_room(StringName(str(data.get("location", ""))))
		Protocol.TRAVEL_REFUSED:
			if data is Dictionary:
				travel_refused.emit(StringName(str(data.get("location", ""))), str(data.get("reason", "")))
		Protocol.CHAT:
			if data is Dictionary:
				var id := str(data.get("id", ""))
				chat_received.emit(id, str(data.get("name", "")), str(data.get("text", "")), id == net.session_id())
		Protocol.CHAT_REFUSED:
			if data is Dictionary:
				EventBus.toast_requested.emit(str(data.get("reason", "")))
		Protocol.KICKED:
			_kicked_reason = str((data as Dictionary).get("reason", "Disconnected.")) if data is Dictionary else "Disconnected."
		Protocol.PROPS:
			placed_props.clear()
			var list: Variant = (data as Dictionary).get("list", []) if data is Dictionary else []
			if list is Array:
				for entry: Variant in list:
					if entry is Dictionary:
						placed_props.append({"key": str(entry.get("key", "")), "prop": StringName(str(entry.get("prop", ""))),
							"owner": str(entry.get("owner", "")), "x": float(entry.get("x", 0)), "z": float(entry.get("z", 0)),
							"yaw": float(entry.get("yaw", 0))})
			props_changed.emit()
		Protocol.NOTE:
			if data is Dictionary:
				note_played.emit(str(data.get("id", "")), StringName(str(data.get("instrument", ""))), int(data.get("n", 0)))
		Protocol.RECORDS:
			if data is Dictionary:
				records_received.emit(data)
		Protocol.DELIVERED:
			if data is Dictionary:
				request_filled.emit(str(data.get("keeper", "")), int(data.get("coins", 0)), int(data.get("xp", 0)))
				if int(data.get("new_level", 0)) > 0:
					EventBus.level_reached.emit(int(data.get("new_level", 0)))
		Protocol.DELIVER_REFUSED:
			deliver_refused.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.MOVE_CODE:
			if data is Dictionary:
				move_code_received.emit(str(data.get("code", "")), int(data.get("minutes", 10)))
		Protocol.CONTEST:
			if data is Dictionary:
				_on_contest(data)
		Protocol.ACHIEVED:
			var ids: Variant = (data as Dictionary).get("ids", []) if data is Dictionary else []
			if ids is Array:
				for id: Variant in ids:
					new_achievements.append(str(id))
			# achievements_changed follows with the new progress
		Protocol.PROP_REFUSED:
			prop_refused.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.SKIPPED:
			if data is Dictionary:
				var skipper := str(data.get("id", ""))
				stone_skipped.emit(skipper, str(data.get("name", "")), int(data.get("skips", 0)),
					Vector3(float(data.get("x", 0)), float(data.get("y", 0)), float(data.get("z", 0))),
					Vector3(float(data.get("dx", 0)), 0.0, float(data.get("dz", 1))).normalized(),
					skipper == net.session_id(), bool(data.get("new_best", false)))
		Protocol.SKIP_REFUSED:
			skip_refused.emit(str((data as Dictionary).get("reason", "")) if data is Dictionary else "")
		Protocol.CAUGHT:
			if data is Dictionary:
				other_player_caught.emit(str(data.get("id", "")), str(data.get("name", "")),
					StringName(str(data.get("fish_id", ""))), float(data.get("weight_kg", 0)), int(data.get("rarity", 0)))


## Leaves this location's room for `destination`'s (the server approved the trip).
func _switch_room(destination: StringName) -> void:
	if destination.is_empty():
		return
	_travel_from = location_id
	_travel_to = destination
	_players_here = 0
	for id: String in _others.keys():
		other_player_removed.emit(id)
	_others.clear()
	_join_room(destination)  # leaves the current room first


func _on_contest(data: Dictionary) -> void:
	var rows: Array = []
	if data.get("rows") is Array:
		for row: Variant in data.rows:
			if row is Dictionary:
				rows.append({"name": str(row.get("name", "")), "value": float(row.get("value", 0)), "mine": bool(row.get("mine", false))})
	var phase := str(data.get("phase", ""))
	var left := ContestPanel.RESULT_SECONDS if phase == "over" else float(data.get("left", 0))
	contest = {"phase": phase, "kind": str(data.get("kind", "")), "rows": rows,
		"ends_at": Time.get_ticks_msec() + int(left * 1000.0), "minutes": roundi(float(data.get("minutes", 0))),
		"rank": int(data.get("rank", 0)), "value": float(data.get("value", 0)), "fishers": int(data.get("fishers", 0)),
		"coins": int(data.get("coins", 0)), "win": bool(data.get("win", false)),
		"cup": bool(data.get("cup", false))}
	contest_changed.emit()


func _clear_contest() -> void:
	if not contest.is_empty():
		contest = {}
		contest_changed.emit()


## Our bag, coins and XP as the server has them.
func _apply_progress(data: Dictionary) -> void:
	var state := PlayerState.from_dict(data)
	_has_progress = true
	player.inventory = state.inventory
	player.money = state.money
	player.xp = state.xp
	player.best_skips = state.best_skips
	player.journal = state.journal
	player.owned_cosmetics = state.owned_cosmetics
	player.owned_props = state.owned_props
	player.requests_day = state.requests_day
	player.requests_done = state.requests_done
	player.stats = state.stats
	player.achievements = state.achievements
	player.title = state.title
	var gear_changes := state.gear.to_dict() != player.gear.to_dict()
	player.gear = state.gear
	var appearance_changes := (state.appearance == null) != (player.appearance == null) \
		or (state.appearance != null and not state.appearance.equals(player.appearance))
	player.appearance = state.appearance
	inventory_changed.emit()
	wallet_changed.emit(player.money)
	xp_changed.emit(player.xp)
	if appearance_changes:
		appearance_changed.emit()
	if gear_changes:
		gear_changed.emit()
	requests_changed.emit()
	achievements_changed.emit()


func _on_catch_result(data: Dictionary) -> void:
	var result := CatchResult.new()
	result.landed = bool(data.get("landed", false))
	if result.landed:
		result.fish_id = StringName(str(data.get("fish_id", "")))
		result.weight_kg = float(data.get("weight_kg", 0))
		result.caught_fish = player.inventory.get_fish(int(data.get("uid", 0)))
		result.released_bag_full = bool(data.get("released_bag_full", false))
		result.new_species = bool(data.get("new_species", false))
		result.new_record = bool(data.get("new_record", false))
		result.xp_gained = int(data.get("xp_gained", 0))
		result.new_level = int(data.get("new_level", 0))
	catch_resolved.emit(result)
	if result.new_level > 0:
		EventBus.level_reached.emit(result.new_level)
