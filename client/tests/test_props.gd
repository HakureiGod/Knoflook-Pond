extends TestCase
## Tests for props: buying, putting down, picking up, and how they look.


func _authority(money: int) -> LocalAuthority:
	var authority := LocalAuthority.new()
	authority.player.money = money
	authority.location_id = &"forest_pond"
	authority.player.location_id = &"forest_pond"
	return authority


func test_the_catalog_loads() -> void:
	var catalog := ContentDB.prop_catalog()
	check_equal(catalog.items.size(), 9, "six props, two instruments and the contest cup")
	check(catalog.item(&"deck_chair").seat, "the deck chair is a seat")
	check(catalog.item(&"nope").is_empty(), "unknown props are empty")


func test_buying() -> void:
	var authority := _authority(200)
	var refused: Array[String] = []
	authority.buy_refused.connect(func(reason: String) -> void: refused.append(reason))
	authority.request_buy(&"campfire")
	check_equal(refused, ["You need 250 coins."], "too expensive")
	authority.request_buy(&"lantern")
	check(&"lantern" in authority.player.owned_props, "bought a lantern")
	check_equal(authority.player.money, 50, "paid 150")
	authority.request_buy(&"lantern")
	check_equal(refused[-1], "You already have one.", "only one of each")
	var back := PlayerState.from_dict(JSON.parse_string(JSON.stringify(authority.player.to_dict())))
	check(&"lantern" in back.owned_props, "owned props are saved")


func test_putting_down_and_picking_up() -> void:
	var authority := _authority(9999)
	for id: StringName in [&"lantern", &"campfire", &"cooler_box", &"deck_chair"]:
		authority.request_buy(id)
	var refused: Array[String] = []
	authority.prop_refused.connect(func(reason: String) -> void: refused.append(reason))
	var me := Vector3(0.0, 0.0, 14.0)  # the spawn area, on land
	authority.request_place_prop(&"lantern", 0.0, 15.5, 0.0, me)
	check_equal(authority.placed_props.size(), 1, "the lantern is out")
	check(authority.is_mine(authority.placed_props[0]), "and it's mine")
	authority.request_place_prop(&"lantern", 2.0, 15.5, 0.0, me)
	check_equal(refused[-1], "That's already out.", "one of each out")
	authority.request_place_prop(&"campfire", 0.5, 15.5, 0.0, me)
	check_equal(refused[-1], "Too close to another prop.", "spacing")
	authority.request_place_prop(&"campfire", 0.0, 20.0, 0.0, me)
	check_equal(refused[-1], "That's too far away.", "reach")
	authority.request_place_prop(&"campfire", 0.0, 0.0, 0.0, Vector3(0.0, 0.0, 1.0))
	check_equal(refused[-1], "It can't go there.", "not in the pond")
	authority.request_place_prop(&"campfire", 2.0, 15.0, 0.0, me)
	authority.request_place_prop(&"cooler_box", -2.0, 15.0, 0.0, me)
	authority.request_place_prop(&"deck_chair", 0.0, 12.5, 0.0, me)
	check_equal(refused[-1], "You can have 3 props out at once.", "the limit")
	check_equal(authority.props_out().size(), 3, "three out")
	authority.request_pickup_prop(authority.placed_props[0].key)
	check_equal(authority.props_out().size(), 2, "picked one up")
	authority.request_travel(&"forest_pond")  # same place: nothing changes
	check_equal(authority.placed_props.size(), 2, "still out")
	authority.player.xp = 999999
	authority.request_travel(&"quiet_lake")
	check(authority.placed_props.is_empty(), "props go back in the bag when you leave")


func test_every_prop_has_a_look() -> void:
	for item: Dictionary in ContentDB.prop_catalog().items:
		var node := PropVisuals.build(item.id)
		check(node.get_child_count() > 0, "%s has a look" % item.id)
		if item.id in [&"campfire", &"lantern"]:
			check(node.get_node_or_null("Light") != null, "%s gives light" % item.id)
		node.free()
