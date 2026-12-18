extends TestCase
## Tests for XP and levels (ProgressionRules) and XP from catches in LocalAuthority.


func test_level_steps_follow_the_data() -> void:
	var settings := ContentDB.fishing_settings()
	check_equal(ProgressionRules.xp_to_next(1, settings), settings.level_base_xp, "level 1 to 2")
	check_equal(ProgressionRules.xp_to_next(3, settings), settings.level_base_xp + 2 * settings.level_step_xp, "level 3 to 4")


func test_level_from_total_xp() -> void:
	var settings := ContentDB.fishing_settings()
	var first := ProgressionRules.xp_to_next(1, settings)
	var second := ProgressionRules.xp_to_next(2, settings)
	check_equal(ProgressionRules.level_info(0, settings), {"level": 1, "into": 0, "needed": first}, "new player")
	check_equal(ProgressionRules.level_for(first - 1, settings), 1, "one XP short of level 2")
	check_equal(ProgressionRules.level_info(first, settings), {"level": 2, "into": 0, "needed": second}, "exactly level 2")
	check_equal(ProgressionRules.level_info(first + second + 5, settings).level, 3, "level 3 and a bit")
	check_equal(ProgressionRules.level_for(-50, settings), 1, "negative XP is level 1")


func test_max_level_caps() -> void:
	var settings := ContentDB.fishing_settings()
	var info := ProgressionRules.level_info(100000000, settings)
	check_equal(info.level, settings.max_level, "capped at max level")
	check_equal(info.needed, 0, "nothing more needed at max level")


func test_catch_xp_by_rarity_and_size() -> void:
	var settings := ContentDB.fishing_settings()
	var perch := ContentDB.fish(&"perch")
	var golden := ContentDB.fish(&"golden_trout")
	check_equal(ProgressionRules.catch_xp(perch, perch.weight_kg_min, settings),
		settings.xp_per_rarity[FishDef.Rarity.COMMON], "smallest perch gets the base XP")
	check_equal(ProgressionRules.catch_xp(perch, perch.weight_kg_max, settings),
		settings.xp_per_rarity[FishDef.Rarity.COMMON] + roundi(settings.xp_per_rarity[FishDef.Rarity.COMMON] * settings.xp_size_bonus),
		"biggest perch gets the full size bonus")
	check(ProgressionRules.catch_xp(golden, golden.weight_kg_min, settings)
		> ProgressionRules.catch_xp(perch, perch.weight_kg_max, settings), "a legendary beats any common")


func test_landing_a_fish_gives_xp_and_level_ups() -> void:
	var authority := LocalAuthority.new()
	var settings := ContentDB.fishing_settings()
	authority.player.xp = ProgressionRules.xp_to_next(1, settings) - 1  # one XP short of level 2
	authority._fish = ContentDB.fish(&"perch")
	authority._weight = 0.5
	var levels: Array[int] = []
	var on_level := func(level: int) -> void: levels.append(level)
	EventBus.level_reached.connect(on_level)
	var results: Array[CatchResult] = []
	authority.catch_resolved.connect(func(r: CatchResult) -> void: results.append(r))
	authority._resolve(true)
	EventBus.level_reached.disconnect(on_level)
	var result := results[0]
	check(result.xp_gained >= settings.xp_per_rarity[FishDef.Rarity.COMMON], "XP for the perch")
	check_equal(result.new_level, 2, "the catch caused level 2")
	check_equal(levels, [2] as Array[int], "level_reached announced once")


func test_full_bag_still_gives_xp_but_lost_fish_do_not() -> void:
	var authority := LocalAuthority.new()
	authority.player.inventory.capacity = 1
	authority.player.inventory.add(&"perch", 0.5, 0)
	authority._fish = ContentDB.fish(&"pike")
	authority._weight = 2.0
	authority._resolve(true)
	var after_released := authority.player.xp
	check(after_released > 0, "a released fish still gives XP")
	authority._resolve(false)
	check_equal(authority.player.xp, after_released, "a lost fish gives nothing")


func test_xp_survives_saving() -> void:
	var state := PlayerState.new()
	state.xp = 1234
	check_equal(PlayerState.from_dict(state.to_dict()).xp, 1234, "XP round trip")
