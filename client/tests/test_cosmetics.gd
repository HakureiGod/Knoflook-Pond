extends TestCase
## Tests for clothes: the data, buying, wearing only what you own, and saving it.


func test_data_has_slots_items_and_starters() -> void:
	var options := ContentDB.cosmetic_options()
	check_equal(options.slot_ids(), [&"hat", &"face", &"neck"] as Array[StringName], "slots")
	check(options.items.size() >= 10, "items")
	check_equal(options.starter_ids(), [&"cap_red", &"bandana_red"] as Array[StringName], "starters")
	for item: Dictionary in options.items:
		check(item.shape in CosmeticOptions.SHAPES, "%s has a known shape" % item.id)


func test_buy_rules() -> void:
	var options := ContentDB.cosmetic_options()
	var owned: Array[StringName] = [&"cap_red"]
	var beanie := options.item(&"beanie")
	check_equal(CosmeticRules.buy_refusal(beanie, 60, owned), "", "exactly enough coins")
	check_equal(CosmeticRules.buy_refusal(beanie, 59, owned), "You need 1 more coins.", "one short")
	check_equal(CosmeticRules.buy_refusal(options.item(&"cap_red"), 999, owned), "You already own that.", "owned")
	check_equal(CosmeticRules.buy_refusal(options.item(&"bandana_red"), 999, owned), "That item isn't sold here.", "starters aren't sold")
	check_equal(CosmeticRules.buy_refusal({}, 999, owned), "That item isn't sold here.", "unknown")


func test_offline_buying_and_wearing() -> void:
	var authority := LocalAuthority.new()
	check(&"cap_red" in authority.player.owned_cosmetics and &"bandana_red" in authority.player.owned_cosmetics, "starters owned")
	var refusals: Array[String] = []
	authority.buy_refused.connect(func(reason: String) -> void: refusals.append(reason))
	authority.request_buy(&"top_hat")
	check_equal(refusals, ["You need 400 more coins."] as Array[String], "too poor")
	var look := ContentDB.character_options().suggested(&"cat")
	look.hat = &"top_hat"
	authority.request_appearance(look)
	check(authority.player.appearance == null, "can't wear what you don't own")
	authority.player.money = 450
	var bought: Array[StringName] = []
	authority.item_bought.connect(func(id: StringName) -> void: bought.append(id))
	authority.request_buy(&"top_hat")
	check_equal(bought, [&"top_hat"] as Array[StringName], "bought")
	check_equal(authority.player.money, 50, "paid")
	authority.request_appearance(look)
	check(authority.player.appearance != null and authority.player.appearance.hat == &"top_hat", "now wearing it")
	look.face = &"neck"  # wrong slot / not an item
	authority.request_appearance(look)
	check_equal(authority.player.appearance.face, &"", "wrong slot ignored")


func test_owned_and_worn_clothes_survive_saving() -> void:
	var state := PlayerState.new()
	state.owned_cosmetics = [&"cap_red", &"bandana_red", &"crown", &"gone_item"]
	state.appearance = ContentDB.character_options().suggested(&"frog")
	state.appearance.hat = &"crown"
	var loaded := PlayerState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	check_equal(loaded.appearance.hat, &"crown", "worn hat")
	loaded.ensure_starters(ContentDB.cosmetic_options())
	check_equal(loaded.owned_cosmetics, [&"cap_red", &"bandana_red", &"crown"] as Array[StringName], "unknown ids dropped")
	var old := PlayerState.from_dict({})
	old.ensure_starters(ContentDB.cosmetic_options())
	check_equal(old.owned_cosmetics, [&"cap_red", &"bandana_red"] as Array[StringName], "old saves get the starters")
