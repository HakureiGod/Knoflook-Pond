extends TestCase
## Tests for the touch controls: the movement stick must never turn the camera.


func _controls() -> TouchControls:
	var controls := TouchControls.new()
	controls.size = Vector2(1280, 720)
	return controls


func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event


func _drag(index: int, at: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = relative
	return event


func test_a_resting_thumb_does_not_wobble_the_camera() -> void:
	var controls := _controls()
	var turned := [0.0]
	controls.camera_dragged.connect(func(r: Vector2) -> void: turned[0] += r.length())
	controls._on_touch(_touch(0, Vector2(200, 500), true))   # the stick
	controls._on_touch(_touch(1, Vector2(1100, 400), true))  # a resting thumb on the right
	for i: int in 30:
		controls._on_drag(_drag(0, Vector2(200 + i * 2, 500), Vector2(2, 0)))
		controls._on_drag(_drag(1, Vector2(1100 + (i % 3) - 1, 400 + (i % 2)), Vector2((i % 3) - 1, i % 2)))
	check_equal(turned[0], 0.0, "small trembles of a resting touch don't turn the camera")
	controls._on_drag(_drag(1, Vector2(1140, 400), Vector2(40, 0)))
	check(turned[0] > 0.0, "a real swipe does")
	controls.free()


func test_stick_drags_with_a_changed_number_still_move() -> void:
	var controls := _controls()
	var turned := [0.0]
	controls.camera_dragged.connect(func(r: Vector2) -> void: turned[0] += r.length())
	controls._on_touch(_touch(0, Vector2(200, 500), true))
	controls._on_touch(_touch(1, Vector2(1100, 400), true))
	# The browser reports the stick thumb's movement under the other finger's number.
	for i: int in 20:
		controls._on_drag(_drag(1, Vector2(200 + i * 4, 500), Vector2(4, 0)))
	check_equal(turned[0], 0.0, "stick movement never turns the camera")
	check(controls._stick_vector.x > 0.5, "it moves the stick instead")
	controls._on_touch(_touch(7, Vector2(280, 500), false))
	check_equal(controls._stick_finger, -1, "an unknown lift lets go of the nearest finger")
	controls.free()
	Input.action_release("move_right")
	Input.action_release("run")
