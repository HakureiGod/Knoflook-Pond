class_name LocalAuthority
extends GameAuthority
## Offline authority: decides outcomes on this device, using the same rules the server will use.
##
## Casting: after request_cast(), it secretly picks the fish and a bite time, then announces only
## that something bites (bite_started). Hooking within the reaction window starts the reel
## minigame (reel_started, with a difficulty for the fish's rarity and a random seed); otherwise
## the fish swims off (bite_missed) and another one comes later. When the minigame ends, the
## recorded presses are replayed with ReelSim to decide landed or lost (catch_resolved).
## Landed fish go into player.inventory and earn XP (ProgressionRules); request_sell turns them
## into money (EconomyRules).
## request_buy buys clothes (CosmeticRules) and fishing gear (GearRules); request_appearance only
## allows owned clothes. Gear changes fishing: bait sets the bite wait and rare-fish chances when
## casting and one is used up when a fish is hooked; the bobber lengthens the hook window; the rod
## makes the reel fight easier; bag upgrades raise the bag size.

enum CastState { NONE, WAITING, BITING, REELING }

## Allowance for a fight reported a little faster than real time (frame timing, network).
const REEL_TIME_TOLERANCE_MS := 400
## How long after the longest possible fight we stop waiting for a result.
const REEL_TIMEOUT_EXTRA_SECONDS := 5.0

var rng := RandomNumberGenerator.new()
## Picked when the game starts, so every session has its own weather.
var weather_seed := 1

var _cast_state := CastState.NONE
## Goes up with every cast or cancel, so timers from an older cast know to do nothing.
var _cast_id := 0
var _spot_id: StringName
var _fish: FishDef
var _weight := 0.0
var _bite_started_ms := -1
var _challenge: ReelChallenge
var _reel_started_ms := -1
## The bait in use when the current cast started ("" = none).
var _cast_bait: StringName = &""


var _next_prop_key := 0
var _day_check := 0.0

func _init() -> void:
	rng.randomize()
	weather_seed = rng.randi_range(1, 0x7FFFFFFF)
	weather = WeatherRules.weather_at(weather_seed, clock.total_hours, ContentDB.weather_settings())
	player.inventory.capacity = ContentDB.fishing_settings().bag_capacity
	player.ensure_starters(ContentDB.cosmetic_options())
	player.gear.ensure_starters(ContentDB.gear_options())
	set_request_day(RequestRules.day_number(Time.get_date_dict_from_system()))


## Follows the clock's weather (the game world moves the clock forward), and this device's calendar
## for the daily requests.
func tick(delta: float) -> void:
	_day_check -= delta
	if _day_check <= 0.0:
		_day_check = 5.0
		set_request_day(RequestRules.day_number(Time.get_date_dict_from_system()))
	var now := WeatherRules.weather_at(weather_seed, clock.total_hours, ContentDB.weather_settings())
	if now != weather:
		weather = now
		weather_changed.emit(weather)


func request_appearance(appearance: Appearance) -> void:
	if not ContentDB.character_options().is_valid(appearance):
		return
	for slot: StringName in ContentDB.cosmetic_options().slot_ids():
		if not CosmeticRules.can_wear(appearance.worn(slot), slot, player.owned_cosmetics, ContentDB.cosmetic_options()):
			return
	player.appearance = appearance.duplicate_appearance()
	appearance_changed.emit()


## Replaces the player's progress with saved data (GameSession does this at start).
func restore_player(state: PlayerState) -> void:
	cancel_cast()
	# A bag never shrinks below the starting size, even if the data's starting size went up.
	state.inventory.capacity = maxi(state.inventory.capacity, ContentDB.fishing_settings().bag_capacity)
	state.ensure_starters(ContentDB.cosmetic_options())
	state.gear.ensure_starters(ContentDB.gear_options())
	state.inventory.capacity = maxi(state.inventory.capacity,
		GearRules.bag_capacity(ContentDB.fishing_settings(), state.gear, ContentDB.gear_options()))
	player = state
	_award_achievements()
	inventory_changed.emit()
	wallet_changed.emit(player.money)
	xp_changed.emit(player.xp)
	appearance_changed.emit()
	gear_changed.emit()
	requests_changed.emit()


## Rolls the luck and counts the skips (SkipRules). Offline we trust that the player stands at the
## water's edge.
func request_skip(angle: float, power: float, from: Vector3, direction: Vector3) -> void:
	var skips := SkipRules.skips(clampf(angle, 0.0, SkipRules.MAX_ANGLE), clampf(power, 0.0, 1.0), rng.randi_range(-1, 1))
	var new_best := skips > player.best_skips
	if new_best:
		player.best_skips = skips
		_award_achievements()
	stone_skipped.emit("", "", skips, from, direction, true, new_best)


## Hands over today's fish (the same rules as the server). Offline we trust that the player stands
## at the stall.
func request_deliver(keeper: String) -> void:
	var request := request_of(keeper)
	if request.is_empty():
		return
	if is_request_done(keeper):
		deliver_refused.emit("You already helped here today.")
		return
	var bag := player.inventory.all_fish().map(func(f: CaughtFish) -> Dictionary:
		return {"uid": f.uid, "fish_id": String(f.fish_id), "weight_kg": f.weight_kg})
	var uids := RequestRules.hand_over(bag, str(request.fish), int(request.count))
	if uids.is_empty():
		deliver_refused.emit("You don't have enough of them yet.")
		return
	player.inventory.remove(uids)
	var settings := ContentDB.fishing_settings()
	var level_before := ProgressionRules.level_for(player.xp, settings)
	player.money += int(request.coins)
	player.xp += int(request.xp)
	if player.requests_day != request_day:
		player.requests_day = request_day
		player.requests_done.clear()
	player.requests_done.append(keeper)
	player.add_stat("requests")
	_award_achievements()
	inventory_changed.emit()
	wallet_changed.emit(player.money)
	xp_changed.emit(player.xp)
	requests_changed.emit()
	request_filled.emit(keeper, int(request.coins), int(request.xp))
	var level_after := ProgressionRules.level_for(player.xp, settings)
	if level_after > level_before:
		EventBus.level_reached.emit(level_after)


func request_title(achievement_id: String) -> void:
	if achievement_id.is_empty() or achievement_id in player.achievements:
		player.title = achievement_id
		achievements_changed.emit()


## Hands out every achievement reached by now, with its reward (the same as the server's
## awardAchievements). Called after everything that can count.
func _award_achievements() -> void:
	var list := ContentDB.achievements()
	var earned := AchievementRules.newly_earned(list.all, player.achievement_facts(), player.achievements, ContentDB.all_fish())
	player.achievements.append_array(earned)
	for id: String in player.achievements:
		var reward: StringName = list.get_one(id).get("reward", &"")
		if not reward.is_empty() and not reward in player.owned_cosmetics:
			player.owned_cosmetics.append(reward)
	if not earned.is_empty():
		new_achievements.append_array(earned)
		achievements_changed.emit()


## Offline the board holds just this player.
func request_records() -> void:
	var order: Array = ContentDB.all_fish().map(func(f: FishDef) -> String: return String(f.id))
	var me := {"name": "You", "best_skips": player.best_skips, "journal": player.journal.to_dict()}
	records_received.emit(RecordRules.board([me], order, 0))


## Offline the player is alone: the same rules as the server, plus no props in the water.
func request_place_prop(prop_id: StringName, x: float, z: float, yaw: float, from: Vector3) -> void:
	var nearest := INF
	for entry: Dictionary in placed_props:
		nearest = minf(nearest, Vector2(float(entry.x), float(entry.z)).distance_to(Vector2(x, z)))
	var reason := "Play it instead (Props > Play)." if ContentDB.prop_catalog().item(prop_id).get("instrument", false) else ""
	if reason.is_empty():
		reason = PropRules.place_refusal(String(prop_id), player.owned_props, props_out(),
			Vector2(x, z).distance_to(Vector2(from.x, from.z)), nearest)
	if reason.is_empty():
		var map := WaterMap.load_for(location_id)
		if map != null and map.is_water(x, z):
			reason = "It can't go there."
	if not reason.is_empty():
		prop_refused.emit(reason)
		return
	_next_prop_key += 1
	placed_props.append({"key": "p%d" % _next_prop_key, "prop": prop_id, "owner": "", "x": x, "z": z, "yaw": yaw})
	props_changed.emit()


func request_pickup_prop(key: String) -> void:
	for i: int in placed_props.size():
		if placed_props[i].key == key:
			placed_props.remove_at(i)
			props_changed.emit()
			return


## Travel needs a built location and a high enough level. In development builds GameWorld can
## set debug_skip_unlocks for one request (Shift+E) to try locked places early.
func request_travel(new_location_id: StringName) -> void:
	var reason := TravelRules.refusal_reason(new_location_id, player.xp, ContentDB.fishing_settings(),
		debug_skip_unlocks)
	debug_skip_unlocks = false
	if not reason.is_empty():
		travel_refused.emit(new_location_id, reason)
		return
	cancel_cast()
	var moved := new_location_id != location_id
	location_id = new_location_id
	player.location_id = new_location_id
	if moved and not placed_props.is_empty():  # props stay behind: back in the bag
		placed_props.clear()
		props_changed.emit()
	travel_completed.emit(new_location_id)


