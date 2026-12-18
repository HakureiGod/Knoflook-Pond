class_name EconomyRules
extends RefCounted
## Prices, in pure functions. LocalAuthority uses these offline; the server will mirror them.


## What one caught fish sells for: its species' base price, scaled by how big it is within its
## species' weight range (smallest = min factor, biggest = max factor). Never less than 1 coin.
static func sell_price(fish_def: FishDef, weight_kg: float, settings: FishingSettings) -> int:
	var span := fish_def.weight_kg_max - fish_def.weight_kg_min
	var size_share := 0.5 if span <= 0.0 else clampf((weight_kg - fish_def.weight_kg_min) / span, 0.0, 1.0)
	var factor := settings.sell_min_factor + (settings.sell_max_factor - settings.sell_min_factor) * size_share
	return maxi(roundi(fish_def.base_price * factor), 1)


## The total for a list of caught fish (unknown species count as 0).
static func sale_total(fish_list: Array[CaughtFish], settings: FishingSettings) -> int:
	var total := 0
	for fish: CaughtFish in fish_list:
		var fish_def := ContentDB.fish(fish.fish_id)
		if fish_def != null:
			total += sell_price(fish_def, fish.weight_kg, settings)
	return total
