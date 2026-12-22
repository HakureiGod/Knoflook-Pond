class_name DustPuff
extends Node3D
## A little white cloud at someone's feet that spreads out and dissolves quickly: when a dash starts and
## when a jump lands. Used for our own player and for others online. Removes itself.
##
##     DustPuff.spawn(get_parent(), feet_position, direction)

const SECONDS := 0.45
const PUFFS := 6
const SHADER := preload("res://assets/shaders/dust_puff.gdshader")

var _time := 0.0
var _direction := Vector3.ZERO
var _strength := 1.0
var _blobs: Array[MeshInstance3D] = []
var _drift: Array[Vector3] = []
var _material: ShaderMaterial


## `direction`: where the dash goes (the cloud is left behind it); zero for a landing (it spreads
## out all round). `strength` 0..1 makes it smaller for soft landings.
static func spawn(parent: Node, at: Vector3, direction := Vector3.ZERO, strength := 1.0) -> DustPuff:
	var puff := DustPuff.new()
	puff.name = "DustPuff"
	puff._direction = Vector3(direction.x, 0.0, direction.z).normalized()
	puff._strength = clampf(strength, 0.4, 1.0)
	parent.add_child(puff)
	puff.global_position = at
	return puff


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 7
	sphere.rings = 4
	for i: int in PUFFS:
		var angle := TAU * i / PUFFS + randf_range(-0.3, 0.3)
		var out := Vector3(sin(angle), 0.0, cos(angle))
		var blob := MeshInstance3D.new()
		blob.mesh = sphere
		blob.material_override = _material
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _direction == Vector3.ZERO:
			blob.position = out * 0.22 + Vector3(0.0, 0.08, 0.0)
			_drift.append(out * randf_range(0.9, 1.4) + Vector3(0.0, randf_range(0.2, 0.5), 0.0))
		else:
			blob.position = -_direction * randf_range(0.1, 0.35) + out * 0.16 + Vector3(0.0, randf_range(0.08, 0.2), 0.0)
			_drift.append(-_direction * randf_range(0.5, 1.3) + out * 0.5 + Vector3(0.0, randf_range(0.3, 0.8), 0.0))
		blob.rotation.y = randf() * TAU
		add_child(blob)
		_blobs.append(blob)
	_show(0.0)


func _process(delta: float) -> void:
	_time += delta
	if _time >= SECONDS:
		queue_free()
		return
	for i: int in _blobs.size():
		_blobs[i].position += _drift[i] * delta * (1.0 - _time / SECONDS)  # slows down as it spreads
	_show(_time / SECONDS)


## Grows quickly, then fades away.
func _show(share: float) -> void:
	var size := (0.16 + 0.2 * (1.0 - pow(1.0 - share, 3.0))) * _strength
	for i: int in _blobs.size():
		_blobs[i].scale = Vector3.ONE * size * (0.8 + 0.1 * (i % 4))
	_material.set_shader_parameter("solid", 1.0 if share < 0.35 else 1.0 - (share - 0.35) / 0.65)
