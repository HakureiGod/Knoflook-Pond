extends TestCase
## Tests for Inventory, CaughtFish and PlayerState (what the player carries and owns).


func test_add_gives_unique_uids() -> void:
	var inventory := Inventory.new()
	var a := inventory.add(&"perch", 0.4, 1000)
	var b := inventory.add(&"perch", 0.4, 1001)
	check(a != null and b != null, "both added")
	check(a.uid != b.uid, "two fish never share a uid")
	check_equal(inventory.size(), 2, "size")


func test_full_bag_refuses() -> void:
	var inventory := Inventory.new()
	inventory.capacity = 2
	inventory.add(&"perch", 0.4, 0)
	inventory.add(&"bream", 1.0, 0)
	check(inventory.is_full(), "bag is full")
	check(inventory.add(&"pike", 2.0, 0) == null, "a third fish does not fit")
	check_equal(inventory.size(), 2, "size stays 2")


func test_remove_only_the_given_fish() -> void:
	var inventory := Inventory.new()
	var a := inventory.add(&"perch", 0.4, 0)
	var b := inventory.add(&"bream", 1.0, 0)
	var c := inventory.add(&"pike", 2.0, 0)
	var removed := inventory.remove([a.uid, c.uid, 999] as Array[int])
	check_equal(removed.size(), 2, "removed two (unknown uid ignored)")
	check_equal(inventory.size(), 1, "one left")
	check(inventory.get_fish(b.uid) != null, "the bream is still there")


func test_uids_are_not_reused_after_removing() -> void:
	var inventory := Inventory.new()
	var a := inventory.add(&"perch", 0.4, 0)
	inventory.remove([a.uid] as Array[int])
	var b := inventory.add(&"perch", 0.4, 0)
	check(b.uid != a.uid, "a sold fish's uid is never given to a new fish")


func test_all_fish_is_a_copy() -> void:
	var inventory := Inventory.new()
	inventory.add(&"perch", 0.4, 0)
	inventory.all_fish().clear()
	check_equal(inventory.size(), 1, "clearing the copy leaves the bag alone")


func test_save_data_round_trip() -> void:
	var state := PlayerState.new()
	state.money = 42
	state.inventory.capacity = 25
	state.inventory.add(&"perch", 0.41, 1700000000)
	var pike := state.inventory.add(&"pike", 3.5, 1700000100)
	state.inventory.remove([1] as Array[int])
	var loaded := PlayerState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	check_equal(loaded.money, 42, "money")
	check_equal(loaded.inventory.capacity, 25, "capacity")
	check_equal(loaded.inventory.size(), 1, "one fish")
	var loaded_pike := loaded.inventory.get_fish(pike.uid)
	check(loaded_pike != null and loaded_pike.fish_id == &"pike", "the pike kept its uid")
	check_near(loaded_pike.weight_kg, 3.5, 0.0001, "weight")
	check(loaded.inventory.add(&"perch", 0.4, 0).uid > pike.uid, "new uids continue after loading")


func test_broken_save_data_is_skipped() -> void:
	var data := {"capacity": 20, "next_uid": 1, "fish": [
		{"uid": 3, "fish_id": "perch", "weight_kg": 0.5},
		{"uid": 3, "fish_id": "pike", "weight_kg": 2.0},   # duplicate uid
		{"uid": 0, "fish_id": "bream", "weight_kg": 1.0},  # invalid uid
		{"uid": 4, "fish_id": "", "weight_kg": 1.0},       # no species
		"not a fish"]}
	var inventory := Inventory.from_dict(data)
	check_equal(inventory.size(), 1, "only the first valid fish is kept")
	check(inventory.add(&"perch", 0.4, 0).uid >= 4, "next uid is above the highest loaded")


func test_starting_bag_size_comes_from_data() -> void:
	var authority := LocalAuthority.new()
	check_equal(authority.player.inventory.capacity, ContentDB.fishing_settings().bag_capacity,
		"a new player's bag size")
