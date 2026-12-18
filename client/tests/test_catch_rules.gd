extends TestCase
## Tests for CatchRules and the fishing data. The server's copy of the rules must pass the same
## cases once it exists.


func test_game_data_has_no_errors() -> void:
	check(ContentDB.errors.is_empty(), "game data errors: %s" % ", ".join(ContentDB.errors))


func test_hour_ranges_wrap_past_midnight() -> void:
	var night := Vector2(20.5, 5.0)
	check(CatchRules.hour_in_range(23.0, night), "23:00 is night")
	check(CatchRules.hour_in_range(2.0, night), "02:00 is night")
	check(not CatchRules.hour_in_range(12.0, night), "12:00 is not night")
	check(CatchRules.hour_in_range(5.0, Vector2(5.0, 7.5)), "range start is included")
	check(not CatchRules.hour_in_range(7.5, Vector2(5.0, 7.5)), "range end is excluded")


func test_night_fish_only_bite_at_night() -> void:
	var settings := ContentDB.fishing_settings()
	var noon := CatchRules.eligible_fish(ContentDB.all_fish(), &"forest_pond", 12.0, false, settings)
	var night := CatchRules.eligible_fish(ContentDB.all_fish(), &"forest_pond", 23.0, false, settings)
	check(not _has(noon, &"catfish"), "catfish must not bite at noon")
	check(_has(night, &"catfish"), "catfish must bite at night")
	check(_has(noon, &"bluegill") and _has(night, &"bluegill"), "bluegill bites any time")
	check(not _has(noon, &"trout"), "trout lives in the mountain lake, not the forest pond")


func test_rain_fish_need_rain() -> void:
	var settings := ContentDB.fishing_settings()
	var salmon := ContentDB.fish(&"salmon")
	check(not CatchRules.conditions_met(salmon, 12.0, false, settings), "salmon needs rain")
	check(CatchRules.conditions_met(salmon, 12.0, true, settings), "salmon bites in rain")


func test_rarity_chances_match_settings() -> void:
	# Forest pond at noon: commons, uncommons and one legendary (the rare catfish needs night),
	# so the chances are 60, 28 and 2 out of 90.
	var settings := ContentDB.fishing_settings()
	var pool := CatchRules.eligible_fish(ContentDB.all_fish(), &"forest_pond", 12.0, false, settings)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var counts := [0, 0, 0, 0]
	var rolls := 20000
	for i: int in rolls:
		counts[CatchRules.roll_fish(pool, settings, rng).rarity] += 1
	check_near(counts[FishDef.Rarity.COMMON] / float(rolls), 60.0 / 90.0, 0.015, "common share")
	check_near(counts[FishDef.Rarity.UNCOMMON] / float(rolls), 28.0 / 90.0, 0.015, "uncommon share")
	check_equal(counts[FishDef.Rarity.RARE], 0, "no rare fish at noon")
	check_near(counts[FishDef.Rarity.LEGENDARY] / float(rolls), 2.0 / 90.0, 0.005, "legendary share")


func test_no_candidates_means_no_fish() -> void:
	var empty: Array[FishDef] = []
	check(CatchRules.roll_fish(empty, ContentDB.fishing_settings(), RandomNumberGenerator.new()) == null,
		"nothing can be caught from an empty pool")


func test_weights_stay_in_range_and_favour_small_fish() -> void:
	var pike := ContentDB.fish(&"pike")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var below_middle := 0
	var middle := (pike.weight_kg_min + pike.weight_kg_max) / 2.0
	for i: int in 2000:
		var weight := CatchRules.roll_weight(pike, rng)
		check(weight >= pike.weight_kg_min and weight <= pike.weight_kg_max, "weight %.2f out of range" % weight)
		if weight < middle:
			below_middle += 1
	check(below_middle > 1300, "most pike should be smaller than the middle weight (%d of 2000)" % below_middle)


func test_hook_window() -> void:
	var settings := ContentDB.fishing_settings()
	check(CatchRules.is_hook_in_time(0, settings), "instant reaction is in time")
	check(CatchRules.is_hook_in_time(settings.reaction_window_ms, settings), "the last moment is in time")
	check(not CatchRules.is_hook_in_time(settings.reaction_window_ms + 1, settings), "too late")
	check(not CatchRules.is_hook_in_time(-5, settings), "before the bite is not a hook")


func _has(fish: Array[FishDef], id: StringName) -> bool:
	return fish.any(func(f: FishDef) -> bool: return f.id == id)
