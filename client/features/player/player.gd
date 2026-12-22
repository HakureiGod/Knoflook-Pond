class_name Player
extends CharacterBody3D
## The local player's body: walks relative to the camera, dashes, crouches, jumps, and turns to face
## the direction it moves. ("run" is the touch joystick pushed to its edge.)
##
## Reads only named input actions (move_*, run, dash, crouch, jump), so keyboard, gamepad and
## touch controls all drive it the same way. Movement is local and instant; online, the
## server will only sanity-check positions (see the blueprint's multiplayer plan).

const WALK_SPEED := 3.5
const RUN_SPEED := 6.5
## The fastest a player moves on the ground. The server allows for it (LocationRoom.ts TOP_SPEED).
const DASH_SPEED := WALK_SPEED * 2.5
const CROUCH_SPEED := WALK_SPEED * 0.5
## A dash gets up to speed this much quicker than walking.
const DASH_ACCELERATION := 2.5
## Pressing crouch shorter than this keeps the player down until the next press; longer, and they
## stand up when it's let go.
const CROUCH_TAP_SECONDS := 0.25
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
## Holding a fishing rod (FishingController).
var fishing := false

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
var _dashing := false
var _crouching := false
var _crouch_held := 0.0
## The crouch press now going on began while already crouching: letting go stands up.
var _crouch_ending := false
var _time_since_jump_pressed := INF
## Smoothing between physics steps: the body moves 60 times a second, but phones draw frames at
## an uneven pace (some frames get two steps, some none), which made the character jerk against
## the camera. The model is drawn between the last two physics positions instead.
var _previous_position := Vector3.ZERO
## Showing off a catch: where the player faced and how they sat before it, and whether they are still
## turning back that way afterwards.
var _facing_before := Vector3.FORWARD
var _seat_before: StringName = &""
var _turning_back := false
var _current_position := Vector3.ZERO
## Moving further than this between two steps is a teleport (sitting down, travel): no smoothing.
const TELEPORT_DISTANCE := 1.5


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if not movement_locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not pose.is_empty() and not pose in Poses.MOVING and not movement_locked and (input.length() > 0.2 or Input.is_action_just_pressed("jump")):
		set_pose(&"")  # moving ends sitting and emotes
	_update_crouch(delta)
	if Poses.is_sitting(pose) or (pose == &"catch" and not _seat_before.is_empty()):
		_dashing = false
		velocity = Vector3.ZERO
		_remember_step()
		return  # stays put on the seat (no sliding, no gravity)
	var direction := _camera_relative(input)
	_update_dash(direction)
	_show_way_of_moving()
	_apply_horizontal(direction, delta)
	_apply_vertical(delta)
	_fall_speed = maxf(-velocity.y, 0.0)
	move_and_slide()
	_remember_step()
	if direction.length() > 0.1:
		_turning_back = false
		_turn_towards(direction, delta)
	_play_movement_sounds(delta)


## Crouch: hold the button, or tap it to stay down until the next tap. Dashing and jumping stand up.
func _update_crouch(delta: float) -> void:
	_crouch_held += delta
	if Input.is_action_just_pressed("crouch") and not movement_locked and not Poses.is_sitting(pose):
		_crouch_ending = _crouching
		_crouching = true
		_crouch_held = 0.0
	elif Input.is_action_just_released("crouch") and (_crouch_ending or _crouch_held > CROUCH_TAP_SECONDS):
		_crouching = false
	if not movement_locked and (Input.is_action_just_pressed("dash") or Input.is_action_just_pressed("jump")):
		_crouching = false


## Dashing lasts as long as the button is held and the player moves. It starts with a cloud.
func _update_dash(direction: Vector3) -> void:
	var was_dashing := _dashing
	_dashing = Input.is_action_pressed("dash") and not _crouching and not movement_locked and direction.length() > 0.2
	if _dashing and not was_dashing and is_on_floor():
		DustPuff.spawn(get_parent(), global_position, direction)
		Sound.play(&"cast_whoosh", 0.35, 0.1)


## The pose for how the player moves (others online see it too). Emotes and seats go first.
func _show_way_of_moving() -> void:
	if not pose.is_empty() and not pose in Poses.MOVING:
		return
	set_pose(&"crouch" if _crouching else (&"dash" if _dashing else &""))


func is_crouching() -> bool:
	return _crouching


func is_dashing() -> bool:
	return _dashing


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
	var model := _visual.get_node_or_null("Character") as CharacterModel
	if model != null:
		if model.body != null:
			model.body.set_motion(Vector2(velocity.x, velocity.z).length(), velocity.y, not is_on_floor(), fishing)
		Poses.apply(model, pose, _pose_time)
	if pose == &"catch":  # keeps facing the camera, also when it's turned
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			_turn_towards(camera.global_position - global_position, delta)
	elif _turning_back:
		_turn_towards(_facing_before, delta)
		_turning_back = facing().dot(_facing_before) < 0.9999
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
	if pose != &"catch":
		CatchShow.take_off(_visual)
	GameSession.authority.request_pose(pose)


## Sits down on `seat`: moves to its spot and faces the way it faces.
func sit(seat: Seat) -> void:
	_crouching = false
	velocity = Vector3.ZERO
	_turning_back = false
	global_position = seat.global_position
	face_direction(-seat.global_basis.z)
	set_pose(seat.pose())


## Spins round and holds up a caught fish, facing the camera (the "catch" pose; FishingController
## starts and ends it).
func show_catch(fish_id: StringName, weight_kg: float) -> void:
	_facing_before = facing()
	_seat_before = pose if Poses.is_sitting(pose) else &""
	_turning_back = false
	set_pose(&"catch")
	CatchShow.put_on(_visual, fish_id, weight_kg)


## Done showing off: sits or stands as before and turns back to the water, ready for the next cast.
func end_catch() -> void:
	if pose == &"catch":
		set_pose(_seat_before)
		_turning_back = true
	_seat_before = &""


## Plays an emote (wave, cheer, dance or nap); not while sitting.
func emote(emote_name: StringName) -> void:
	if emote_name in Poses.EMOTES and not Poses.is_sitting(pose):
		_crouching = false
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
	var speed := WALK_SPEED
	if _crouching:
		speed = CROUCH_SPEED
	elif _dashing:
		speed = DASH_SPEED
	elif Input.is_action_pressed("run"):
		speed = RUN_SPEED
	var rate: float = ACCELERATION if direction != Vector3.ZERO else DECELERATION
	if _dashing:
		rate *= DASH_ACCELERATION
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
		var strength := clampf(_fall_speed / 8.0, 0.4, 1.0)
		Sound.play(&"land", strength)
		DustPuff.spawn(get_parent(), global_position, Vector3.ZERO, strength)
		_stride = 0.0
	_was_on_floor = on_floor
	if not on_floor:
		return
	_stride += Vector2(velocity.x, velocity.z).length() * delta
	if _stride >= STEP_LENGTH * (1.8 if _dashing else 1.0):  # longer strides in a dash
		_stride = 0.0
		Sound.play(&"step_wood" if _on_wood() else &"step_grass", 0.25 if _crouching else 0.7, 0.12)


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
