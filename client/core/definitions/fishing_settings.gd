class_name FishingSettings
extends RefCounted
## Fishing tuning values, loaded from data/fishing.json (shared with the server).

## Relative chance per rarity, indexed by FishDef.Rarity (common, uncommon, rare, legendary).
var rarity_weights: Array[float] = [60.0, 28.0, 10.0, 2.0]
var bite_delay_min := 3.0
var bite_delay_max := 9.0
var reaction_window_ms := 1000
## How many fish the player's bag holds at the start.
var bag_capacity := 20
## A fish sells for base_price times a factor from min (smallest of its kind) to max (biggest).
var sell_min_factor := 0.75
var sell_max_factor := 1.25
## XP for landing a fish, indexed by FishDef.Rarity, plus up to this share extra for big fish.
var xp_per_rarity: Array[int] = [10, 25, 60, 150]
var xp_size_bonus := 0.5
## XP from level N to N+1 = level_base_xp + level_step_xp * (N - 1), up to max_level.
var level_base_xp := 60
var level_step_xp := 30
var max_level := 50
## Condition name -> [from_hour, to_hour]. A range may wrap past midnight (e.g. night 20.5 to 5).
var condition_hours: Dictionary[StringName, Vector2] = {}
## Reel minigame difficulty per rarity, indexed by FishDef.Rarity (seed not set yet).
var reel_difficulty: Array[ReelChallenge] = []


## Builds settings from the JSON data. Problems are appended to `errors`.
static func from_dict(data: Dictionary, errors: PackedStringArray) -> FishingSettings:
	var settings := FishingSettings.new()

	var weights: Dictionary = data.get("rarity_weights", {})
	for rarity_name: String in FishDef.Rarity.keys():
		var weight := float(weights.get(rarity_name.to_lower(), -1.0))
		if weight < 0.0:
			errors.append("fishing.json: rarity_weights is missing '%s'." % rarity_name.to_lower())
			weight = 0.0
		settings.rarity_weights[FishDef.Rarity[rarity_name]] = weight

	var delay: Dictionary = data.get("bite_delay_seconds", {})
	settings.bite_delay_min = float(delay.get("min", 0.0))
	settings.bite_delay_max = float(delay.get("max", 0.0))
	if settings.bite_delay_min <= 0.0 or settings.bite_delay_max < settings.bite_delay_min:
		errors.append("fishing.json: bite_delay_seconds needs 0 < min <= max.")

	settings.reaction_window_ms = int(data.get("reaction_window_ms", 0))
	if settings.reaction_window_ms <= 0:
		errors.append("fishing.json: reaction_window_ms must be above 0.")

	settings.bag_capacity = int(data.get("bag_capacity", 0))
	if settings.bag_capacity <= 0:
		errors.append("fishing.json: bag_capacity must be above 0.")

	var sell: Dictionary = data.get("sell_price", {})
	settings.sell_min_factor = float(sell.get("min_weight_factor", 0.0))
	settings.sell_max_factor = float(sell.get("max_weight_factor", 0.0))
	if settings.sell_min_factor <= 0.0 or settings.sell_max_factor < settings.sell_min_factor:
		errors.append("fishing.json: sell_price needs 0 < min_weight_factor <= max_weight_factor.")

	var xp: Dictionary = data.get("xp", {})
	var xp_rarity: Dictionary = xp.get("per_rarity", {})
	for rarity_name: String in FishDef.Rarity.keys():
		var amount := int(xp_rarity.get(rarity_name.to_lower(), 0))
		if amount <= 0:
			errors.append("fishing.json: xp.per_rarity needs '%s' above 0." % rarity_name.to_lower())
		settings.xp_per_rarity[FishDef.Rarity[rarity_name]] = amount
	settings.xp_size_bonus = float(xp.get("size_bonus", -1.0))
	if settings.xp_size_bonus < 0.0:
		errors.append("fishing.json: xp.size_bonus must be 0 or more.")

	var levels: Dictionary = data.get("levels", {})
	settings.level_base_xp = int(levels.get("base_xp", 0))
	settings.level_step_xp = int(levels.get("step_xp", -1))
	settings.max_level = int(levels.get("max_level", 0))
	if settings.level_base_xp <= 0 or settings.level_step_xp < 0 or settings.max_level < 2:
		errors.append("fishing.json: levels needs base_xp > 0, step_xp >= 0 and max_level >= 2.")

	var hours: Dictionary = data.get("condition_hours", {})
	for condition: StringName in FishDef.VALID_CONDITIONS:
		if condition == &"rain":
			continue  # weather, not an hour range
		var range_data: Dictionary = hours.get(String(condition), {})
		if not range_data.has("from") or not range_data.has("to"):
			errors.append("fishing.json: condition_hours is missing '%s'." % condition)
			continue
		settings.condition_hours[condition] = Vector2(float(range_data.from), float(range_data.to))

	var reel: Dictionary = data.get("reel", {})
	for rarity_name: String in FishDef.Rarity.keys():
		var label := rarity_name.to_lower()
		if not reel.has(label):
			errors.append("fishing.json: reel is missing '%s'." % label)
		settings.reel_difficulty.append(ReelChallenge.from_dict(reel.get(label, {}), label, errors))
	return settings


## The reel difficulty for a fish of this rarity.
func reel_for(rarity: FishDef.Rarity) -> ReelChallenge:
	return reel_difficulty[rarity]
