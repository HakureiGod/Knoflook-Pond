class_name CatchRules
extends RefCounted
## The rules of what bites, in pure functions: no scenes, no timers, no randomness of their own
## (a RandomNumberGenerator is passed in). LocalAuthority uses these offline; the server will
## mirror them in TypeScript and run the same test cases (see client/tests/).


## Fish that can bite at `location_id` at `hour` (0-24), given the weather.
## A fish with conditions bites when ANY of them holds (e.g. eel: night OR rain).
static func eligible_fish(fish: Array[FishDef], location_id: StringName, hour: float,
		raining: bool, settings: FishingSettings) -> Array[FishDef]:
	var result: Array[FishDef] = []
	for fish_def: FishDef in fish:
		if location_id in fish_def.locations and conditions_met(fish_def, hour, raining, settings):
			result.append(fish_def)
	return result


static func conditions_met(fish_def: FishDef, hour: float, raining: bool, settings: FishingSettings) -> bool:
	if fish_def.conditions.is_empty():
		return true
	for condition: StringName in fish_def.conditions:
		if condition == &"rain":
			if raining:
				return true
		elif settings.condition_hours.has(condition) and hour_in_range(hour, settings.condition_hours[condition]):
			return true
	return false


## True if `hour` lies in [from, to). Ranges may wrap past midnight (from > to).
static func hour_in_range(hour: float, range_hours: Vector2) -> bool:
	if range_hours.x <= range_hours.y:
		return hour >= range_hours.x and hour < range_hours.y
	return hour >= range_hours.x or hour < range_hours.y


## Picks one fish: first a rarity by its weight (only rarities that have a fish here count),
## then a fish of that rarity with equal chance. Returns null if `candidates` is empty.
## `weights` (per rarity) replaces the data's rarity weights, e.g. with bait (GearRules).
static func roll_fish(candidates: Array[FishDef], settings: FishingSettings,
		rng: RandomNumberGenerator, weights: Array[float] = []) -> FishDef:
	if candidates.is_empty():
		return null
	if weights.is_empty():
		weights = settings.rarity_weights
	var by_rarity: Dictionary[int, Array] = {}
	for fish_def: FishDef in candidates:
		if not by_rarity.has(fish_def.rarity):
			by_rarity[fish_def.rarity] = []
		by_rarity[fish_def.rarity].append(fish_def)

	var total := 0.0
	for rarity: int in by_rarity:
		total += weights[rarity]
	var pick := rng.randf() * total
	var chosen_rarity: int = by_rarity.keys()[0]
	for rarity: int in by_rarity:
		pick -= weights[rarity]
		if pick < 0.0:
			chosen_rarity = rarity
			break
	var pool: Array = by_rarity[chosen_rarity]
	return pool[rng.randi() % pool.size()]


## A weight between the fish's min and max, where small fish are more common than big ones.
static func roll_weight(fish_def: FishDef, rng: RandomNumberGenerator) -> float:
	var t := pow(rng.randf(), 2.0)
	return snappedf(lerpf(fish_def.weight_kg_min, fish_def.weight_kg_max, t), 0.01)


## Seconds until a fish bites. `delay_range` (min, max) replaces the data's range, e.g. with
## bait (GearRules.bite_delay_range).
static func roll_bite_delay(settings: FishingSettings, rng: RandomNumberGenerator,
		delay_range: Array[float] = []) -> float:
	if delay_range.size() != 2:
		delay_range = [settings.bite_delay_min, settings.bite_delay_max]
	return rng.randf_range(delay_range[0], delay_range[1])


## True if a reaction of `reaction_ms` after the bite is quick enough.
static func is_hook_in_time(reaction_ms: int, settings: FishingSettings) -> bool:
	return reaction_ms >= 0 and reaction_ms <= settings.reaction_window_ms
