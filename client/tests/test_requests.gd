extends TestCase
## Tests for the daily requests: RequestRules and handing fish over offline.

const DAY := 20800


func _authority() -> LocalAuthority:
	var authority := LocalAuthority.new()
	authority.set_request_day(DAY)
	return authority


func _fill_bag(authority: LocalAuthority, request: Dictionary, count: int) -> void:
	for i: int in count:
		authority.player.inventory.add(StringName(str(request.fish)), 0.5 + i * 0.1, 0)


func test_every_stall_asks_every_day() -> void:
	for day: int in range(DAY, DAY + 40):
		var requests := RequestRules.requests_for(day, ContentDB.request_settings(), ContentDB.all_fish(), ContentDB.fishing_settings())
		check_equal(requests.size(), 4, "four requests on day %d" % day)
		for request: Dictionary in requests:
			var keeper := ContentDB.request_settings().keeper(request.keeper)
			check(int(request.count) >= int(keeper.count_min) and int(request.count) <= int(keeper.count_max), "count in range")


func test_the_same_fish_never_comes_twice_in_a_row() -> void:
	var authority := _authority()
	for keeper: Dictionary in ContentDB.request_settings().keepers:
		authority.set_request_day(DAY)
		var today := str(authority.request_of(keeper.id).fish)
		authority.set_request_day(DAY + 1)
		check(str(authority.request_of(keeper.id).fish) != today, "another fish at the %s" % keeper.name)


func test_requests_pay_better_than_selling() -> void:
	var authority := _authority()
	for request: Dictionary in authority.todays_requests():
		var fish_def := ContentDB.fish(StringName(str(request.fish)))
		check(int(request.coins) > int(request.count) * fish_def.base_price * 1.25, "more than the best sale price")


func test_handing_over() -> void:
	var authority := _authority()
	var request := authority.request_of("stall")
	var refused: Array[String] = []
	var filled: Array = []
	authority.deliver_refused.connect(func(reason: String) -> void: refused.append(reason))
	authority.request_filled.connect(func(keeper: String, coins: int, _xp: int) -> void: filled.append([keeper, coins]))
	_fill_bag(authority, request, int(request.count) - 1)
	authority.request_deliver("stall")
	check_equal(refused.size(), 1, "one fish short")
	check(not authority.is_request_ready("stall"), "not ready")
	_fill_bag(authority, request, 2)  # one more than needed
	check(authority.is_request_ready("stall"), "ready")
	authority.request_deliver("stall")
	check_equal(filled, [["stall", int(request.coins)]], "paid once")
	check_equal(authority.player.money, int(request.coins), "coins")
	check_equal(authority.player.xp, int(request.xp), "xp")
	check_equal(authority.player.inventory.size(), 1, "the spare fish stays")
	authority.request_deliver("stall")
	check_equal(refused.size(), 2, "only once a day")


func test_a_new_day_opens_them_again() -> void:
	var authority := _authority()
	_fill_bag(authority, authority.request_of("stall"), 5)
	authority.request_deliver("stall")
	check(authority.is_request_done("stall"), "done today")
	authority.set_request_day(DAY + 1)
	check(not authority.is_request_done("stall"), "open again tomorrow")


func test_done_requests_are_saved() -> void:
	var authority := _authority()
	_fill_bag(authority, authority.request_of("stall"), 5)
	authority.request_deliver("stall")
	var text := JSON.stringify(authority.player.to_dict())
	var again := PlayerState.from_dict(JSON.parse_string(text))
	check_equal(again.requests_day, DAY, "the day")
	check_equal(again.requests_done, ["stall"] as Array[String], "who got their fish")
	check_equal(PlayerState.from_dict({}).requests_done.size(), 0, "old saves start empty")
