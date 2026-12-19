class_name TouchControls
extends Control
## On-screen controls for phones and tablets:
## - a joystick that appears wherever the thumb lands on the left half (push to the edge to run),
## - a jump button in the bottom-right corner, and a cast button just above it,
## - swiping on the right half turns the camera (reported with `camera_dragged`).
##
## The joystick and buttons press the same named input actions as the keyboard (move_*,
## run, jump, cast), so the player and fishing code don't change. Hidden on devices without a touchscreen;
## they appear as soon as the screen is touched.

## A finger swiped on the right half of the screen, by `relative` pixels.
signal camera_dragged(relative: Vector2)

const STICK_RADIUS := 80.0
const KNOB_RADIUS := 34.0
## Joystick movement smaller than this share of the radius is ignored.
const DEAD_ZONE := 0.15
## Pushing the joystick this far towards the edge makes the player run.
const RUN_THRESHOLD := 0.92
const JUMP_RADIUS := 56.0
const JUMP_MARGIN := Vector2(56.0, 64.0)
## Touches above this share of the screen height are left for the top bar (Menu button).
const TOP_BAR_SHARE := 0.2

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_vector := Vector2.ZERO
var _camera_finger := -1
## Where the stick and camera fingers last were. Drags are matched to the nearest finger, not only
## by number: phone browsers don't always keep a finger's number steady, which sent stick movement
## to the camera.
var _stick_last := Vector2.ZERO
var _camera_last := Vector2.ZERO
## A camera finger must move this far before it turns the camera, so a resting thumb or the edge of
## a hand on the screen doesn't make the camera wobble.
const CAMERA_START_DISTANCE := 15.0
var _camera_start := Vector2.ZERO
var _camera_swiping := false
var _jump_finger := -1
var _cast_finger := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()
	resized.connect(queue_redraw)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)


func _on_touch(event: InputEventScreenTouch) -> void:
	visible = true
	if event.pressed:
		if event.position.y < size.y * TOP_BAR_SHARE:
			return
		if _jump_finger == -1 and event.position.distance_to(_jump_center()) <= JUMP_RADIUS * 1.2:
			_jump_finger = event.index
			Input.action_press("jump")
		elif _cast_finger == -1 and event.position.distance_to(_cast_center()) <= JUMP_RADIUS * 1.2:
			_cast_finger = event.index
			_send_action("cast", true)
		elif _stick_finger == -1 and event.position.x < size.x * 0.5:
			_stick_finger = event.index
			_stick_origin = event.position
			_stick_last = event.position
			_set_stick(Vector2.ZERO)
		elif _camera_finger == -1 and event.position.x >= size.x * 0.5:
			_camera_finger = event.index
			_camera_last = event.position
			_camera_start = event.position
			_camera_swiping = false
	elif event.index == _jump_finger:
		_jump_finger = -1
		Input.action_release("jump")
	elif event.index == _cast_finger:
		_cast_finger = -1
		_send_action("cast", false)
	elif event.index == _stick_finger:
		_stick_finger = -1
		_set_stick(Vector2.ZERO)
	elif event.index == _camera_finger:
		_camera_finger = -1
	elif _stick_finger != -1 or _camera_finger != -1:
		# A finger lifted with a number we don't know: let go of whichever of ours was nearest.
		var stick_near := _stick_finger != -1 and (_camera_finger == -1 \
				or event.position.distance_to(_stick_last) <= event.position.distance_to(_camera_last))
		if stick_near:
			_stick_finger = -1
			_set_stick(Vector2.ZERO)
		else:
			_camera_finger = -1
	queue_redraw()


