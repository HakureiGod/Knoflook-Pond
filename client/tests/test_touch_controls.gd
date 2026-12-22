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


func test_the_webs_wrong_relative_is_ignored() -> void:
	var controls := _controls()
	var turned := [Vector2.ZERO]
	controls.camera_dragged.connect(func(r: Vector2) -> void: turned[0] += r)
	controls._on_touch(_touch(0, Vector2(200, 500), true))
	controls._on_touch(_touch(1, Vector2(1100, 400), true))
	# Like Godot's web version with two fingers down: `relative` measured from the other finger.
	for i: int in 10:
		controls._on_drag(_drag(1, Vector2(1100 + (i + 1) * 5, 400), Vector2(900, -100)))
	check_near(turned[0].x, 40.0, 0.01, "the camera turns by how far the finger really moved (from the step that passes 15 px)")
	check_near(turned[0].y, 0.0, 0.01, "and not up or down")
	controls.free()


func test_a_sliding_cast_finger_never_moves_the_stick() -> void:
	var controls := _controls()
	controls._on_touch(_touch(0, Vector2(200, 500), true))
	controls._on_drag(_drag(0, Vector2(200, 440), Vector2(0, -60)))
	var before: Vector2 = controls._stick_vector
	var cast_at: Vector2 = controls._cast_center()
	controls._on_touch(_touch(1, cast_at, true))
	for i: int in 5:
		controls._on_drag(_drag(1, cast_at + Vector2(i * 6, 0), Vector2(6, 0)))
	check_equal(controls._stick_vector, before, "the stick stays with its own thumb")
	controls._on_touch(_touch(1, cast_at, false))
	controls._on_touch(_touch(0, Vector2(200, 440), false))
	controls.free()
	Input.action_release("cast")


func test_the_use_button_pops_up_for_e_prompts() -> void:
	var controls := _controls()
	var at: Vector2 = controls._use_center()
	controls._on_touch(_touch(0, at, true))
	check(not Input.is_action_pressed("interact"), "no USE button without something to use")
	controls._on_touch(_touch(0, at, false))
	controls.use_available = true
	controls._on_touch(_touch(1, at, true))
	check_equal(controls._use_finger, 1, "the USE button takes the tap")
	check_equal(controls._stick_finger, -1, "and the stick doesn't")
	controls._on_touch(_touch(1, at, false))
	check_equal(controls._use_finger, -1, "let go")
	controls.free()


func test_prompts_in_touch_words() -> void:
	check_equal(GameWorld.touch_words("Press E to sit"), "Tap USE to sit", "E is USE")
	check_equal(GameWorld.touch_words("Hold F or left click to cast"), "Hold CAST to cast", "F is CAST")


func test_a_tapped_dash_lasts_until_the_stick_is_let_go() -> void:
	var controls := _controls()
	controls._on_touch(_touch(0, Vector2(200, 500), true))
	controls._on_drag(_drag(0, Vector2(200, 440), Vector2(0, -60)))
	controls._on_touch(_touch(1, controls._dash_center(), true))
	check(Input.is_action_pressed("dash"), "pressed")
	controls._on_touch(_touch(1, controls._dash_center(), false))
	check(Input.is_action_pressed("dash"), "a tap keeps dashing")
	controls._on_touch(_touch(0, Vector2(200, 440), false))
	check(not Input.is_action_pressed("dash"), "letting go of the stick ends it")
	controls._on_touch(_touch(1, controls._dash_center(), true))
	controls._on_touch(_touch(1, controls._dash_center(), false))
	check(not Input.is_action_pressed("dash"), "a tap while standing still does nothing")
	controls.free()


func test_a_second_tap_stops_the_dash() -> void:
	var controls := _controls()
	controls._on_touch(_touch(0, Vector2(200, 500), true))
	controls._on_drag(_drag(0, Vector2(200, 440), Vector2(0, -60)))
	for i: int in 2:
		controls._on_touch(_touch(1, controls._dash_center(), true))
		controls._on_touch(_touch(1, controls._dash_center(), false))
	check(not Input.is_action_pressed("dash"), "off again")
	controls._on_touch(_touch(0, Vector2(200, 440), false))
	controls.free()


func test_the_touch_buttons_do_not_overlap() -> void:
	var controls := _controls()
	var big := TouchControls.JUMP_RADIUS
	var small := TouchControls.SMALL_RADIUS
	var buttons: Array = [[controls._jump_center(), big], [controls._cast_center(), big], [controls._use_center(), big],
		[controls._dash_center(), small], [controls._crouch_center(), small]]
	for i: int in buttons.size():
		for j: int in range(i + 1, buttons.size()):
			var a: Vector2 = buttons[i][0]
			check(a.distance_to(buttons[j][0]) >= float(buttons[i][1]) + float(buttons[j][1]), "buttons %d and %d" % [i, j])
		var center: Vector2 = buttons[i][0]
		check(center.x + float(buttons[i][1]) <= 1280.0, "button %d is on the screen" % i)
	controls.free()
