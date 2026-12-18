extends TestCase
## Tests for SaveStore (the offline save file). Uses its own file, never the real save.

const TEST_PATH := "user://test_save.json"


func _fresh_store() -> SaveStore:
	var store := SaveStore.new(TEST_PATH)
	store.delete_all()
	DirAccess.remove_absolute(TEST_PATH + ".broken")
	return store


func _sample_player() -> Dictionary:
	var state := PlayerState.new()
	state.money = 77
	state.xp = 150
	state.inventory.add(&"pike", 2.5, 1700000000)
	return state.to_dict()


func test_save_and_load_round_trip() -> void:
	var store := _fresh_store()
	check_equal(store.save(_sample_player()), OK, "save works")
	var loaded := PlayerState.from_dict(store.load_player())
	check_equal(store.last_load_note, "loaded save", "loaded the main save")
	check_equal(loaded.money, 77, "money")
	check_equal(loaded.xp, 150, "xp")
	check_equal(loaded.inventory.size(), 1, "one fish")
	store.delete_all()


func test_no_save_means_fresh_start() -> void:
	var store := _fresh_store()
	check(store.load_player().is_empty(), "nothing to load")
	check_equal(store.last_load_note, "no save yet", "note")


func test_second_save_keeps_a_backup() -> void:
	var store := _fresh_store()
	store.save({"money": 1})
	store.save({"money": 2})
	check(FileAccess.file_exists(TEST_PATH + ".bak"), "backup exists")
	check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "no temporary file left behind")
	check_equal(int(store.load_player().money), 2, "the newest save loads")
	store.delete_all()


func test_edited_save_falls_back_to_backup() -> void:
	var store := _fresh_store()
	store.save({"money": 10})
	store.save({"money": 20})
	var content := FileAccess.get_file_as_string(TEST_PATH)
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(content.replace("20", "99999"))  # someone edits their coins
	file.close()
	var data := store.load_player()
	check_equal(store.last_load_note, "loaded backup", "the edited save is rejected")
	check_equal(int(data.money), 10, "the backup's money")
	check(FileAccess.file_exists(TEST_PATH + ".broken"), "the bad save is kept aside, not deleted")
	store.delete_all()
	DirAccess.remove_absolute(TEST_PATH + ".broken")


func test_garbage_without_backup_starts_fresh() -> void:
	var store := _fresh_store()
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("this is not a save")
	file.close()
	check(store.load_player().is_empty(), "nothing usable")
	check_equal(store.last_load_note, "no usable save", "note")
	DirAccess.remove_absolute(TEST_PATH + ".broken")


func test_save_from_a_newer_game_is_not_loaded() -> void:
	var store := _fresh_store()
	var text := JSON.stringify({"save_version": SaveStore.SAVE_VERSION + 1, "player": {"money": 5}})
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("%s v%d sha256=%s\n%s" % [SaveStore.MAGIC, SaveStore.SAVE_VERSION + 1, text.sha256_text(), text])
	file.close()
	check(store.load_player().is_empty(), "a newer save is left alone")
	store.delete_all()
	DirAccess.remove_absolute(TEST_PATH + ".broken")


func test_restore_player_refreshes_and_keeps_bag_size() -> void:
	var authority := LocalAuthority.new()
	var state := PlayerState.new()
	state.money = 5
	state.inventory.capacity = 3  # smaller than the starting size in the data
	var events: Array[String] = []
	authority.inventory_changed.connect(func() -> void: events.append("inventory"))
	authority.wallet_changed.connect(func(_m: int) -> void: events.append("wallet"))
	authority.xp_changed.connect(func(_x: int) -> void: events.append("xp"))
	authority.restore_player(state)
	check_equal(authority.player.money, 5, "money restored")
	check_equal(authority.player.inventory.capacity, ContentDB.fishing_settings().bag_capacity, "bag not smaller than the start size")
	check_equal(events, ["inventory", "wallet", "xp"] as Array[String], "screens are told to refresh")
