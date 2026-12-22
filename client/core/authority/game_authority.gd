class_name GameAuthority
extends RefCounted
## The one place where outcomes are decided: which fish bites, whether it is landed,
## money, XP, items and cosmetics.
##
## Game features only send intents (the request_/submit_ methods) and react to the signals.
## LocalAuthority decides on this device (offline); NetworkAuthority will forward intents
## to the server (online). Features must not care which one is active.

## A fish is on the line; the player must react within the window.
signal bite_started(bite: BiteInfo)
## The player reacted too late or too early; the fish got away before the reel.
signal bite_missed()
## The fish is hooked; the reel minigame starts with this difficulty and seed.
signal reel_started(challenge: ReelChallenge)
## The catch is decided: landed or lost, with fish and XP.
signal catch_resolved(result: CatchResult)
## The player's inventory changed (read the new contents from `player.inventory`).
signal inventory_changed()
## The player's money changed.
signal wallet_changed(money: int)
## The player's character changed (read `player.appearance`).
signal appearance_changed()
## The player's total XP changed (read the level with ProgressionRules.level_info).
signal xp_changed(total_xp: int)
## The player moved to another location (GameWorld loads it).
signal travel_completed(location_id: StringName)
## A travel request was refused, with a reason to show the player.
signal travel_refused(location_id: StringName, reason: String)
## Online only: another player appeared, moved or left. `data` has name, x, y, z, yaw, color.
signal other_player_added(id: String, data: Dictionary)
signal other_player_changed(id: String, data: Dictionary)
signal other_player_removed(id: String)
## Online only: someone in the room landed a fish (also sent for our own catches).
signal other_player_caught(id: String, player_name: String, fish_id: StringName, weight_kg: float, rarity: int)
## Online only: the server refused a cast (not at a fishing spot, not on water, too far...).
signal cast_refused(reason: String)
## Online only: someone in the room said something (`is_self` for our own messages).
signal chat_received(id: String, player_name: String, text: String, is_self: bool)
## Online only: the server refused our last position and put us back here.
signal position_corrected(position: Vector3)
## Fish were sold: how many, and how many coins they brought in.
signal fish_sold(count: int, coins: int)
## Something was bought (read `player.owned_cosmetics` and `player.money`).
signal item_bought(item_id: StringName)
## A purchase was refused, with a reason to show.
signal buy_refused(reason: String)
## Fishing gear owned or in use changed, or bait was used up (read `player.gear`).
signal gear_changed()
## The weather changed (clear, cloudy, rain or fog).
signal weather_changed(weather: StringName)
## Someone skipped a stone (our own throws too, `is_self`): from where (feet), which way (flat),
## how many skips (0 = plunk), and whether it beat their best (read ours from `player.best_skips`).
signal stone_skipped(id: String, player_name: String, skips: int, from: Vector3, direction: Vector3, is_self: bool, new_best: bool)
## A skip was refused (online: not at the water's edge), with a reason to show.
signal skip_refused(reason: String)
## The props out in this place changed (see placed_props).
signal props_changed()
## Putting a prop down was refused, with a reason to show.
signal prop_refused(reason: String)
## Online: someone else played a note (0 to 7) on an instrument (guitar, ocarina).
signal note_played(id: String, instrument: StringName, index: int)
## The record board arrived (RecordRules.board): the answer to request_records().
signal records_received(board: Dictionary)
## The daily requests changed: a new day began, or one was filled.
signal requests_changed()
## A stall keeper got their fish (the bag, coins and XP have changed already).
signal request_filled(keeper: String, coins: int, xp: int)
signal deliver_refused(reason: String)
## Achievements were earned (they wait in `new_achievements` until shown), or the title changed.
signal achievements_changed()
## Online only: the fishing contest here was announced, began, has new standings or ended (`contest`).
signal contest_changed()
## Online only: the code to play this character on another device, and how long it works.
signal move_code_received(code: String, minutes: int)

## Props out in this place: [{key, prop, owner, x, z, yaw}]. `owner` is a session id online and ""
## offline; is_mine() tells whose. They go back in the owner's bag when the owner leaves.
var placed_props: Array[Dictionary] = []

## The world's time of day. Offline it runs on this device; online the server sets it.
var clock := WorldClock.new()
## The weather now (WeatherRules). Offline it follows the clock; online the server sets it.
var weather: StringName = &"clear"
## Development only (Shift+E at a signpost): lets the next request_travel ignore the level.
## Online, only a server started with KP_DEV_UNLOCKS=1 honours it.
var debug_skip_unlocks := false
## What the player owns: inventory and money. Read it; only the authority changes it.
var player := PlayerState.new()
## The location the player is in (set by request_travel).
var location_id: StringName = &""


## True when outcomes are decided by a server (NetworkAuthority).
func is_online() -> bool:
	return false


## True once `player` holds the real progress. Offline it always does; online the server's first
## `progress` message arrives a moment after joining (wait for inventory_changed until then).
func has_progress() -> bool:
	return true


## A short status for the top bar while online, e.g. "2 online · 35 ms" ("" offline).
func online_status() -> String:
	return ""


## Online only: everyone else in the room right now, id -> data (as in other_player_added).
## Lets a scene that loads after joining catch up on players who were already there.
func other_players() -> Dictionary:
	return {}


## Sets the player's character (checked against data/characters.json).
func request_appearance(_appearance: Appearance) -> void:
	pass


## Online only: says something in the room's chat (the server checks it first).
## Our pose changed (sitting or an emote, "" = standing). Online the server shows it to others.
func request_pose(_pose: StringName) -> void:
	pass


