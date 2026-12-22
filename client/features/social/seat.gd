@tool
class_name Seat
extends Node3D
## A place to sit: a log, a bench, or the edge of a pier or dock. The player stands at this
## node's origin, facing -Z, and the seated character is placed on the seat behind (or, for an
## edge, over the water in front). Press E nearby to sit; moving stands you up. GameWorld finds
## seats through the "seats" group and connects `interaction.interacted`.

enum Kind { LOG, BENCH, EDGE }

const GROUP := &"seats"
const WOOD := Color("7a5236")
const WOOD_LIGHT := Color("9a6c48")

## Set before it enters the tree.
var kind := Kind.LOG
## False for a seat that is part of something else's model (a deck chair prop).
var show_visual := true
var interaction: Interactable


func _ready() -> void:
	add_to_group(GROUP)
	if show_visual:
		match kind:
			Kind.LOG: _build_log()
			Kind.BENCH: _build_bench()
	interaction = Interactable.new()
	interaction.name = "Interaction"
	interaction.prompt = "Press E to sit"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.3, 2.0, 1.2)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 1.0, -0.1)
	interaction.add_child(collision)
	add_child(interaction)


## The pose word for sitting here (see Poses.SEATS).
func pose() -> StringName:
	return [&"sit_log", &"sit_bench", &"sit_edge"][kind]


func _build_log() -> void:
	var body := StaticBody3D.new()
	body.name = "Log"
	add_child(body)
	var log_mesh := LowPoly.cylinder(0.2, 0.2, 1.4, 7)
	var visual := _visual(body, log_mesh, WOOD, Vector3(0, 0.18, 0.42))
	visual.material_override = LowPoly.bark_material(WOOD)
	visual.rotation.z = PI / 2.0
	for x: float in [-0.7, 0.7]:  # light end grain
		var end := _visual(body, LowPoly.cylinder(0.17, 0.17, 0.02, 7), WOOD_LIGHT, Vector3(x, 0.18, 0.42))
		end.rotation.z = PI / 2.0
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.36, 0.38)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 0.18, 0.42)
	body.add_child(collision)


func _build_bench() -> void:
	var body := StaticBody3D.new()
	body.name = "Bench"
	add_child(body)
	_visual(body, _box(Vector3(1.4, 0.06, 0.4)), WOOD_LIGHT, Vector3(0, 0.44, 0.38))
	_visual(body, _box(Vector3(1.4, 0.3, 0.05)), WOOD_LIGHT, Vector3(0, 0.72, 0.58))
	for x: float in [-0.6, 0.6]:
		_visual(body, _box(Vector3(0.06, 0.44, 0.36)), WOOD, Vector3(x, 0.22, 0.38))
		_visual(body, _box(Vector3(0.05, 0.5, 0.05)), WOOD, Vector3(x, 0.66, 0.58))
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.9, 0.45)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 0.45, 0.42)
	body.add_child(collision)


func _visual(parent: Node3D, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.wood_material(color)
	instance.position = at
	parent.add_child(instance)
	return instance


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh
