class_name FishingController
extends Node3D
## The player's fishing, from charging a cast to reeling in.
##
## Stand in a FishingSpot, hold "cast" to charge (the player turns to where the camera looks),
## release to throw the bobber 3 to 11 m. A line runs from the rod tip to the bobber. Moving
## or pressing cast again reels in. While the line is out, the player can't walk.
##
## Once the bobber is in the water, GameSession.authority decides what happens (request_cast).
## This controller only shows it: the bobber dips with a "!" when a fish bites, and pressing
## cast in time asks the authority to hook it (submit_hook). A hooked fish starts the reel
## minigame (reel_began; GameWorld shows the ReelMinigame), whose presses go back to the
## authority (finish_reel). A landed fish is reeled in and shown off (SHOWING): the player spins and
## holds it up while the camera comes close (showing_changed), and the catch card appears
## (fish_landed). Moving, jumping or pressing cast ends that early. Other
## results appear as short messages through EventBus.toast_requested.

## Text for the on-screen hint ("" hides it).
signal prompt_changed(text: String)
## Cast power while charging, 0 to 1; -1 when not charging.
signal charge_changed(amount: float)
## The bobber landed in the water at a spot (bites start from here in step 3).
signal cast_landed(spot_id: StringName)
## True from the start of charging a cast until the line is reeled back in.
signal fishing_changed(is_fishing: bool)
## A fish is hooked: show the reel minigame for this challenge.
signal reel_began(challenge: ReelChallenge)
## The fight is decided (or abandoned): hide the reel minigame.
signal reel_ended()
## The player starts or stops showing off a catch (GameWorld moves the camera close).
signal showing_changed(is_showing: bool)
## The landed fish is held up (GameWorld shows the catch card).
signal fish_landed(result: CatchResult)

enum State { IDLE, CHARGING, CASTING, WAITING, BITE, FIGHTING, REELING, SHOWING }

const MIN_DISTANCE := 3.0
const MAX_DISTANCE := 11.0
## Seconds of holding for a full-power cast.
const CHARGE_TIME := 1.0
const FLIGHT_TIME := 0.7
const ARC_HEIGHT := 2.5
const REEL_TIME := 0.35
## Seconds the bobber lies on the shore before it's reeled back in.
const SHORE_PAUSE := 0.5
## Showing off a catch can be skipped once the spin is this far.
const SKIP_AFTER := 0.35
const WORLD_MASK := 1  # physics layer 1, "world"
const WATER_MASK := 4  # physics layer 3, "water"
## Where the rod sits on the player's body, relative to its feet.
const ROD_MOUNT := Vector3(0.3, 0.85, -0.12)
const ROD_LENGTH := 1.5

var state := State.IDLE
## Set while a menu (like the bag) is open, so pressing cast doesn't start a cast behind it.
var input_blocked := false

var _player: Player
var _spot: FishingSpot
var _cast_spot_id: StringName
var _landing_position := Vector3.ZERO
var _charge := 0.0
var _rod: Node3D
var _rod_tip: Marker3D
var _bobber: Bobber
var _line_mesh := ImmediateMesh.new()
var _line: MeshInstance3D
var _prompt := ""
var _bite_shown_ms := 0
## The fish to show off once the bobber is back (null = none), and how long the show has been going.
var _landed: CatchResult
var _show_time := 0.0
var _show_seconds := 0.0
var _card_shown := false


## Call once after the player is in the scene.
func setup(player: Player) -> void:
	_player = player
	top_level = true  # the line is drawn in world space
	global_transform = Transform3D.IDENTITY
	_build_rod()
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	_line.material_override = LowPoly.glow_material(Color("e8e2d0"))
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	var authority := GameSession.authority
	authority.bite_started.connect(_on_bite_started)
	authority.bite_missed.connect(_on_bite_missed)
	authority.reel_started.connect(_on_reel_started)
	authority.cast_refused.connect(_on_cast_refused)
	authority.catch_resolved.connect(_on_catch_resolved)