func send_chat(_text: String) -> void:
	pass


## Called every frame by GameSession (for pings and other timed work).
func tick(_delta: float) -> void:
	pass


## Where the local player stands and faces now. Online, this is sent to the server; offline it is
## ignored.
func report_position(_position: Vector3, _yaw: float) -> void:
	pass


## Start fishing at a spot with a bait.
## `landing` is where the bobber came down (the server checks it is water and within reach).
func request_cast(_spot_id: StringName, _bait_id: StringName, _landing := Vector3.ZERO) -> void:
	_not_implemented("request_cast")


## The player reeled in before anything was caught; forget the cast.
func cancel_cast() -> void:
	_not_implemented("cancel_cast")


## The player reacted to a bite after `reaction_ms` milliseconds.
func submit_hook(_reaction_ms: int) -> void:
	_not_implemented("submit_hook")


## The reel minigame finished; the authority replays the presses to decide the catch.
func submit_reel(_summary: ReelSummary) -> void:
	_not_implemented("submit_reel")


## Sell caught fish at the stall the player stands at.
func request_sell(_fish_uids: Array[int]) -> void:
	_not_implemented("request_sell")


## Buy gear or a cosmetic at the shop the player stands at.
func request_buy(_item_id: StringName) -> void:
	_not_implemented("request_buy")


## Use an owned rod or bobber, or a bait the player has (kind "rod", "bobber" or "bait";
## "" bait = none). Answered with gear_changed.
func request_equip(_kind: StringName, _item_id: StringName) -> void:
	_not_implemented("request_equip")


## Skips a stone from `from` (the player's feet) towards `direction`, with the minigame's two
## presses: `angle` in degrees (0 to 45) and `power` (0 to 1). Answered with stone_skipped.
func request_skip(_angle: float, _power: float, _from: Vector3, _direction: Vector3) -> void:
	_not_implemented("request_skip")


## Puts one of the player's props down at (x, z) turned `yaw`; `from` is where the player stands
## (online the server uses its own record). Answered with props_changed or prop_refused.
func request_place_prop(_prop_id: StringName, _x: float, _z: float, _yaw: float, _from: Vector3) -> void:
	_not_implemented("request_place_prop")


## Tells others that the player played note `index` (0 to 7) on the instrument they're holding.
## Offline there's nobody to tell.
func request_note(_index: int) -> void:
	pass


## The day the daily requests are for (RequestRules day number); 0 until known.
var request_day := 0
var _requests: Array[Dictionary] = []


## Moves on to `day`'s requests (nothing happens if it's the same day).
func set_request_day(day: int) -> void:
	if day == request_day:
		return
	request_day = day
	_requests = RequestRules.requests_for(day, ContentDB.request_settings(), ContentDB.all_fish(), ContentDB.fishing_settings())
	requests_changed.emit()


## Today's requests: [{keeper, fish, count, coins, xp}].
func todays_requests() -> Array[Dictionary]:
	return _requests


## What this stall keeper asks for today, or an empty Dictionary.
func request_of(keeper: String) -> Dictionary:
	for request: Dictionary in _requests:
		if request.keeper == keeper:
			return request
	return {}


func is_request_done(keeper: String) -> bool:
	return player.requests_day == request_day and keeper in player.requests_done


## True if the player has everything this keeper asks for today, and hasn't handed it over yet.
func is_request_ready(keeper: String) -> bool:
	var request := request_of(keeper)
	return not request.is_empty() and not is_request_done(keeper) \
		and fish_in_bag(StringName(str(request.fish))) >= int(request.count)


func fish_in_bag(fish_id: StringName) -> int:
	return player.inventory.all_fish().filter(func(f: CaughtFish) -> bool: return f.fish_id == fish_id).size()


## Hands a stall keeper today's fish. Answered with request_filled or deliver_refused.
func request_deliver(_keeper: String) -> void:
	_not_implemented("request_deliver")


## Achievements earned but not announced yet (ids). The game world shows and empties this; it's a
## list because some can be earned before the world is there (progress from before they existed).
var new_achievements: Array[String] = []


## Online only: asks for a code to play this character on another device (move_code_received).
func request_move_code() -> void:
	pass


## Online only: the fishing contest in this place, or {} (see `contest` in docs/protocol.md):
## {phase ("soon", "on" or "over"), kind, ends_at (Time.get_ticks_msec), minutes, rows, rank, value,
## fishers, coins, win, cup}.
var contest: Dictionary = {}


## Wears the title of an earned achievement ("" = no title). Answered with achievements_changed.
func request_title(_achievement_id: String) -> void:
	_not_implemented("request_title")


## Asks for the record board; answered with records_received.
func request_records() -> void:
	_not_implemented("request_records")


## Picks one of the player's own props back up.
func request_pickup_prop(_key: String) -> void:
	_not_implemented("request_pickup_prop")


## True if this placed prop is the player's own.
func is_mine(entry: Dictionary) -> bool:
	return str(entry.get("owner", "")).is_empty()


## The player's props that are out here (their ids).
func props_out() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in placed_props:
		if is_mine(entry):
			out.append(StringName(str(entry.prop)))
	return out


## Move to another location. Answered with travel_completed or travel_refused.
func request_travel(_location_id: StringName) -> void:
	_not_implemented("request_travel")


func _not_implemented(method_name: String) -> void:
	push_error("%s does not implement %s() yet." % [get_script().get_global_name(), method_name])
