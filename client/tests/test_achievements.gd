extends TestCase
## Tests for achievements: earning them offline, their rewards, titles, and saving.


func test_every_goal_can_be_reached() -> void:
	var all_fish := ContentDB.all_fish()
	for achievement: Dictionary in ContentDB.achievements().all:
		check(AchievementRules.target(achievement, all_fish) > 0, "%s has something to do" % achievement.id)
		check(not achievement.text.is_empty(), "%s says what" % achievement.id)
		if achievement.goal == "skips":
			check(int(achievement.count) <= SkipRules.skips(SkipRules.IDEAL_ANGLE, SkipRules.IDEAL_POWER, 1), "possible throw")
		if achievement.goal == "heaviest":
			check(all_fish.any(func(f: FishDef) -> bool: return f.weight_kg_max > int(achievement.count)), "a fish that heavy exists")
	for item: Dictionary in ContentDB.cosmetic_options().items:
		if item.reward:
			check(ContentDB.achievements().all.any(func(a: Dictionary) -> bool: return a.reward == item.id), "%s can be earned" % item.id)


func test_old_progress_counts() -> void:
	var saved := PlayerState.new()
	for fish_def: FishDef in ContentDB.fish_in_location(&"forest_pond"):
		saved.journal.record(fish_def.id, fish_def.weight_kg_min, 0)
	var authority := LocalAuthority.new()
	authority.restore_player(PlayerState.from_dict(saved.to_dict()))
	check("all_pond" in authority.player.achievements and "first_bite" in authority.player.achievements, "earned at once")
	check("legendary_1" in authority.player.achievements, "the koi counts")
	check(not "all_lake" in authority.player.achievements, "not the rest")
	check(&"lily_hat" in authority.player.owned_cosmetics, "with the hat")
	check("all_pond" in authority.new_achievements, "waiting to be shown")
	var again := LocalAuthority.new()
	again.restore_player(PlayerState.from_dict(authority.player.to_dict()))
	check(again.new_achievements.is_empty(), "only once")
	check(&"lily_hat" in again.player.owned_cosmetics, "saved")


func test_selling_counts_and_titles() -> void:
	var authority := LocalAuthority.new()
	authority.request_title("sold_5000")
	check_equal(authority.player.title, "", "not earned yet")
	authority.player.stats["sold_coins"] = 4999
	var fish := authority.player.inventory.add(&"pike", 5.0, 0)
	authority.request_sell([fish.uid] as Array[int])
	check_equal(authority.new_achievements, ["sold_5000"] as Array[String], "earned")
	authority.request_title("sold_5000")
	check_equal(PlayerState.from_dict(authority.player.to_dict()).title, "sold_5000", "worn and saved")
	authority.request_title("")
	check_equal(authority.player.title, "", "off again")


func test_rewards_cant_be_bought() -> void:
	var authority := LocalAuthority.new()
	authority.player.money = 99999
	authority.request_buy(&"captain_hat")
	check(not &"captain_hat" in authority.player.owned_cosmetics, "not for sale")
	check(not ContentDB.cosmetic_options().is_in_shop(&"captain_hat"), "not in the shop")
