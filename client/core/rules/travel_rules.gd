class_name TravelRules
extends RefCounted
## Who may travel where, in a pure function (the server will mirror it).


## Why travel to `location_id` is not allowed, or "" if it is.
static func refusal_reason(location_id: StringName, total_xp: int, settings: FishingSettings,
		skip_level_check := false) -> String:
	var location := ContentDB.location(location_id)
	if location == null:
		return "That place doesn't exist."
	if not location.is_built():
		return "%s isn't open yet." % location.display_name
	if not skip_level_check and ProgressionRules.level_for(total_xp, settings) < location.unlock_level:
		return "Reach level %d to travel to %s." % [location.unlock_level, location.display_name]
	return ""
