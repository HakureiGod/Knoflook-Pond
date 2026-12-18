class_name ReelSim
extends RefCounted
## The reel minigame as a step-by-step simulation, with no scenes or timers.
##
## A green zone (the fish) drifts up and down a bar that runs from 0 (bottom) to 1 (top).
## Holding pushes the player's marker up; letting go lets it sink. While the marker is inside
## the zone the catch meter fills, otherwise it drains. Full: landed. Empty or too long: lost.
##
## It runs in fixed ticks (60 per second) and uses its own small random generator, so the same
## ReelChallenge and the same button presses always give exactly the same fight. The client runs
## it live; the authority replays the recorded presses (replay()) to decide the result.
## Keep to plain + - * / and comparisons here: the server will copy this to TypeScript, and
## functions like sin() or pow() may give slightly different answers there.

const TICKS_PER_SECOND := 60
const DT := 1.0 / TICKS_PER_SECOND
## A fight that lasts longer than this is lost (the fish tires the line).
const MAX_TICKS := 60 * TICKS_PER_SECOND
const START_PROGRESS := 0.3
## Marker physics, in bar heights per second (squared).
const MARKER_GRAVITY := 1.6
const MARKER_LIFT := 3.0
const MARKER_MAX_SPEED := 0.9
## Share of speed kept when the marker bounces off the bottom.
const MARKER_BOUNCE := 0.3
## How eagerly the zone heads for its target (higher = snappier).
const ZONE_STEER := 3.0
const ZONE_EASE := 0.08
## The zone keeps this far from the ends, so resting at the bottom or top never counts as in it.
const ZONE_EDGE := 0.04
const UINT32_MASK := 0xFFFFFFFF
## Random numbers thrown away at the start, so similar seeds (1, 2, 3...) still differ quickly.
const RNG_WARMUP := 8

var challenge: ReelChallenge
var tick := 0
var marker := 0.0
var marker_velocity := 0.0
var zone_center := 0.5
var zone_velocity := 0.0
var progress := START_PROGRESS
var finished := false
var landed := false

var _rng_state := 1
var _target := 0.5
var _next_retarget_tick := 0


func _init(reel_challenge: ReelChallenge) -> void:
	challenge = reel_challenge
	_rng_state = maxi(reel_challenge.seed & UINT32_MASK, 1)
	for i: int in RNG_WARMUP:
		_next_random()
	zone_center = 0.5
	_target = 0.5
	_next_retarget_tick = _random_ticks()


## Advances one tick. `holding` is whether the reel button is held during this tick.
func step(holding: bool) -> void:
	if finished:
		return
	_move_zone()
	_move_marker(holding)
	if is_marker_in_zone():
		progress += challenge.fill_per_second * DT
	else:
		progress -= challenge.drain_per_second * DT
	tick += 1
	if progress >= 1.0:
		progress = 1.0
		finished = true
		landed = true
	elif progress <= 0.0 or tick >= MAX_TICKS:
		progress = maxf(progress, 0.0)
		finished = true
		landed = false


func is_marker_in_zone() -> bool:
	var half := challenge.zone_size / 2.0
	return marker >= zone_center - half and marker <= zone_center + half


## Plays a whole fight from recorded presses. `toggle_ticks` lists the ticks at which the
## button changed (pressed, released, pressed, ...), starting from not held. A list that is not
## strictly increasing is treated as tampered with, and the fight is lost.
static func replay(reel_challenge: ReelChallenge, toggle_ticks: PackedInt32Array) -> ReelSim:
	var sim := ReelSim.new(reel_challenge)
	for i: int in toggle_ticks.size():
		if toggle_ticks[i] < 0 or (i > 0 and toggle_ticks[i] <= toggle_ticks[i - 1]):
			sim.finished = true
			return sim
	var holding := false
	var next_toggle := 0
	while not sim.finished:
		while next_toggle < toggle_ticks.size() and toggle_ticks[next_toggle] == sim.tick:
			holding = not holding
			next_toggle += 1
		sim.step(holding)
	return sim


func _move_zone() -> void:
	var lowest := challenge.zone_size / 2.0 + ZONE_EDGE
	var highest := 1.0 - lowest
	if tick >= _next_retarget_tick:
		_target = lowest + _random_float() * (highest - lowest)
		_next_retarget_tick = tick + _random_ticks()
	var desired := (_target - zone_center) * ZONE_STEER
	if desired > challenge.fish_speed:
		desired = challenge.fish_speed
	elif desired < -challenge.fish_speed:
		desired = -challenge.fish_speed
	zone_velocity += (desired - zone_velocity) * ZONE_EASE
	zone_center += zone_velocity * DT
	if zone_center < lowest:
		zone_center = lowest
		zone_velocity = 0.0
	elif zone_center > highest:
		zone_center = highest
		zone_velocity = 0.0


func _move_marker(holding: bool) -> void:
	if holding:
		marker_velocity += (MARKER_LIFT - MARKER_GRAVITY) * DT
	else:
		marker_velocity -= MARKER_GRAVITY * DT
	if marker_velocity > MARKER_MAX_SPEED:
		marker_velocity = MARKER_MAX_SPEED
	elif marker_velocity < -MARKER_MAX_SPEED:
		marker_velocity = -MARKER_MAX_SPEED
	marker += marker_velocity * DT
	if marker < 0.0:
		marker = 0.0
		marker_velocity = -marker_velocity * MARKER_BOUNCE
	elif marker > 1.0:
		marker = 1.0
		marker_velocity = 0.0


## xorshift32: a tiny random generator that gives the same numbers in GDScript and TypeScript.
func _next_random() -> int:
	var x := _rng_state
	x = (x ^ (x << 13)) & UINT32_MASK
	x = x ^ (x >> 17)
	x = (x ^ (x << 5)) & UINT32_MASK
	_rng_state = x
	return x


## A number from 0 up to (not including) 1.
func _random_float() -> float:
	return _next_random() / 4294967296.0


func _random_ticks() -> int:
	var span := challenge.retarget_max_ticks - challenge.retarget_min_ticks + 1
	return challenge.retarget_min_ticks + int(floorf(_random_float() * span))