func _unhandled_input(event: InputEvent) -> void:
	if _player == null:
		return
	# A finger on a touchscreen also makes a pretend mouse click; without this, swiping the camera
	# or pushing the joystick would cast or reel in. On touch, fishing uses the CAST button.
	if TouchControls.is_finger_mouse(event):
		return
	if event.is_action_pressed("cast"):
		if input_blocked and state == State.IDLE:
			return
		match state:
			State.IDLE:
				if _spot != null:
					_start_charging()
			State.CASTING, State.WAITING:
				reel_in()
			State.BITE:
				GameSession.authority.submit_hook(Time.get_ticks_msec() - _bite_shown_ms)
			State.SHOWING:
				if _show_time >= SKIP_AFTER:
					_end_show()
	elif event.is_action_released("cast") and state == State.CHARGING:
		_throw()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	match state:
		State.IDLE:
			_spot = _find_spot()
			_set_prompt(("Hold %s to cast" % _cast_control_name()) if _spot != null else "")
		State.CHARGING:
			# The cast goes where the character faces (the way they last walked), so the camera
			# can look around freely while charging.
			_charge = minf(_charge + delta / CHARGE_TIME, 1.0)
			charge_changed.emit(_charge)
		State.CASTING, State.WAITING, State.BITE:
			if _wants_to_move():
				reel_in()
		State.SHOWING:
			_tick_show(delta)
	_draw_line()


## The reel minigame ended on this device; let the authority decide the catch.
## True while casting, waiting for a bite or reeling (emotes wait until fishing is over).
func is_busy() -> bool:
	return state != State.IDLE


func finish_reel(summary: ReelSummary) -> void:
	if state == State.FIGHTING:
		_set_prompt("")
		GameSession.authority.submit_reel(summary)


## Pulls the bobber back to the rod and ends fishing.
func reel_in() -> void:
	if state == State.WAITING or state == State.BITE:
		GameSession.authority.cancel_cast()
	if _bobber == null:
		_finish()
		return
	state = State.REELING
	_set_prompt("")
	_bobber.returned.connect(_on_bobber_returned, CONNECT_ONE_SHOT)
	_bobber.reel_to(_rod_tip, REEL_TIME)


func _start_charging() -> void:
	if not Poses.is_sitting(_player.pose):
		_player.set_pose(&"")  # casting ends an emote (you can fish while sitting, though)
	state = State.CHARGING
	_cast_spot_id = _spot.spot_id
	_charge = 0.0
	_player.movement_locked = true
	_rod.visible = true
	_set_prompt("Release to cast")
	fishing_changed.emit(true)


func _throw() -> void:
	state = State.CASTING
	charge_changed.emit(-1.0)
	_set_prompt("")
	var distance: float = lerpf(MIN_DISTANCE, MAX_DISTANCE, _charge)
	var target := _player.global_position + _player.facing() * distance
	var landing := _landing_point(target)
	_bobber = Bobber.new()
	_bobber.color = ContentDB.gear_options().item(GameSession.authority.player.gear.bobber).get("color", _bobber.color)
	_player.get_parent().add_child(_bobber)
	_bobber.throw(_rod_tip.global_position, landing.position, FLIGHT_TIME, ARC_HEIGHT)
	_landing_position = landing.position
	_bobber.landed.connect(_on_bobber_landed.bind(landing.in_water as bool), CONNECT_ONE_SHOT)
	Sound.play(&"cast_whoosh")


func _on_bobber_landed(in_water: bool) -> void:
	if state != State.CASTING:
		return
	Sound.play(&"bobber_splash" if in_water else &"land")
	if in_water:
		state = State.WAITING
		_set_prompt("Waiting for a bite... (%s to reel in)" % _cast_control_name())
		cast_landed.emit(_cast_spot_id)
		GameSession.authority.request_cast(_cast_spot_id, &"worm", _landing_position)
	else:
		EventBus.toast_requested.emit("Landed on the shore")
		await get_tree().create_timer(SHORE_PAUSE).timeout
		if state == State.CASTING:
			reel_in()


func _on_bite_started(_bite: BiteInfo) -> void:
	if state != State.WAITING:
		return
	state = State.BITE
	_bite_shown_ms = Time.get_ticks_msec()
	_bobber.start_bite()
	Sound.play(&"bite_plop")
	_set_prompt("A bite! Press %s now!" % _cast_control_name())


func _on_bite_missed() -> void:
	if state != State.BITE:
		return
	state = State.WAITING
	_bobber.end_bite()
	_set_prompt("Waiting for a bite... (%s to reel in)" % _cast_control_name())
	EventBus.toast_requested.emit("It got away!")


## Online: the server didn't accept the cast; show why and pull the bobber back.
func _on_cast_refused(reason: String) -> void:
	if state != State.WAITING:
		return
	EventBus.toast_requested.emit(reason)
	reel_in()


func _on_reel_started(challenge: ReelChallenge) -> void:
	if state != State.BITE:
		return
	state = State.FIGHTING
	_bobber.start_fight()
	Sound.play(&"hook")
	_set_prompt("Hold %s to rise, let go to sink. Stay in the green!" % _cast_control_name())
	reel_began.emit(challenge)


