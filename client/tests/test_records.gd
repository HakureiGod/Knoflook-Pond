extends TestCase
## Tests for the record board: RecordRules, the offline board and the screen's words.


func _entry(player_name: String, skips: int, journal: Dictionary) -> Dictionary:
	return {"name": player_name, "best_skips": skips, "journal": journal}


func test_fish_records_go_to_the_heaviest() -> void:
	var entries := [_entry("Ana", 0, {"perch": {"count": 1, "heaviest_kg": 0.5}}),
		_entry("Bo", 0, {"perch": {"count": 3, "heaviest_kg": 0.9}, "roach": {"count": 1, "heaviest_kg": 0.2}})]
	var board := RecordRules.board(entries, ["perch", "roach", "carp"], 0)
	check_equal(board.fish.size(), 2, "only kinds someone caught")
	check_equal(board.fish[0].name, "Bo", "Bo's perch is heavier")
	check(not board.fish[0].mine, "not Ana's")
	check_equal(board.me.fish_records, 0, "Ana holds none")


func test_equal_weights_go_to_the_first_name() -> void:
	var entries := [_entry("Zed", 0, {"perch": {"count": 1, "heaviest_kg": 0.5}}), _entry("Amy", 0, {"perch": {"count": 1, "heaviest_kg": 0.5}})]
	check_equal(RecordRules.board(entries, ["perch"], -1).fish[0].name, "Amy", "alphabetical tie-break")


func test_rankings_share_places_and_skip_zero() -> void:
	var entries := [_entry("A", 5, {}), _entry("B", 9, {}), _entry("C", 5, {}), _entry("D", 0, {})]
	var board := RecordRules.board(entries, [], 2)
	check_equal(board.skips.size(), 3, "nobody with 0 skips")
	check_equal(board.skips[0].name, "B", "most skips first")
	check_equal(board.me.skips, {"rank": 2, "value": 5}, "C shares 2nd place with A")
	check_equal(RecordRules.board(entries, [], 3).me.skips, {"rank": 0, "value": 0}, "D isn't on the board")


func test_only_the_top_ten_are_listed() -> void:
	var entries: Array = []
	for i in 15:
		entries.append(_entry("P%02d" % i, i + 1, {}))
	var board := RecordRules.board(entries, [], 0)
	check_equal(board.skips.size(), RecordRules.TOP, "ten rows")
	check_equal(board.me.skips.rank, 15, "the player is still ranked")


func test_offline_board_holds_just_the_player() -> void:
	var authority := LocalAuthority.new()
	authority.player.best_skips = 4
	authority.player.journal.record(&"perch", 0.7, 1)
	var boards: Array = []
	authority.records_received.connect(func(board: Dictionary) -> void: boards.append(board))
	authority.request_records()
	check_equal(boards.size(), 1, "answered at once")
	check_equal(boards[0].players, 1, "one player")
	check_equal(boards[0].fish[0].name, "You", "called You")
	check_equal(boards[0].me.skips.rank, 1, "first of one")


func test_screen_words() -> void:
	check_equal(RecordsScreen.ordinal(1), "1st", "1st")
	check_equal(RecordsScreen.ordinal(2), "2nd", "2nd")
	check_equal(RecordsScreen.ordinal(13), "13th", "13th")
	check_equal(RecordsScreen.ordinal(22), "22nd", "22nd")
	check_equal(RecordsScreen.amount(RecordsScreen.Tab.SKIPS, 1), "1 skip", "one skip")
	check_equal(RecordsScreen.amount(RecordsScreen.Tab.KINDS, 3), "3 kinds", "kinds")
