extends TestCase
## Tests for stone skipping: the skip count rule and where the stone piles are.


func test_perfect_throw_gets_the_bonus() -> void:
	check_equal(SkipRules.skips(20.0, 0.5, 0), SkipRules.BASE_SKIPS + SkipRules.GREAT_BONUS, "perfect, no luck")
	check_equal(SkipRules.skips(20.0, 0.5, 1), 13, "perfect with good luck is the most")
	check_equal(SkipRules.skips(20.0, 0.5, 9), 13, "luck is at most +1")
	check(SkipRules.is_great(21.5, 0.55), "a little off is still great")
	check(not SkipRules.is_great(25.0, 0.5), "5 degrees off is not")


func test_bad_angles_plunk() -> void:
	for angle: float in [0.0, 5.0, 35.0, 45.0]:
		check_equal(SkipRules.skips(angle, 0.5, 1), 0, "%s degrees goes plunk" % angle)
	check(SkipRules.skips(6.0, 0.5, 0) >= 0, "never negative")
	check_equal(SkipRules.skips(20.0, 0.0, -1), 0, "no throw and bad luck: nothing")


func test_better_presses_never_give_fewer_skips() -> void:
	var last := -1
	for i: int in 16:
		var angle := 5.0 + i  # 5 to 20 degrees
		var count := SkipRules.skips(angle, 0.5, 0)
		check(count >= last, "%s degrees gives at least as many as before" % angle)
		last = count


func test_minigame_sweep_goes_there_and_back() -> void:
	check_near(SkipMinigame.sweep(0.0, 1.0), 0.0, 0.0001, "starts at 0")
	check_near(SkipMinigame.sweep(0.5, 1.0), 1.0, 0.0001, "the far end halfway")
	check_near(SkipMinigame.sweep(0.75, 1.0), 0.5, 0.0001, "on the way back")
	check_near(SkipMinigame.sweep(1.25, 1.0), 0.5, 0.0001, "repeats")


func test_stone_piles_face_open_water() -> void:
	var root := Engine.get_main_loop().root as Window
	for location_id: StringName in [&"forest_pond", &"quiet_lake", &"mountain_lake", &"coast_pier"]:
		var map := WaterMap.load_for(location_id)
		var scene := (load(ContentDB.location(location_id).scene_path) as PackedScene).instantiate()
		root.add_child(scene)
		var piles: Array[StonePile] = []
		for node: Node in scene.get_children():
			if node is StonePile:
				piles.append(node)
		check_equal(piles.size(), 2, "%s has two stone piles" % location_id)
		for pile: StonePile in piles:
			var at := pile.global_position
			var ahead := at + pile.throw_direction() * 2.5  # the server's SKIP_REACH
			check(not map.is_water(at.x, at.z), "%s %s stands on land" % [location_id, pile.name])
			check(map.is_water(ahead.x, ahead.z), "%s %s has water 2.5 m ahead" % [location_id, pile.name])
			var far := at + pile.throw_direction() * 8.0
			check(map.is_water(far.x, far.z), "%s %s has open water further out" % [location_id, pile.name])
		root.remove_child(scene)
		scene.free()
