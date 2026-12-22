extends TestCase
## Tests for what the contest panel says.


func test_words() -> void:
	check_equal(ContestPanel.clock_text(599.2), "10:00", "rounds up")
	check_equal(ContestPanel.clock_text(5.0), "0:05", "two digits")
	check_equal(ContestPanel.value_text("biggest", 8.254), "8.25 kg", "weight")
	check_equal(ContestPanel.value_text("most", 3.0), "3 fish", "count")


func test_results() -> void:
	var result := {"rank": 2, "coins": 100, "win": false, "fishers": 4, "rows": [{}, {}]}
	check_equal(ContestPanel.result_text(result), "You came 2nd. +100 coins", "second")
	check_equal(ContestPanel.result_text(result.merged({"rank": 1, "win": true}, true)), "You won! +100 coins", "won")
	check_equal(ContestPanel.result_text(result.merged({"rank": 1, "fishers": 1}, true)), "You were the only one fishing. +100 coins", "alone")
	check_equal(ContestPanel.result_text(result.merged({"rank": 0, "rows": []}, true)), "Nobody caught a fish this time.", "nobody")


func test_the_cup_is_won_not_sold() -> void:
	var authority := LocalAuthority.new()
	authority.player.money = 9999
	authority.request_buy(&"golden_cup")
	check(authority.player.owned_props.is_empty(), "not for sale")
