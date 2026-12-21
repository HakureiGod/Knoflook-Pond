class_name RequestSettings
extends RefCounted
## Who asks for fish each day, and what they may ask for (data/requests.json).

## Coins for a request = fish handed over x base price x this.
var coins_factor := 1.0
## Each: {id, name (Strings), locations, lines (Arrays of String), rarities (Array of int), count_min, count_max}.
var keepers: Array[Dictionary] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> RequestSettings:
	var settings := RequestSettings.new()
	settings.coins_factor = float(data.get("coins_factor", 0.0))
	if settings.coins_factor <= 0.0:
		errors.append("requests.json: coins_factor must be above 0.")
	for entry: Variant in data.get("keepers", []):
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		if id.is_empty() or not settings.keeper(id).is_empty():
			errors.append("requests.json: a keeper has no id or a duplicate id ('%s')." % id)
			continue
		var rarities: Array = []
		for rarity: Variant in entry.get("rarities", []):
			var key := str(rarity).to_upper()
			if FishDef.Rarity.has(key):
				rarities.append(int(FishDef.Rarity[key]))
			else:
				errors.append("requests.json: keeper '%s' has unknown rarity '%s'." % [id, rarity])
		var count_min := int(entry.get("count_min", 0))
		var count_max := int(entry.get("count_max", 0))
		if count_min < 1 or count_max < count_min:
			errors.append("requests.json: keeper '%s' has an invalid count." % id)
		settings.keepers.append({"id": id, "name": str(entry.get("name", id)),
			"locations": (entry.get("locations", []) as Array).map(func(l: Variant) -> String: return str(l)),
			"lines": (entry.get("lines", []) as Array).map(func(l: Variant) -> String: return str(l)),
			"rarities": rarities, "count_min": count_min, "count_max": count_max})
	return settings


## The keeper with this id, or an empty Dictionary.
func keeper(id: String) -> Dictionary:
	for entry: Dictionary in keepers:
		if entry.id == id:
			return entry
	return {}
