extends TestCase
## Tests for travelling between locations (TravelRules and LocalAuthority.request_travel).


func _authority_at_level(level: int) -> LocalAuthority:
	var authority := LocalAuthority.new()
	var settings := ContentDB.fishing_settings()
	var xp := 0
	for i: int in range(1, level):
		xp += ProgressionRules.xp_to_next(i, settings)
	authority.player.xp = xp
	return authority


func test_quiet_lake_is_built() -> void:
	var lake := ContentDB.location(&"quiet_lake")
	check(lake != null and lake.is_built(), "Quiet Lake has a scene")
	check_equal(lake.unlock_level, 5, "unlocks at level 5")


func test_low_level_is_refused() -> void:
	var authority := _authority_at_level(4)
	var refused: Array = []
	var completed: Array = []
	authority.travel_refused.connect(func(id: StringName, reason: String) -> void: refused.append([id, reason]))
	authority.travel_completed.connect(func(id: StringName) -> void: completed.append(id))
	authority.request_travel(&"quiet_lake")
	check_equal(completed.size(), 0, "no travel at level 4")
	check_equal(refused.size(), 1, "one refusal")
	check(String(refused[0][1]).contains("level 5"), "the reason names the level")
	check(authority.location_id != &"quiet_lake", "still not at the lake")


func test_high_enough_level_travels_and_remembers() -> void:
	var authority := _authority_at_level(5)
	var completed: Array[StringName] = []
	authority.travel_completed.connect(func(id: StringName) -> void: completed.append(id))
	authority.request_travel(&"quiet_lake")
	check_equal(completed, [&"quiet_lake"] as Array[StringName], "travelled")
	check_equal(authority.location_id, &"quiet_lake", "authority location")
	check_equal(authority.player.location_id, &"quiet_lake", "saved location")


func test_unbuilt_and_unknown_places_are_refused() -> void:
	var authority := _authority_at_level(50)
	var reasons: Array[String] = []
	authority.travel_refused.connect(func(_id: StringName, reason: String) -> void: reasons.append(reason))
	# Every place is built now, so pretend one isn't for a moment.
	var coast := ContentDB.location(&"coast_pier")
	var scene := coast.scene_path
	coast.scene_path = ""
	authority.request_travel(&"coast_pier")
	coast.scene_path = scene
	authority.request_travel(&"atlantis")
	check_equal(reasons.size(), 2, "both refused")
	check(reasons[0].contains("isn't open yet"), "unbuilt location")


func test_the_coast_opens_at_level_15() -> void:
	var low := _authority_at_level(14)
	low.request_travel(&"coast_pier")
	check(low.location_id != &"coast_pier", "level 14 can't go yet")
	var high := _authority_at_level(15)
	high.request_travel(&"coast_pier")
	check_equal(high.location_id, &"coast_pier", "level 15 can")


func test_debug_skip_works_once() -> void:
	var authority := _authority_at_level(1)
	authority.debug_skip_unlocks = true
	authority.request_travel(&"quiet_lake")
	check_equal(authority.location_id, &"quiet_lake", "skip lets a level 1 player in")
	authority.request_travel(&"forest_pond")
	authority.request_travel(&"quiet_lake")
	check_equal(authority.location_id, &"forest_pond", "the skip only lasts one request")


func test_travelling_cancels_fishing() -> void:
	var authority := _authority_at_level(5)
	authority.request_travel(&"forest_pond")
	authority.request_cast(&"pier_end", &"worm")
	authority.request_travel(&"quiet_lake")
	check_equal(authority._cast_state, LocalAuthority.CastState.NONE, "the cast is cancelled")


func test_location_survives_saving() -> void:
	var state := PlayerState.new()
	state.location_id = &"quiet_lake"
	check_equal(PlayerState.from_dict(state.to_dict()).location_id, &"quiet_lake", "location round trip")
	check_equal(PlayerState.from_dict({}).location_id, &"forest_pond", "old saves start at the pond")
