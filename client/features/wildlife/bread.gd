class_name Bread
extends Node3D
## A piece of bread thrown in an arc. Floats where it lands in the water (until a duck eats it)
## or lies on the ground; either way it's gone after a while.

signal landed()

const FLIGHT_SECONDS := 0.7
const LIFETIME := 25.0

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _time := 0.0
var _flying := false
var _in_water := false
var _age := 0.0


func throw(from: Vector3, to: Vector3, in_water: bool) -> void:
	_from = from
	_to = to
	_in_water = in_water
	_flying = true
	global_position = from
	var crust := Wildlife.mesh(self, Wildlife.box(Vector3(0.12, 0.05, 0.09)), Color("d9a95c"), Vector3.ZERO)
	crust.rotation.y = randf() * TAU
	Wildlife.mesh(self, Wildlife.box(Vector3(0.09, 0.052, 0.06)), Color("f2e2b8"), Vector3(0, 0.002, 0))
	Sound.play(&"cast_whoosh", 0.4, 0.15)


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	if not _flying:
		if _in_water:
			position.y = _to.y + sin(_age * 2.5) * 0.01
		return
	_time += delta
	var t := minf(_time / FLIGHT_SECONDS, 1.0)
	var p := _from.lerp(_to, t)
	p.y += sin(t * PI) * 1.0
	global_position = p
	rotation.x += delta * 9.0
	if t >= 1.0:
		_flying = false
		rotation = Vector3.ZERO
		global_position = _to
		Sound.play(&"bite_plop" if _in_water else &"step_grass", 0.5)
		landed.emit()
