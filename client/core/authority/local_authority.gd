class_name LocalAuthority
extends GameAuthority
## Offline authority: decides outcomes on this device, using the same rules the server will use.
##
## Casting: after request_cast(), it secretly picks the fish and a bite time, then announces only
## that something bites (bite_started). Hooking within the reaction window catches it
## (catch_resolved); otherwise the fish swims off (bite_missed) and another one comes later.
## Milestone 2 step 4 adds the reel minigame between hooking and catching.
## Selling and buying arrive in Milestone 3.

enum CastState { NONE, WAITING, BITING }

var rng := RandomNumberGenerator.new()

var _cast_state := CastState.NONE
## Goes up with every cast or cancel, so timers from an older cast know to do nothing.
var _cast_id := 0
var _spot_id: StringName
var _fish: FishDef
var _weight := 0.0
var _bite_started_ms := -1


func _init() -> void:
	rng.randomize()


func request_travel(new_location_id: StringName) -> void:
	cancel_cast()
	location_id = new_location_id


func request_cast(spot_id: StringName, _bait_id: StringName) -> void:
	_cast_id += 1
	_spot_id = spot_id
	_cast_state = CastState.WAITING
	_schedule_bite(_cast_id)


func cancel_cast() -> void:
	_cast_id += 1
	_cast_state = CastState.NONE


func submit_hook(_reaction_ms: int) -> void:
	if _cast_state != CastState.BITING:
		return
	# Offline we measure the reaction ourselves. The server will do the same with its own clock
	# (plus a little allowance for network delay) and never trust the reported time.
	var measured := Time.get_ticks_msec() - _bite_started_ms
	if not CatchRules.is_hook_in_time(measured, ContentDB.fishing_settings()):
		_miss(_cast_id)
		return
	var result := CatchResult.new()
	result.landed = true
	result.fish_id = _fish.id
	result.weight_kg = _weight
	result.xp_gained = 0  # XP arrives with progression in Milestone 3
	cancel_cast()
	catch_resolved.emit(result)


func _schedule_bite(cast_id: int) -> void:
	var settings := ContentDB.fishing_settings()
	var candidates := CatchRules.eligible_fish(ContentDB.all_fish(), location_id,
		clock.time_of_day, false, settings)
	_fish = CatchRules.roll_fish(candidates, settings, rng)
	if _fish == null:
		return  # nothing can bite here right now
	_weight = CatchRules.roll_weight(_fish, rng)

	await _wait(CatchRules.roll_bite_delay(settings, rng))
	if cast_id != _cast_id or _cast_state != CastState.WAITING:
		return
	_cast_state = CastState.BITING
	_bite_started_ms = Time.get_ticks_msec()
	var bite := BiteInfo.new()
	bite.reaction_window_ms = settings.reaction_window_ms
	bite_started.emit(bite)

	await _wait(settings.reaction_window_ms / 1000.0 + 0.05)
	if cast_id == _cast_id and _cast_state == CastState.BITING:
		_miss(cast_id)


## The fish got away; wait for the next one on the same cast.
func _miss(cast_id: int) -> void:
	_cast_state = CastState.WAITING
	bite_missed.emit()
	_schedule_bite(cast_id)


func _wait(seconds: float) -> Signal:
	return (Engine.get_main_loop() as SceneTree).create_timer(seconds).timeout
