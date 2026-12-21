class_name RequestRules
extends RefCounted
## The stall keepers' daily requests, in pure functions: what each asks for on a given day, what it
## pays, and which fish are handed over. The same as the server's requestRules.ts (checked by the
## shared rule vectors), so everyone gets the same requests without sending them around.
##
## A day is a number: whole days since 1 January 1970 on the calendar of whoever decides (offline
## this device, online the server), so requests change at midnight there.

const SECONDS_PER_DAY := 86400


## The day number of a calendar date ({year, month, day}, as from Time.get_date_dict_from_system()).
static func day_number(date: Dictionary) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": date.year, "month": date.month, "day": date.day,
		"hour": 0, "minute": 0, "second": 0})) / SECONDS_PER_DAY


## What `keeper` (from RequestSettings) asks for on `day`: {keeper, fish, count, coins, xp}, or empty
## if no fish fits. The kinds take turns, so the same one never comes two days in a row (unless
## it's the only one).
static func request_for(keeper: Dictionary, day: int, all_fish: Array[FishDef], settings: FishingSettings,
		coins_factor: float) -> Dictionary:
	var pool: Array[FishDef] = []
	for fish_def: FishDef in all_fish:
		if int(fish_def.rarity) in keeper.rarities and fish_def.locations.any(
				func(id: StringName) -> bool: return String(id) in keeper.locations):
			pool.append(fish_def)
	if pool.is_empty() or day < 0:
		return {}
	var salt := id_hash(keeper.id)
	var fish_def := pool[(salt + day) % pool.size()]
	var span := int(keeper.count_max) - int(keeper.count_min) + 1
	var count := int(keeper.count_min) + scramble(salt, day) % maxi(span, 1)
	return {"keeper": keeper.id, "fish": String(fish_def.id), "count": count,
		"coins": maxi(roundi(count * fish_def.base_price * coins_factor / 5.0) * 5, 5),
		"xp": count * settings.xp_per_rarity[fish_def.rarity]}


## Every keeper's request on `day`, in data order.
static func requests_for(day: int, requests: RequestSettings, all_fish: Array[FishDef], settings: FishingSettings) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for keeper: Dictionary in requests.keepers:
		var request := request_for(keeper, day, all_fish, settings, requests.coins_factor)
		if not request.is_empty():
			result.append(request)
	return result


## Which fish are handed over: the `count` lightest of that kind (so the big ones stay), or none if
## there aren't enough. `fish`: [{uid, fish_id, weight_kg}].
static func hand_over(fish: Array, fish_id: String, count: int) -> Array[int]:
	var matching: Array = fish.filter(func(f: Dictionary) -> bool: return str(f.fish_id) == fish_id)
	var uids: Array[int] = []
	if matching.size() < count:
		return uids
	matching.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.uid) < int(b.uid) if float(a.weight_kg) == float(b.weight_kg) else float(a.weight_kg) < float(b.weight_kg))
	for i: int in count:
		uids.append(int(matching[i].uid))
	return uids


## A small number from an id (plain ASCII), different for each keeper.
static func id_hash(id: String) -> int:
	var value := 7
	for i: int in id.length():
		value = (value * 31 + id.unicode_at(i)) % 65521
	return value


## A number from 0 to 65520 that looks random but is always the same for this keeper and day.
static func scramble(salt: int, day: int) -> int:
	var value := (salt + day * 40503) % 65521
	value = (value * 28411 + 13849) % 65521
	return (value * value + 17) % 65521 / 7