func _on_catch_resolved(result: CatchResult) -> void:
	if state != State.FIGHTING and state != State.BITE:
		return
	reel_ended.emit()
	_bobber.end_bite()
	if result.landed:
		_landed = result
	else:
		Sound.play(&"catch_lost", 1.0, 0.0)
		EventBus.toast_requested.emit("The line went slack... it got away!")
	reel_in()


func _on_bobber_returned() -> void:
	_bobber.queue_free()
	_bobber = null
	if _landed != null:
		_start_show()
	else:
		_finish()


## The fish is in: put the rod away, spin round and hold it up.
func _start_show() -> void:
	state = State.SHOWING
	_show_time = 0.0
	_card_shown = false
	var fish_def := ContentDB.fish(_landed.fish_id)
	_show_seconds = CatchShow.seconds_for(fish_def) if fish_def != null else 0.0
	_rod.visible = false
	_player.show_catch(_landed.fish_id, _landed.weight_kg)
	Sound.play(&"catch", 1.0, 0.0)
	showing_changed.emit(true)


func _tick_show(delta: float) -> void:
	_show_time += delta
	if not _card_shown and _show_time >= CatchShow.SPIN_SECONDS:
		_card_shown = true
		fish_landed.emit(_landed)
	var skip := _wants_to_move() or Input.is_action_just_pressed("jump")
	if _show_time >= _show_seconds or (skip and _show_time >= SKIP_AFTER and not input_blocked):
		_end_show()


func _end_show() -> void:
	if not _card_shown:  # skipped during the spin: the card still says what it was
		fish_landed.emit(_landed)
	_landed = null
	_player.end_catch()
	showing_changed.emit(false)
	_finish()


func _finish() -> void:
	state = State.IDLE
	_player.movement_locked = false
	_rod.visible = false
	charge_changed.emit(-1.0)
	fishing_changed.emit(false)


## Where a cast aimed at `target` comes down: on the water if there is water there,
## otherwise on the ground. Returns {"position": Vector3, "in_water": bool}.
func _landing_point(target: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 10.0, target + Vector3.DOWN * 10.0)
	query.collision_mask = WORLD_MASK | WATER_MASK
	query.collide_with_areas = true
	query.exclude = [_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {"position": Vector3(target.x, 0.0, target.z), "in_water": false}
	var collider: Object = hit.collider
	var in_water: bool = collider is Area3D and ((collider as Area3D).collision_layer & WATER_MASK) != 0
	return {"position": hit.position, "in_water": in_water}


func _find_spot() -> FishingSpot:
	for node: Node in get_tree().get_nodes_in_group(FishingSpot.GROUP):
		var spot := node as FishingSpot
		if spot != null and spot.contains(_player):
			return spot
	return null


func _wants_to_move() -> bool:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3


func _cast_control_name() -> String:
	return "CAST" if DisplayServer.is_touchscreen_available() else "F or left click"


func _set_prompt(text: String) -> void:
	if text != _prompt:
		_prompt = text
		prompt_changed.emit(text)


func _build_rod() -> void:
	_rod = Node3D.new()
	_rod.name = "FishingRod"
	_rod.position = ROD_MOUNT
	_rod.rotation_degrees = Vector3(28.0, 0.0, 0.0)  # tilt the rod's tip up and forward
	_rod.visible = false
	var stick := MeshInstance3D.new()
	stick.mesh = LowPoly.cylinder(0.012, 0.025, ROD_LENGTH, 5)
	stick.material_override = LowPoly.solid_material(Color("6b4a32"))
	stick.rotation_degrees = Vector3(-90.0, 0.0, 0.0)  # lay the cylinder along -Z
	stick.position = Vector3(0.0, 0.0, -ROD_LENGTH / 2.0)
	_rod.add_child(stick)
	_rod_tip = Marker3D.new()
	_rod_tip.position = Vector3(0.0, 0.0, -ROD_LENGTH)
	_rod.add_child(_rod_tip)
	_player.visual_root().add_child(_rod)


## Draws the line from the rod tip to the bobber, sagging a little while it rests on the water.
func _draw_line() -> void:
	_line_mesh.clear_surfaces()
	if _bobber == null or not _rod.visible:
		return
	var tip := _rod_tip.global_position
	var end := _bobber.global_position + Vector3.UP * 0.06
	var sag: float = 0.4 if state == State.WAITING else (0.0 if state == State.FIGHTING else 0.1)
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i: int in 13:
		var t := i / 12.0
		_line_mesh.surface_add_vertex(tip.lerp(end, t) + Vector3.DOWN * sin(PI * t) * sag)
	_line_mesh.surface_end()