func _on_drag(event: InputEventScreenDrag) -> void:
	var finger := _finger_for(event)
	if finger == _stick_finger and finger != -1:
		_stick_last = event.position
		var offset := event.position - _stick_origin
		if offset.length() > STICK_RADIUS:
			# The base follows the thumb, so the stick never gets "stuck" at the edge.
			_stick_origin += offset.normalized() * (offset.length() - STICK_RADIUS)
			offset = event.position - _stick_origin
		_set_stick(offset / STICK_RADIUS)
		queue_redraw()
	elif finger == _camera_finger and finger != -1:
		_camera_last = event.position
		if not _camera_swiping and event.position.distance_to(_camera_start) >= CAMERA_START_DISTANCE:
			_camera_swiping = true
		if _camera_swiping:
			camera_dragged.emit(event.relative)


## Which of our fingers this drag belongs to: by number when that matches one finger, otherwise
## (or when both are down) the finger that was last nearest to where this drag came from.
func _finger_for(event: InputEventScreenDrag) -> int:
	var both := _stick_finger != -1 and _camera_finger != -1
	if not both:
		if event.index == _stick_finger or event.index == _camera_finger:
			return event.index
		return _stick_finger if _stick_finger != -1 else _camera_finger
	var from := event.position - event.relative
	return _stick_finger if from.distance_to(_stick_last) <= from.distance_to(_camera_last) else _camera_finger


func _set_stick(vector: Vector2) -> void:
	_stick_vector = vector if vector.length() >= DEAD_ZONE else Vector2.ZERO
	_press("move_right", maxf(_stick_vector.x, 0.0))
	_press("move_left", maxf(-_stick_vector.x, 0.0))
	_press("move_back", maxf(_stick_vector.y, 0.0))
	_press("move_forward", maxf(-_stick_vector.y, 0.0))
	_press("run", 1.0 if _stick_vector.length() >= RUN_THRESHOLD else 0.0)


static func _press(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


## Sends a press or release as an input event (not just a state), so code that listens for
## events, like the fishing controller, sees it exactly like a key press.
static func _send_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _jump_center() -> Vector2:
	return size - JUMP_MARGIN - Vector2.ONE * JUMP_RADIUS


func _cast_center() -> Vector2:
	return _jump_center() + Vector2(-JUMP_RADIUS * 0.6, -JUMP_RADIUS * 2.5)


func _draw() -> void:
	var light := Color(1, 1, 1, 0.22)
	var strong := Color(1, 1, 1, 0.5)
	# Jump button.
	var jump_color := strong if _jump_finger != -1 else light
	draw_circle(_jump_center(), JUMP_RADIUS, jump_color)
	draw_arc(_jump_center(), JUMP_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	draw_string(ThemeDB.fallback_font, _jump_center() + Vector2(-JUMP_RADIUS, 8.0), "JUMP",
		HORIZONTAL_ALIGNMENT_CENTER, JUMP_RADIUS * 2.0, 22, Color(1, 1, 1, 0.85))
	# Cast button.
	var cast_color := strong if _cast_finger != -1 else light
	draw_circle(_cast_center(), JUMP_RADIUS, cast_color)
	draw_arc(_cast_center(), JUMP_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	draw_string(ThemeDB.fallback_font, _cast_center() + Vector2(-JUMP_RADIUS, 8.0), "CAST",
		HORIZONTAL_ALIGNMENT_CENTER, JUMP_RADIUS * 2.0, 22, Color(1, 1, 1, 0.85))
	# Joystick: a faint hint where it usually sits, the real stick while a thumb is down.
	if _stick_finger == -1:
		var hint := Vector2(STICK_RADIUS + 64.0, size.y - STICK_RADIUS - 72.0)
		draw_arc(hint, STICK_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.25), 2.0)
		draw_circle(hint, KNOB_RADIUS, Color(1, 1, 1, 0.12))
	else:
		draw_circle(_stick_origin, STICK_RADIUS, Color(1, 1, 1, 0.15))
		draw_arc(_stick_origin, STICK_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
		draw_circle(_stick_origin + _stick_vector * STICK_RADIUS, KNOB_RADIUS, strong)
