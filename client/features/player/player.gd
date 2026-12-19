class_name Player
extends CharacterBody3D
## The local player's body: walks relative to the camera, runs, jumps, and turns to face
## the direction it moves.
##
## Reads only named input actions (move_*, run, jump), so keyboard, gamepad and, later,
## touch controls all drive it the same way. Movement is local and instant; online, the
## server will only sanity-check positions (see the blueprint's multiplayer plan).

const WALK_SPEED := 3.5
const RUN_SPEED := 6.5
## How quickly the player reaches full speed and stops, in m/s per second.
const ACCELERATION := 28.0
const DECELERATION := 36.0
## Share of normal control the player keeps while in the air.
const AIR_CONTROL := 0.35
## Jump shape: how high a full jump goes and how long it takes to reach the top.
## Gravity and launch speed are worked out from these, so they're the only two to tune.
const JUMP_HEIGHT := 1.2
const JUMP_TIME_TO_APEX := 0.3
## Falling is this much stronger than rising, which makes jumps feel heavy.
const FALL_GRAVITY_MULTIPLIER := 1.7
## Letting go of jump early keeps only this share of the upward speed (short hops).
const JUMP_CUT_MULTIPLIER := 0.45
const MAX_FALL_SPEED := 20.0
## How quickly the body turns towards the movement direction. Higher = snappier.
const TURN_SPEED := 12.0
## A jump still works this long after walking off an edge (seconds).
const COYOTE_TIME := 0.12
## A jump pressed this long before landing still happens on landing (seconds).
const JUMP_BUFFER := 0.12

## While true the player ignores move and jump input (e.g. while fishing). Gravity still works.
var movement_locked := false

@onready var _visual: Node3D = $Visual

var _jump_gravity: float = 2.0 * JUMP_HEIGHT / (JUMP_TIME_TO_APEX * JUMP_TIME_TO_APEX)
var _jump_velocity: float = 2.0 * JUMP_HEIGHT / JUMP_TIME_TO_APEX
var _time_since_floor := 0.0
## Metres walked since the last footstep sound, and whether we were on the floor last frame.
var _stride := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
## What the player is doing besides walking ("" = nothing; see Poses), and since when.
var pose: StringName = &""
var _pose_time := 0.0
var _bubble: Label3D
var _time_since_jump_pressed := INF
## Smoothing between physics steps: the body moves 60 times a second, but phones draw frames at
## an uneven pace (some frames get two steps, some none), which made the character jerk against
## the camera. The model is drawn between the last two physics positions instead.
var _previous_position := Vector3.ZERO
var _current_position := Vector3.ZERO
## Moving further than this between two steps is a teleport (sitting down, travel): no smoothing.
const TELEPORT_DISTANCE := 1.5


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if not movement_locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not pose.is_empty() and not movement_locked and (input.length() > 0.2 or Input.is_action_just_pressed("jump")):
		set_pose(&"")  # moving ends sitting and emotes
	if Poses.is_sitting(pose):
		velocity = Vector3.ZERO
		_remember_step()
		return  # stays put on the seat (no sliding, no gravity)
	var direction := _camera_relative(input)
	_apply_horizontal(direction, delta)
	_apply_vertical(delta)
	_fall_speed = maxf(-velocity.y, 0.0)
	move_and_slide()
	_remember_step()
	if direction.length() > 0.1:
		_turn_towards(direction, delta)
	_play_movement_sounds(delta)


