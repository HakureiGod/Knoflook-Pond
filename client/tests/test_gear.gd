extends TestCase
## Tests for fishing gear: the data, buying, using, what it does to fishing, and saving it.


func _options() -> GearOptions:
	return ContentDB.gear_options()


func test_data_loads_with_starters() -> void:
	check_equal(_options().starter(&"rod").get("id"), &"old_rod", "starter rod")
	check_equal(_options().starter(&"bobber").get("id"), &"red_bobber", "starter bobber")
	check_equal(_options().items_of(&"bag").size(), 3, "bag upgrades")


func test_without_gear_everything_is_unchanged() -> void:
	var settings := ContentDB.fishing_settings()
	var rod := _options().item(&"old_rod")
	for rarity: int in 4:
		var base := settings.reel_for(rarity).with_seed(77)
		var with_rod := GearRules.reel_challenge(base, rod)
		check_equal([with_rod.zone_size, with_rod.fill_per_second, with_rod.seed], [base.zone_size, base.fill_per_second, 77], "reel %d" % rarity)
	check_equal(GearRules.hook_window_ms(settings, _options().item(&"red_bobber")), settings.reaction_window_ms, "hook window")
	check_equal(GearRules.bite_delay_range(settings, {}), [settings.bite_delay_min, settings.bite_delay_max] as Array[float], "bite wait")
	check_equal(GearRules.rarity_weights(settings, {}), settings.rarity_weights, "weights")
	check_equal(GearRules.bag_capacity(settings, GearState.new(), _options()), settings.bag_capacity, "bag")


func test_gear_effects() -> void:
	var settings := ContentDB.fishing_settings()
	var master := GearRules.reel_challenge(settings.reel_for(0).with_seed(1), _options().item(&"master_rod"))
	check(master.zone_size > settings.reel_for(0).zone_size and master.fill_per_second > settings.reel_for(0).fill_per_second, "master rod helps")
	check_equal(GearRules.hook_window_ms(settings, _options().item(&"glow_bobber")), settings.reaction_window_ms + 300, "glow bobber")
	check(GearRules.bite_delay_range(settings, _options().item(&"worms"))[1] < settings.bite_delay_max, "worms are quicker")
	var grubs := GearRules.rarity_weights(settings, _options().item(&"golden_grubs"))
	check(grubs[0] == settings.rarity_weights[0] and grubs[3] == settings.rarity_weights[3] * 3.0, "grubs triple the rare weights")


func test_buy_rules() -> void:
	var gear := GearState.new()
	gear.ensure_starters(_options())
	check_equal(GearRules.buy_refusal(_options().item(&"bag_40"), 9999, gear, _options()), "Buy the bigger bag first.", "bags in order")
	check_equal(GearRules.buy_refusal(_options().item(&"old_rod"), 9999, gear, _options()), "That item isn't sold here.", "starter")
	check_equal(GearRules.buy_refusal(_options().item(&"sturdy_rod"), 249, gear, _options()), "You need 1 more coins.", "too poor")
	gear.bait[&"worms"] = 89
	check_equal(GearRules.buy_refusal(_options().item(&"worms"), 9999, gear, _options()), "", "89 + 10 fits")
	gear.bait[&"worms"] = 90
	check_equal(GearRules.buy_refusal(_options().item(&"worms"), 9999, gear, _options()), "Your bait box is full.", "90 + 10 doesn't")


func test_offline_buying_using_and_bait_running_out() -> void:
	var authority := LocalAuthority.new()
	var gear := authority.player.gear
	check_equal([gear.rod, gear.bobber, gear.bait_in_use], [&"old_rod", &"red_bobber", &""], "starters in use")
	authority.player.money = 700
	authority.request_buy(&"bag_30")
	check_equal(authority.player.inventory.capacity, 30, "bigger bag")
	authority.request_buy(&"bell_bobber")
	authority.request_equip(&"bobber", &"bell_bobber")
	check_equal(gear.bobber, &"bell_bobber", "using the bell bobber")
	authority.request_equip(&"rod", &"master_rod")
	check_equal(gear.rod, &"old_rod", "can't use a rod you don't own")
	authority.request_buy(&"golden_grubs")
	check_equal(authority.player.money, 700 - 150 - 120 - 200, "paid for all three")
	authority.request_equip(&"bait", &"golden_grubs")
	check_equal([gear.bait_in_use, gear.bait[&"golden_grubs"]], [&"golden_grubs", 5], "five grubs in use")
	authority._cast_bait = &"golden_grubs"
	for i: int in 5:
		authority._use_bait()
	check(not gear.bait.has(&"golden_grubs") and gear.bait_in_use.is_empty(), "the last grub stops being in use")


func test_gear_survives_saving_and_bag_size_follows_it() -> void:
	var state := PlayerState.new()
	state.gear.owned = [&"bag_30", &"bag_40", &"carbon_rod"]
	state.gear.bait = {&"crickets": 7}
	state.gear.rod = &"carbon_rod"
	state.gear.bait_in_use = &"crickets"
	var loaded := PlayerState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	var authority := LocalAuthority.new()
	authority.restore_player(loaded)
	var gear := authority.player.gear
	check_equal([gear.rod, gear.bobber, gear.bait_in_use, gear.bait.get(&"crickets")], [&"carbon_rod", &"red_bobber", &"crickets", 7], "restored")
	check_equal(authority.player.inventory.capacity, 40, "bag size from the upgrades")
	var old := PlayerState.from_dict({"gear": {"rod": "gone_rod", "bait_in_use": "worms"}})
	old.gear.ensure_starters(_options())
	check_equal([old.gear.rod, old.gear.bait_in_use], [&"old_rod", &""], "unknown or missing gear falls back")
