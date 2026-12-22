class_name TouchControls
extends Control
## On-screen controls for phones and tablets:
## - a joystick that appears wherever the thumb lands on the left half (push to the edge to run),
## - a jump button in the bottom-right corner, a cast button just above it, and smaller DASH and
##   CROUCH buttons round those: hold them, or tap (a tapped dash lasts until you stop moving, a
##   tapped crouch until the next tap),
## - swiping on the right half turns the camera (reported with `camera_dragged`).
##
## The joystick and buttons press the same named input actions as the keyboard (move_*,
## run, dash, crouch, jump, cast), so the player and fishing code don't change. Hidden on devices without a touchscreen;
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
const SMALL_RADIUS := 42.0
## A DASH press shorter than this keeps dashing until the stick is let go.
const TAP_MS := 250
const JUMP_MARGIN := Vector2(56.0, 64.0)
## Touches above this share of the screen height are left for the top bar (Menu button).
const TOP_BAR_SHARE := 0.2

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_vector := Vector2.ZERO
var _camera_finger := -1
## Where each finger on the screen last was, by finger number. The game works out how far a finger
## moved from this itself: Godot's web version reports a wrong `relative` while two fingers are
## down (it compares with the other finger's old position), which made the camera spaz.
var _finger_positions: Dictionary = {}
## A camera finger must move this far before it turns the camera, so a resting thumb or the edge of
## a hand on the screen doesn't make the camera wobble.
const CAMERA_START_DISTANCE := 15.0
var _camera_start := Vector2.ZERO
var _camera_swiping := false
var _jump_finger := -1
var _cast_finger := -1
var _use_finger := -1
var _dash_finger := -1
var _dash_pressed_ms := 0
var _dash_on := false
var _crouch_finger := -1
## Lights up the CROUCH button (GameWorld keeps it in step with the player).
var crouched := false:
	set(value):
		if crouched != value:
			crouched = value
			queue_redraw()
## Shows the USE button (the touch E key): GameWorld sets it while a "Press E" prompt shows.
var use_available := false:
	set(value):
		use_available = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()
	resized.connect(queue_redraw)


## True for a mouse event that really comes from a finger: Godot's own pretend mouse, and on phone
## browsers every mouse event (the browser turns taps into clicks that look real). Fishing and
## the camera ignore these; on touch they use the CAST button and right-half swipes.
static func is_finger_mouse(event: InputEvent) -> bool:
	if not event is InputEventMouse:
		return false
	return event.device == InputEvent.DEVICE_ID_EMULATION or OS.has_feature("web_android") or OS.has_feature("web_ios")


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)


func _on_touch(event: InputEventScreenTouch) -> void:
	visible = true
	if event.pressed:
		_finger_positions[event.index] = event.position
	else:
		_finger_positions.erase(event.index)
	if event.pressed:
		if event.position.y < size.y * TOP_BAR_SHARE:
			return
		if _jump_finger == -1 and event.position.distance_to(_jump_center()) <= JUMP_RADIUS * 1.2:
			_jump_finger = event.index
			Input.action_press("jump")
		elif _cast_finger == -1 and event.position.distance_to(_cast_center()) <= JUMP_RADIUS * 1.2:
			_cast_finger = event.index
			_send_action("cast", true)
		elif _dash_finger == -1 and event.position.distance_to(_dash_center()) <= SMALL_RADIUS * 1.2:
			_dash_finger = event.index
			_dash_pressed_ms = -TAP_MS if _dash_on else Time.get_ticks_msec()  # a tap while dashing stops it
			_set_dash(true)
		elif _crouch_finger == -1 and event.position.distance_to(_crouch_center()) <= SMALL_RADIUS * 1.2:
			_crouch_finger = event.index
			Input.action_press("crouch")
		elif use_available and _use_finger == -1 and event.position.distance_to(_use_center()) <= JUMP_RADIUS * 1.2:
			_use_finger = event.index
			_send_action("interact", true)
		elif _stick_finger == -1 and event.position.x < size.x * 0.5:
			_stick_finger = event.index
			_stick_origin = event.position
			_set_stick(Vector2.ZERO)
		elif _camera_finger == -1 and event.position.x >= size.x * 0.5:
			_camera_finger = event.index
			_camera_start = event.position
			_camera_swiping = false
	elif event.index == _jump_finger:
		_jump_finger = -1
		Input.action_release("jump")
	elif event.index == _cast_finger:
		_cast_finger = -1
		_send_action("cast", false)
	elif event.index == _use_finger:
		_use_finger = -1
		_send_action("interact", false)
	elif event.index == _dash_finger:
		_dash_finger = -1
		var tapped := _dash_pressed_ms >= 0 and Time.get_ticks_msec() - _dash_pressed_ms <= TAP_MS
		if not tapped or _stick_vector == Vector2.ZERO:
			_set_dash(false)
	elif event.index == _crouch_finger:
		_crouch_finger = -1
		Input.action_release("crouch")
	elif event.index == _stick_finger:
		_stick_finger = -1
		_set_stick(Vector2.ZERO)
		if _dash_finger == -1:
			_set_dash(false)
	elif event.index == _camera_finger:
		_camera_finger = -1
	queue_redraw()