func request_cast(spot_id: StringName, _bait_id: StringName, _landing := Vector3.ZERO) -> void:
	_cast_id += 1
	_spot_id = spot_id
	_cast_state = CastState.WAITING
	_schedule_bite(_cast_id)


func cancel_cast() -> void:
	_cast_id += 1
	_cast_state = CastState.NONE


func submit_hook(_reaction_ms: int) -> void:
	if _cast_state != CastState.BITING:
		return
	# Offline we measure the reaction ourselves. The server will do the same with its own clock
	# (plus a little allowance for network delay) and never trust the reported time.
	var measured := Time.get_ticks_msec() - _bite_started_ms
	if measured < 0 or measured > _hook_window_ms():
		_miss(_cast_id)
		return
	_cast_state = CastState.REELING
	var base := ContentDB.fishing_settings().reel_for(_fish.rarity).with_seed(rng.randi())
	_challenge = GearRules.reel_challenge(base, ContentDB.gear_options().item(player.gear.rod))
	_use_bait()
	_reel_started_ms = Time.get_ticks_msec()
	reel_started.emit(_challenge)
	_time_out_reel(_cast_id)


## Sells the listed fish from the bag. Unknown uids are ignored. Offline we trust that the player
## stands at a stall; the server will check the player's position itself.
func request_sell(fish_uids: Array[int]) -> void:
	var sold := player.inventory.remove(fish_uids)
	if sold.is_empty():
		return
	var coins := EconomyRules.sale_total(sold, ContentDB.fishing_settings())
	player.money += coins
	player.add_stat("sold_coins", coins)
	_award_achievements()
	inventory_changed.emit()
	wallet_changed.emit(player.money)
	fish_sold.emit(sold.size(), coins)


## Buys a cosmetic or a piece of gear. Offline we trust that the player stands at the right stall.
func request_buy(item_id: StringName) -> void:
	if not ContentDB.gear_options().item(item_id).is_empty():
		_buy_gear(item_id)
		return
	var prop := ContentDB.prop_catalog().item(item_id)
	if not prop.is_empty():
		var refusal := PropRules.buy_refusal(prop, player.money, player.owned_props)
		if not refusal.is_empty():
			buy_refused.emit(refusal)
			return
		player.money -= int(prop.price)
		player.owned_props.append(item_id)
		wallet_changed.emit(player.money)
		item_bought.emit(item_id)
		return
	var item := ContentDB.cosmetic_options().item(item_id)
	var reason := CosmeticRules.buy_refusal(item, player.money, player.owned_cosmetics)
	if not reason.is_empty():
		buy_refused.emit(reason)
		return
	player.money -= int(item.price)
	player.owned_cosmetics.append(item_id)
	_award_achievements()
	wallet_changed.emit(player.money)
	item_bought.emit(item_id)


func request_equip(kind: StringName, item_id: StringName) -> void:
	var gear := player.gear
	if not GearRules.can_use(gear, kind, item_id, ContentDB.gear_options()):
		return
	match kind:
		&"rod": gear.rod = item_id
		&"bobber": gear.bobber = item_id
		&"bait": gear.bait_in_use = item_id
	gear_changed.emit()


func _buy_gear(item_id: StringName) -> void:
	var options := ContentDB.gear_options()
	var item := options.item(item_id)
	var reason := GearRules.buy_refusal(item, player.money, player.gear, options)
	if not reason.is_empty():
		buy_refused.emit(reason)
		return
	player.money -= int(item.price)
	if item.kind == &"bait":
		player.gear.bait[item_id] = player.gear.bait.get(item_id, 0) + int(item.pack)
	else:
		player.gear.owned.append(item_id)
	wallet_changed.emit(player.money)
	if item.kind == &"bag":
		player.inventory.capacity = GearRules.bag_capacity(ContentDB.fishing_settings(), player.gear, options)
		inventory_changed.emit()
	gear_changed.emit()
	item_bought.emit(item_id)


func _hook_window_ms() -> int:
	return GearRules.hook_window_ms(ContentDB.fishing_settings(), ContentDB.gear_options().item(player.gear.bobber))


