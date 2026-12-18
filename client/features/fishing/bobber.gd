class_name Bobber
extends Node3D
## The float at the end of the fishing line. Flies in an arc when cast, bobs on the water,
## and comes back to the rod tip when reeled in. Simple meshes for now; a model can replace them.

signal landed()
signal returned()

enum State { IDLE, FLYING, FLOATING, RETURNING }

const BOB_HEIGHT := 0.035
const BOB_SPEED := 2.6

var state := State.IDLE
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _arc_height := 0.0
var _duration := 1.0
var _time := 0.0
var _rest_y := 0.0
var _return_target: Node3D


func _ready() -> void:
	var top := MeshInstance3D.new()
	var top_mesh := SphereMesh.new()
	top_mesh.radius = 0.13
	top_mesh.height = 0.19
	top_mesh.radial_segments = 6
	top_mesh.rings = 3
	top.mesh = top_mesh
	top.material_override = LowPoly.solid_material(Color("d8433a"))
	top.position.y = 0.06
	add_child(top)
	var bottom := MeshInstance3D.new()
	var bottom_mesh := SphereMesh.new()
	bottom_mesh.radius = 0.11
	bottom_mesh.height = 0.14
	bottom_mesh.radial_segments = 6
	bottom_mesh.rings = 3
	bottom.mesh = bottom_mesh
	bottom.material_override = LowPoly.solid_material(Color("f2ede0"))
	bottom.position.y = -0.05
	add_child(bottom)


## Flies from `from` to `to` in `duration` seconds, rising `arc_height` metres in the middle.
func throw(from: Vector3, to: Vector3, duration: float, arc_height: float) -> void:
	_from = from
	_to = to
	_duration = duration
	_arc_height = arc_height
	_time = 0.0
	global_position = from
	state = State.FLYING


## Flies back to `target` (usually the rod tip, which may move) in `duration` seconds.
func reel_to(target: Node3D, duration: float) -> void:
	_from = global_position
	_return_target = target
	_duration = duration
	_time = 0.0
	state = State.RETURNING


func _process(delta: float) -> void:
	_time += delta
	match state:
		State.FLYING:
			var t: float = minf(_time / _duration, 1.0)
			global_position = _from.lerp(_to, t) + Vector3.UP * _arc_height * 4.0 * t * (1.0 - t)
			if t >= 1.0:
				state = State.FLOATING
				_rest_y = _to.y
				_time = 0.0
				landed.emit()
		State.FLOATING:
			global_position.y = _rest_y + sin(_time * BOB_SPEED) * BOB_HEIGHT
		State.RETURNING:
			var t: float = minf(_time / _duration, 1.0)
			var target: Vector3 = _return_target.global_position if is_instance_valid(_return_target) else _from
			global_position = _from.lerp(target, t) + Vector3.UP * 0.8 * t * (1.0 - t)
			if t >= 1.0:
				state = State.IDLE
				returned.emit()
