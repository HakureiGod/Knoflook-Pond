class_name FollowCamera
extends Node3D
## Third-person camera that follows a target.
##
## Rotate: hold the right mouse button and drag, use Z/C, the gamepad's right stick, or swipe
## on a touchscreen (see TouchControls and add_touch_drag()).
## Zoom: mouse wheel. A SpringArm3D finds how close the camera must come to stay above the
## ground (physics layer 2, "camera": only the ground is on it). Trees, rocks and stalls don't
## push the camera: dodging them made it jump around while walking, so it may see through them.
## The camera follows that distance smoothly: in quickly, back out slowly.
## Reads only named input actions (camera_*, zoom_*).

## The node to follow, usually the Player.
## Set while typing in chat, so the camera keys (arrow keys) only move the text cursor.
var input_blocked := false

@export var target: Node3D
## Height of the point the camera looks at, above the target's feet (metres).
@export var look_height := 1.2
@export var follow_smoothing := 12.0
## Radians of rotation per pixel of mouse drag.
@export var mouse_sensitivity := 0.008
## Radians of rotation per pixel of touch swipe.
@export var touch_sensitivity := 0.006
## Radians per second when rotating with keys or the right stick.
@export var turn_speed := 2.2
@export_range(-89.0, 0.0) var min_pitch_degrees := -65.0
@export_range(-89.0, 30.0) var max_pitch_degrees := 10.0
@export var min_distance := 2.5
@export var max_distance := 10.0
@export var zoom_step := 0.75
@export var zoom_smoothing := 10.0
## How far to the right the camera moves in over-the-shoulder view (metres).
@export var shoulder_distance := 1.0
## How fast the camera moves in when something is in the way, and back out when it's clear.
@export var obstacle_in_speed := 18.0
@export var obstacle_out_speed := 3.0
## Showing off a catch: how close the camera comes, how far it looks down, and how much higher it
## looks (the fish is held above the head).
@export var show_distance := 2.9
@export var show_pitch_degrees := -6.0
@export var show_look_up := 0.35

@onready var _pivot: Node3D = $Pivot
@onready var _arm: SpringArm3D = $Pivot/SpringArm3D
@onready var _camera: Camera3D = $Pivot/Camera3D

var _yaw := 0.0
var _pitch := deg_to_rad(-22.0)
var _distance := 5.5
var _shoulder := 0.0
var _shoulder_target := 0.0
## 0 = the normal view, 1 = close up on the player (see set_show_off).
var _show := 0.0
var _show_target := 0.0
var _show_from_pitch := 0.0
## How far the camera actually is from the pivot (follows the arm's hit length smoothly).
var _camera_distance := 5.5
## A gamepad's right stick only turns the camera after one of its buttons was pressed: some phones
## report a sensor as a "gamepad" whose stick always leans a little, which turned the camera by itself.
static var gamepad_confirmed := false


func _ready() -> void:
	# Move independently of the parent, so the camera can lag behind the target smoothly.
	top_level = true
	_arm.spring_length = _distance
	if target != null:
		global_position = _look_point()
		if target is CollisionObject3D:
			_arm.add_excluded_object((target as CollisionObject3D).get_rid())


func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button != null and button.pressed:
		gamepad_confirmed = true


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if TouchControls.is_finger_mouse(event):
		return  # a finger's pretend mouse: touch turns the camera through TouchControls only
	if motion != null and Input.is_action_pressed("camera_drag"):
		rotate_view(motion.relative * mouse_sensitivity)
	elif event.is_action_pressed("zoom_in"):
		_distance = clampf(_distance - zoom_step, min_distance, max_distance)
	elif event.is_action_pressed("zoom_out"):
		_distance = clampf(_distance + zoom_step, min_distance, max_distance)


## Turns the camera: x = left/right, y = up/down, in radians.
func rotate_view(amount: Vector2) -> void:
	_yaw -= amount.x
	_pitch = clampf(_pitch - amount.y, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


## Turns the camera by a touch swipe of `relative` screen pixels.
func add_touch_drag(relative: Vector2) -> void:
	rotate_view(relative * touch_sensitivity)


func _process(delta: float) -> void:
	var keys := Input.is_physical_key_pressed(KEY_Z) or Input.is_physical_key_pressed(KEY_C)
	var look := Vector2.ZERO
	if not input_blocked and (keys or gamepad_confirmed):
		look = Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
	_yaw -= look.x * turn_speed * delta
	_pitch = clampf(_pitch - look.y * turn_speed * delta,
		deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))

	if target != null:
		global_position = global_position.lerp(_look_point(), 1.0 - exp(-follow_smoothing * delta))
	rotation = Vector3(0.0, _yaw, 0.0)
	_show = lerpf(_show, _show_target, 1.0 - exp(-9.0 * delta))
	# Close up, the player can still look round: their own up and down is added to the show's angle.
	var show_pitch := clampf(deg_to_rad(show_pitch_degrees) + _pitch - _show_from_pitch,
		deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))
	_pivot.rotation = Vector3(lerpf(_pitch, show_pitch, _show), 0.0, 0.0)
	var wanted := lerpf(_distance, minf(_distance, show_distance), _show_target)
	_arm.spring_length = lerpf(_arm.spring_length, wanted, 1.0 - exp(-zoom_smoothing * delta))
	_shoulder = lerpf(_shoulder, _shoulder_target, 1.0 - exp(-6.0 * delta))
	_pivot.position = Vector3(_shoulder, show_look_up * _show, 0.0)
	var free_length := _arm.get_hit_length()
	var speed := obstacle_in_speed if free_length < _camera_distance else obstacle_out_speed
	_camera_distance = lerpf(_camera_distance, free_length, 1.0 - exp(-speed * delta))
	_camera.position = Vector3(0.0, 0.0, minf(_camera_distance, _arm.spring_length))


## Over-the-shoulder view: moves the camera to the right of the target so it doesn't block
## what's in front (e.g. the bobber while fishing).
func set_over_shoulder(enabled: bool) -> void:
	_shoulder_target = shoulder_distance if enabled else 0.0


## Close-up of the player showing off a catch, a little to the left so the catch card fits beside
## them; and back to the normal view.
func set_show_off(enabled: bool) -> void:
	_show_target = 1.0 if enabled else 0.0
	if enabled:
		_show_from_pitch = _pitch
		_shoulder_target = shoulder_distance * 0.55


## Points the camera so it looks the same way as `direction` (used to start behind the player).
func face(direction: Vector3) -> void:
	_yaw = atan2(-direction.x, -direction.z)


func _look_point() -> Vector3:
	# The player's smoothed position, so the camera moves as evenly as the drawn character.
	var feet: Vector3 = (target as Player).smooth_position() if target is Player else target.global_position
	return feet + Vector3.UP * look_height
