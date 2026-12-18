class_name WeatherSettings
extends RefCounted
## How weather is picked (data/weather.json): spells of a few in-game hours, states by weight.

const KNOWN_STATES: Array[StringName] = [&"clear", &"cloudy", &"rain", &"fog"]

var spell_hours := 2.0
## Each: {"id": StringName, "weight": float}, in data order.
var states: Array[Dictionary] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> WeatherSettings:
	var settings := WeatherSettings.new()
	settings.spell_hours = float(data.get("spell_hours", 0.0))
	if settings.spell_hours <= 0.0:
		errors.append("weather.json: spell_hours must be above 0.")
	for entry: Variant in data.get("states", []):
		if not entry is Dictionary:
			continue
		var id := StringName(str(entry.get("id", "")))
		var weight := float(entry.get("weight", 0.0))
		if not id in KNOWN_STATES:
			errors.append("weather.json: unknown weather '%s'." % id)
		if weight < 0.0:
			errors.append("weather.json: weather '%s' has a negative weight." % id)
		settings.states.append({"id": id, "weight": weight})
	if settings.states.is_empty():
		errors.append("weather.json: there are no states.")
	return settings
