class_name Butterfly
extends Node3D
## A butterfly fluttering low over the grass in loops around a spot near the shore. Shown while
## `allowed` (by day, dry); it fades in and out rather than popping.

var wildlife: Wildlife
var allowed := true
var _center := Vector3.ZERO
var _time := 0.0
var _speed := 1.0
var _wings: Array[Node3D] = []
var _scale := 0.0


func setup(owner_wildlife: Wildlife) -> void:
	wildlife = owner_wildlife
	_time = wildlife.rng.randf() * 100.0
	_speed = wildlife.rng.randf_range(0.6, 1.1)
	var color: Color = [Color("f2ede0"), Color("f2c230"), Color("e8823c"), Color("9fd8ff")][wildlife.rng.randi() % 4]
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		add_child(wing)
		Wildlife.mesh(wing, Wildlife.box(Vector3(0.07, 0.004, 0.06)), color, Vector3(side * 0.037, 0, 0))
		_wings.append(wing)
	Wildlife.mesh(self, Wildlife.box(Vector3(0.012, 0.012, 0.06)), Color("3a3230"), Vector3.ZERO)
	scale = Vector3.ZERO
	_move_somewhere()


## Bigger than life, so they read at the game's low resolution.
const SIZE := 1.6


func _process(delta: float) -> void:
	_scale = move_toward(_scale, 1.0 if allowed else 0.0, delta)
	scale = Vector3.ONE * _scale * SIZE
	visible = _scale > 0.0
	if not visible:
		return
	_time += delta * _speed
	var offset := Vector3(sin(_time * 0.9) * 1.6, 0.0, sin(_time * 0.6 + 1.3) * 1.3)
	var next := _center + offset + Vector3(0, 0.7 + sin(_time * 2.3) * 0.3, 0)
	var move := next - global_position
	if move.length() > 0.001:
		rotation.y = atan2(-move.x, -move.z)
	global_position = next
	var flap := sin(_time * 28.0) * 1.1
	_wings[0].rotation.z = flap
	_wings[1].rotation.z = -flap
	if fmod(_time, 40.0) < delta * _speed:  # now and then, flutter off to another spot
		_move_somewhere()


func _move_somewhere() -> void:
	var spot := wildlife.random_shore_spot(0.0)
	if spot != Vector3.INF:
		_center = spot
		global_position = spot + Vector3(0, 0.7, 0)