func _on_drag(event: InputEventScreenDrag) -> void:
	var previous: Vector2 = _finger_positions.get(event.index, event.position)
	_finger_positions[event.index] = event.position
	var moved := event.position - previous  # not event.relative: wrong on the web with two fingers
	# Only the finger that started on the stick moves it, and only the camera finger turns the camera
	# (a finger on JUMP or CAST that slides a little does neither).
	if event.index == _stick_finger:
		var offset := event.position - _stick_origin
		if offset.length() > STICK_RADIUS:
			# The base follows the thumb, so the stick never gets "stuck" at the edge.
			_stick_origin += offset.normalized() * (offset.length() - STICK_RADIUS)
			offset = event.position - _stick_origin
		_set_stick(offset / STICK_RADIUS)
		queue_redraw()
	elif event.index == _camera_finger:
		if not _camera_swiping and event.position.distance_to(_camera_start) >= CAMERA_START_DISTANCE:
			_camera_swiping = true
		if _camera_swiping:
			camera_dragged.emit(moved)


func _set_dash(on: bool) -> void:
	if on == _dash_on:
		return
	_dash_on = on
	_press("dash", 1.0 if on else 0.0)
	queue_redraw()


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


func _dash_center() -> Vector2:
	return _cast_center() + Vector2(-JUMP_RADIUS * 1.9, -JUMP_RADIUS * 0.1)


func _crouch_center() -> Vector2:
	return _cast_center() + Vector2(JUMP_RADIUS * 1.2, -JUMP_RADIUS * 1.75)


## The USE button sits to the left of JUMP, where the thumb reaches easily.
func _use_center() -> Vector2:
	return _jump_center() + Vector2(-JUMP_RADIUS * 2.6, -JUMP_RADIUS * 0.4)


func _draw_small(center: Vector2, text: String, on: bool) -> void:
	draw_circle(center, SMALL_RADIUS, Color(1, 1, 1, 0.5 if on else 0.22))
	draw_arc(center, SMALL_RADIUS, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
	draw_string(ThemeDB.fallback_font, center + Vector2(-SMALL_RADIUS, 6.0), text,
		HORIZONTAL_ALIGNMENT_CENTER, SMALL_RADIUS * 2.0, 17, Color(1, 1, 1, 0.85))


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
	_draw_small(_dash_center(), "DASH", _dash_on)
	_draw_small(_crouch_center(), "CROUCH", crouched)
	# Use button (only while there's something to use): bright, so it's noticed when it pops up.
	if use_available:
		var use_color := Color(1.0, 0.85, 0.4, 0.75) if _use_finger != -1 else Color(1.0, 0.82, 0.35, 0.45)
		draw_circle(_use_center(), JUMP_RADIUS, use_color)
		draw_arc(_use_center(), JUMP_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.8), 3.0)
		draw_string(ThemeDB.fallback_font, _use_center() + Vector2(-JUMP_RADIUS, 8.0), "USE",
			HORIZONTAL_ALIGNMENT_CENTER, JUMP_RADIUS * 2.0, 24, Color(1, 1, 1, 0.95))
	# Joystick: a faint hint where it usually sits, the real stick while a thumb is down.
	if _stick_finger == -1:
		var hint := Vector2(STICK_RADIUS + 64.0, size.y - STICK_RADIUS - 72.0)
		draw_arc(hint, STICK_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.25), 2.0)
		draw_circle(hint, KNOB_RADIUS, Color(1, 1, 1, 0.12))
	else:
		draw_circle(_stick_origin, STICK_RADIUS, Color(1, 1, 1, 0.15))
		draw_arc(_stick_origin, STICK_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
		draw_circle(_stick_origin + _stick_vector * STICK_RADIUS, KNOB_RADIUS, strong)