## One of the cast's bait is used when a fish is hooked; the last one stops being in use.
func _use_bait() -> void:
	var gear := player.gear
	if _cast_bait.is_empty() or gear.bait.get(_cast_bait, 0) <= 0:
		return
	gear.bait[_cast_bait] -= 1
	if gear.bait[_cast_bait] <= 0:
		gear.bait.erase(_cast_bait)
		if gear.bait_in_use == _cast_bait:
			gear.bait_in_use = &""
	gear_changed.emit()


func submit_reel(summary: ReelSummary) -> void:
	if _cast_state != CastState.REELING:
		return
	var sim := ReelSim.replay(_challenge, summary.toggle_ticks)
	# A fight can't be finished faster than it takes to play it.
	var fight_ms := sim.tick * 1000 / ReelSim.TICKS_PER_SECOND
	var real_ms := Time.get_ticks_msec() - _reel_started_ms
	var landed := sim.landed and real_ms + REEL_TIME_TOLERANCE_MS >= fight_ms
	_resolve(landed)


## Ends the cast with a decision about the hooked fish.
func _resolve(landed: bool) -> void:
	var result := CatchResult.new()
	result.landed = landed
	if landed:  # a lost fish stays a mystery
		result.fish_id = _fish.id
		result.weight_kg = _weight
		result.caught_fish = player.inventory.add(_fish.id, _weight, int(Time.get_unix_time_from_system()))
		result.released_bag_full = result.caught_fish == null
		var journal_flags := player.journal.record(_fish.id, _weight, int(Time.get_unix_time_from_system()))
		result.new_species = journal_flags == FishJournal.NEW_SPECIES
		result.new_record = journal_flags == FishJournal.NEW_RECORD
		_award_xp(result)
		if CatchRules.hour_in_range(clock.time_of_day, ContentDB.fishing_settings().condition_hours[&"night"]):
			player.add_stat("night_fish")
		if WeatherRules.is_raining(weather):
			player.add_stat("rain_fish")
		_award_achievements()
	cancel_cast()
	catch_resolved.emit(result)
	if result.caught_fish != null or result.landed:
		inventory_changed.emit()  # the journal changed too
	if result.xp_gained > 0:
		xp_changed.emit(player.xp)
	if result.new_level > 0:
		EventBus.level_reached.emit(result.new_level)


## Adds the XP for a landed fish (also when the bag was full: it was still caught).
func _award_xp(result: CatchResult) -> void:
	var settings := ContentDB.fishing_settings()
	var level_before := ProgressionRules.level_for(player.xp, settings)
	result.xp_gained = ProgressionRules.catch_xp(_fish, _weight, settings)
	player.xp += result.xp_gained
	var level_after := ProgressionRules.level_for(player.xp, settings)
	result.new_level = level_after if level_after > level_before else 0


## If no result arrives (the game froze or the player left), the fish escapes.
func _time_out_reel(cast_id: int) -> void:
	await _wait(ReelSim.MAX_TICKS / float(ReelSim.TICKS_PER_SECOND) + REEL_TIMEOUT_EXTRA_SECONDS)
	if cast_id == _cast_id and _cast_state == CastState.REELING:
		_resolve(false)


func _schedule_bite(cast_id: int) -> void:
	var settings := ContentDB.fishing_settings()
	_cast_bait = player.gear.bait_in_use
	var bait := ContentDB.gear_options().item(_cast_bait)
	var candidates := CatchRules.eligible_fish(ContentDB.all_fish(), location_id,
		clock.time_of_day, WeatherRules.is_raining(weather), settings)
	_fish = CatchRules.roll_fish(candidates, settings, rng, GearRules.rarity_weights(settings, bait))
	if _fish == null:
		return  # nothing can bite here right now
	_weight = CatchRules.roll_weight(_fish, rng)

	await _wait(CatchRules.roll_bite_delay(settings, rng, GearRules.bite_delay_range(settings, bait)))
	if cast_id != _cast_id or _cast_state != CastState.WAITING:
		return
	_cast_state = CastState.BITING
	_bite_started_ms = Time.get_ticks_msec()
	var bite := BiteInfo.new()
	bite.reaction_window_ms = _hook_window_ms()
	bite_started.emit(bite)

	await _wait(bite.reaction_window_ms / 1000.0 + 0.05)
	if cast_id == _cast_id and _cast_state == CastState.BITING:
		_miss(cast_id)


## The fish got away; wait for the next one on the same cast.
func _miss(cast_id: int) -> void:
	_cast_state = CastState.WAITING
	bite_missed.emit()
	_schedule_bite(cast_id)


func _wait(seconds: float) -> Signal:
	return (Engine.get_main_loop() as SceneTree).create_timer(seconds).timeout
