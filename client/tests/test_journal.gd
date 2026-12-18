extends TestCase
## Tests for the fish journal.


func test_record_counts_and_flags() -> void:
	var journal := FishJournal.new()
	check_equal(journal.record(&"perch", 0.5, 100), FishJournal.NEW_SPECIES, "the first perch is new")
	check_equal(journal.record(&"perch", 0.3, 200), 0, "a lighter one is nothing special")
	check_equal(journal.record(&"perch", 0.9, 300), FishJournal.NEW_RECORD, "a heavier one is a record")
	var entry := journal.entry(&"perch")
	check_equal(int(entry.count), 3, "three perch")
	check_near(float(entry.heaviest_kg), 0.9, 0.0001, "the heaviest")
	check_equal(int(entry.first_at), 100, "the first catch time stays")
	check_equal(journal.found_count(), 1, "one kind found")
	check(not journal.has_caught(&"pike"), "no pike yet")


func test_saves_and_loads() -> void:
	var state := PlayerState.new()
	state.journal.record(&"koi", 4.2, 123)
	var back := PlayerState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	check(back.journal.has_caught(&"koi"), "the journal is saved")
	check_near(float(back.journal.entry(&"koi").heaviest_kg), 4.2, 0.0001, "with the weight")
	var broken := FishJournal.from_dict({"pike": {"count": 0, "heaviest_kg": 1.0}, "perch": "x", "eel": {"count": 2, "heaviest_kg": 1.5}})
	check_equal(broken.entries.keys(), [&"eel"], "broken entries are skipped")


func test_old_saves_start_from_the_bag() -> void:
	var state := PlayerState.new()
	state.inventory.capacity = 10
	state.inventory.add(&"bluegill", 0.2, 10)
	state.inventory.add(&"bluegill", 0.4, 20)
	var data := state.to_dict()
	data.erase("journal")
	var back := PlayerState.from_dict(data)
	check_equal(int(back.journal.entry(&"bluegill").count), 2, "both bag fish are counted")
	check_near(float(back.journal.entry(&"bluegill").heaviest_kg), 0.4, 0.0001, "the heavier one")


func test_hints() -> void:
	var fish_def := ContentDB.fish(&"eel")
	check_equal(JournalScreen.hint_for(fish_def), "At night · In the rain", "the eel's hint")
	check_equal(JournalScreen.hint_for(ContentDB.fish(&"perch")), "Any time", "no conditions")
