extends TestCase
## Tests for prices (EconomyRules) and selling through LocalAuthority.


func _fish(id: StringName) -> FishDef:
	return ContentDB.fish(id)


func test_price_scales_with_size() -> void:
	var settings := ContentDB.fishing_settings()
	var pike := _fish(&"pike")
	var smallest := EconomyRules.sell_price(pike, pike.weight_kg_min, settings)
	var biggest := EconomyRules.sell_price(pike, pike.weight_kg_max, settings)
	var middle := EconomyRules.sell_price(pike, (pike.weight_kg_min + pike.weight_kg_max) / 2.0, settings)
	check_equal(smallest, roundi(pike.base_price * settings.sell_min_factor), "smallest pike")
	check_equal(biggest, roundi(pike.base_price * settings.sell_max_factor), "biggest pike")
	check(smallest <= middle and middle <= biggest, "price grows with weight")


func test_price_is_clamped_and_never_zero() -> void:
	var settings := ContentDB.fishing_settings()
	var bluegill := _fish(&"bluegill")
	check_equal(EconomyRules.sell_price(bluegill, 999.0, settings),
		EconomyRules.sell_price(bluegill, bluegill.weight_kg_max, settings), "oversized counts as biggest")
	check(EconomyRules.sell_price(bluegill, 0.0, settings) >= 1, "at least 1 coin")


func test_rarer_fish_are_worth_more() -> void:
	var settings := ContentDB.fishing_settings()
	var common := _fish(&"bluegill")
	var legendary := _fish(&"golden_trout")
	check(EconomyRules.sell_price(legendary, legendary.weight_kg_min, settings)
		> EconomyRules.sell_price(common, common.weight_kg_max, settings), "a small legendary beats a big common")


func test_selling_moves_fish_into_money() -> void:
	var authority := LocalAuthority.new()
	var inventory := authority.player.inventory
	var perch := inventory.add(&"perch", 0.5, 0)
	var pike := inventory.add(&"pike", 3.0, 0)
	var sold_events: Array = []
	var wallet_events: Array[int] = []
	authority.fish_sold.connect(func(count: int, coins: int) -> void: sold_events.append([count, coins]))
	authority.wallet_changed.connect(func(money: int) -> void: wallet_events.append(money))
	var expected := EconomyRules.sale_total([pike] as Array[CaughtFish], ContentDB.fishing_settings())
	authority.request_sell([pike.uid] as Array[int])
	check_equal(authority.player.money, expected, "money after selling the pike")
	check_equal(inventory.size(), 1, "the perch is still in the bag")
	check(inventory.get_fish(perch.uid) != null, "it's the perch that's left")
	check_equal(sold_events, [[1, expected]], "one fish_sold event")
	check_equal(wallet_events, [expected], "one wallet_changed event")


func test_selling_nothing_or_unknown_fish_does_nothing() -> void:
	var authority := LocalAuthority.new()
	authority.player.inventory.add(&"perch", 0.5, 0)
	var events := 0
	authority.fish_sold.connect(func(_c: int, _m: int) -> void: events += 1)
	authority.request_sell([] as Array[int])
	authority.request_sell([12345] as Array[int])
	check_equal(authority.player.money, 0, "no money from nothing")
	check_equal(authority.player.inventory.size(), 1, "bag unchanged")
	check_equal(events, 0, "no sale events")


func test_selling_the_same_fish_twice_pays_once() -> void:
	var authority := LocalAuthority.new()
	var perch := authority.player.inventory.add(&"perch", 0.5, 0)
	authority.request_sell([perch.uid, perch.uid] as Array[int])
	var after_first := authority.player.money
	authority.request_sell([perch.uid] as Array[int])
	check(after_first > 0, "paid for the perch")
	check_equal(authority.player.money, after_first, "a second sale of the same fish pays nothing")
