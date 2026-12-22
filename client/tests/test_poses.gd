extends TestCase
## Tests for sitting and emotes.


func test_every_seat_kind_has_a_sitting_pose() -> void:
	for kind: int in Seat.Kind.size():
		var seat := Seat.new()
		seat.kind = kind
		check(Poses.SEATS.has(seat.pose()) and seat.pose() in Poses.ALL, "%s" % seat.pose())
		seat.free()


func test_the_pose_list_matches_the_server() -> void:
	var text := FileAccess.get_file_as_string("res://../server/src/rooms/LocationRoom.ts")
	if text.is_empty():
		return  # the server folder isn't next to the game (e.g. an exported copy)
	var expected := "export const POSES = [%s];" % ", ".join(Poses.ALL.map(func(p: StringName) -> String: return "\"%s\"" % p))
	check(text.contains(expected), "server has: " + expected)


func test_poses_move_the_model_and_standing_resets_it() -> void:
	var model := Node3D.new()
	Poses.apply(model, &"nap", 1.0)
	check(model.rotation.x > 1.0, "lying down")
	Poses.apply(model, &"sit_log", 0.0)
	check(model.scale.y < 1.0 and model.position.y > 0.0, "sitting on the log")
	Poses.apply(model, &"", 0.0)
	check(model.position == Vector3.ZERO and model.rotation == Vector3.ZERO and model.scale == Vector3.ONE, "standing")
	model.free()


func test_the_server_allows_a_dash() -> void:
	var text := FileAccess.get_file_as_string("res://../server/src/rooms/LocationRoom.ts")
	if text.is_empty():
		return
	check(text.contains("export const TOP_SPEED = %s;" % String.num(Player.DASH_SPEED)), "TOP_SPEED is the dash speed")
	check_near(Player.DASH_SPEED, Player.WALK_SPEED * 2.5, 0.001, "2.5 times walking")


func test_crouching_makes_the_model_lower() -> void:
	var model := Node3D.new()
	Poses.apply(model, &"crouch", 1.0)
	check(model.scale.y < 0.7, "lower")
	Poses.apply(model, &"dash", 1.0)
	check(model.scale.y == 1.0 and model.rotation.x < 0.0, "a dash leans forward")
	model.free()