## Turns the body to face `direction` right away (only its flat part counts).
func face_direction(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length() > 0.001:
		_visual.rotation.y = atan2(-direction.x, -direction.z)


## The flat direction the body faces.
func facing() -> Vector3:
	var forward := -_visual.global_basis.z
	forward.y = 0.0
	return forward.normalized()


## Where the body is drawn this frame: between the last two physics positions.
func smooth_position() -> Vector3:
	if global_position.distance_to(_current_position) > TELEPORT_DISTANCE:
		return global_position  # moved since the last step (a teleport): no smoothing
	return _previous_position.lerp(_current_position, Engine.get_physics_interpolation_fraction())


func _remember_step() -> void:
	if global_position.distance_to(_current_position) > TELEPORT_DISTANCE:
		_previous_position = global_position
	else:
		_previous_position = _current_position
	_current_position = global_position


func _process(delta: float) -> void:
	# Draw the model at the smoothed spot (only the model moves; the body stays where physics put it).
	_visual.position = smooth_position() - global_position
	_pose_time += delta
	if Poses.ONE_SHOT_SECONDS.has(pose) and _pose_time >= Poses.ONE_SHOT_SECONDS[pose]:
		set_pose(&"")
	var model := _visual.get_node_or_null("Character") as Node3D
	if model != null:
		Poses.apply(model, pose, _pose_time)
	if _bubble == null:
		_bubble = Poses.make_bubble()
		_visual.add_child(_bubble)  # moves with the smoothed model
	Poses.show_bubble(_bubble, pose, _pose_time)


## Starts a pose ("" = stand normally) and tells the authority, so others see it online.
func set_pose(new_pose: StringName) -> void:
	if new_pose == pose or not new_pose in Poses.ALL:
		return
	pose = new_pose
	_pose_time = 0.0
	GameSession.authority.request_pose(pose)


## Sits down on `seat`: moves to its spot and faces the way it faces.
func sit(seat: Seat) -> void:
	velocity = Vector3.ZERO
	global_position = seat.global_position
	face_direction(-seat.global_basis.z)
	set_pose(seat.pose())


## Plays an emote (wave, cheer, dance or nap); not while sitting.
func emote(emote_name: StringName) -> void:
	if emote_name in Poses.EMOTES and not Poses.is_sitting(pose):
		set_pose(emote_name)


## The node holding the body's meshes (things like a fishing rod attach here).
## Shows the player as `appearance` (CharacterModel) instead of the plain starting capsule.
func apply_appearance(appearance: Appearance) -> void:
	for part: String in ["Body", "EyeLeft", "EyeRight", "Hat"]:
		var node := _visual.get_node_or_null(part) as Node3D
		if node != null:
			node.visible = false
	var old := _visual.get_node_or_null("Character")
	if old != null:
		old.name = "CharacterOld"
		old.queue_free()
	_visual.add_child(CharacterModel.create(appearance))


func visual_root() -> Node3D:
	return _visual


## True while moving faster than a slow shuffle (useful for animations later).
func is_moving() -> bool:
	return Vector2(velocity.x, velocity.z).length() > 0.3


func _apply_horizontal(direction: Vector3, delta: float) -> void:
	var speed: float = RUN_SPEED if Input.is_action_pressed("run") else WALK_SPEED
	var rate: float = ACCELERATION if direction != Vector3.ZERO else DECELERATION
	if not is_on_floor():
		rate *= AIR_CONTROL
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(direction * speed, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _apply_vertical(delta: float) -> void:
	if is_on_floor():
		_time_since_floor = 0.0
	else:
		_time_since_floor += delta
		var gravity: float = _jump_gravity if velocity.y > 0.0 else _jump_gravity * FALL_GRAVITY_MULTIPLIER
		velocity.y = maxf(velocity.y - gravity * delta, -MAX_FALL_SPEED)

	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= JUMP_CUT_MULTIPLIER

	if Input.is_action_just_pressed("jump") and not movement_locked:
		_time_since_jump_pressed = 0.0
	else:
		_time_since_jump_pressed += delta

	if _time_since_jump_pressed <= JUMP_BUFFER and _time_since_floor <= COYOTE_TIME:
		velocity.y = _jump_velocity
		Sound.play(&"jump", 0.8)
		_time_since_jump_pressed = INF
		_time_since_floor = INF


## A footstep every STEP_LENGTH metres on the ground (wood on the pier), and a thud on landing.
const STEP_LENGTH := 0.75

func _play_movement_sounds(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and _fall_speed > 2.0:
		Sound.play(&"land", clampf(_fall_speed / 8.0, 0.4, 1.0))
		_stride = 0.0
	_was_on_floor = on_floor
	if not on_floor:
		return
	_stride += Vector2(velocity.x, velocity.z).length() * delta
	if _stride >= STEP_LENGTH:
		_stride = 0.0
		Sound.play(&"step_wood" if _on_wood() else &"step_grass", 0.7, 0.12)


func _on_wood() -> bool:
	for i: int in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().y > 0.7 and collision.get_collider() is Node \
				and (collision.get_collider() as Node).is_in_group(&"wood"):
			return true
	return false


## Turns the 2D input into a flat 3D direction, where "forward" is wherever the camera looks.
func _camera_relative(input: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(input.x, 0.0, input.y).limit_length(1.0)
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var right := camera.global_basis.x
	right.y = 0.0
	return (right.normalized() * input.x - forward.normalized() * input.y).limit_length(1.0)


## Rotates only the visual model, so the collision capsule never turns into walls.
func _turn_towards(direction: Vector3, delta: float) -> void:
	var target_yaw := atan2(-direction.x, -direction.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-TURN_SPEED * delta))
