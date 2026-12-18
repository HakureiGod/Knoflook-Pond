class_name Firefly
extends Node3D
## A tiny glowing dot drifting near the shore at night, blinking slowly. Shown while `allowed`.
## Unshaded dots, no real lights, so dozens cost almost nothing.

var wildlife: Wildlife
var allowed := false
var _home := Vector3.ZERO
var _time := 0.0
var _dot: MeshInstance3D
var _level := 0.0


func setup(owner_wildlife: Wildlife) -> void:
	wildlife = owner_wildlife
	_time = wildlife.rng.randf() * 50.0
	_dot = Wildlife.mesh(self, Wildlife.sphere(0.05, 0.1, 4), Color("d8ff7a"), Vector3.ZERO, true)
	var spot := wildlife.random_shore_spot(0.0)
	_home = spot if spot != Vector3.INF else Vector3.ZERO
	visible = false


func _process(delta: float) -> void:
	_level = move_toward(_level, 1.0 if allowed else 0.0, delta * 0.5)
	visible = _level > 0.0
	if not visible:
		return
	_time += delta
	global_position = _home + Vector3(sin(_time * 0.37) * 1.5, 0.5 + sin(_time * 0.53) * 0.45, cos(_time * 0.29) * 1.5)
	var blink := clampf(sin(_time * 1.7) * 2.0 + 0.4, 0.0, 1.0)  # mostly on, briefly off
	_dot.scale = Vector3.ONE * (0.35 + 0.65 * blink) * _level
