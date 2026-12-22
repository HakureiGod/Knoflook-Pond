@tool
class_name StonePile
extends Node3D
## A little pile of flat stones at the shore. Press E nearby to skip stones: the player stands at
## this node's origin and throws along -Z (towards the water). GameWorld finds piles through the
## "stone_piles" group and connects `interaction.interacted`.

const GROUP := &"stone_piles"
const STONE := Color("9aa1a6")
const STONE_DARK := Color("7d858b")

var interaction: Interactable


func _ready() -> void:
	add_to_group(GROUP)
	# A few flat stones beside where the player stands (to the right, a little behind).
	var spots: Array[Vector3] = [Vector3(0.55, 0.03, 0.25), Vector3(0.7, 0.03, 0.05), Vector3(0.62, 0.08, 0.15),
		Vector3(0.45, 0.03, 0.0), Vector3(0.8, 0.03, 0.28)]
	for i: int in spots.size():
		var stone := MeshInstance3D.new()
		stone.mesh = LowPoly.cylinder(0.13 - i * 0.008, 0.15 - i * 0.008, 0.05, 7)
		stone.material_override = LowPoly.stone_material(STONE if i % 2 == 0 else STONE_DARK)
		stone.position = spots[i]
		stone.rotation = Vector3(0.08 * (i - 2), i * 0.9, 0.06 * (2 - i))
		add_child(stone)
	interaction = Interactable.new()
	interaction.name = "Interaction"
	interaction.prompt = "Press E to skip stones"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.6, 2.0, 1.6)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.3, 1.0, 0.1)
	interaction.add_child(collision)
	add_child(interaction)


## The flat direction a stone is thrown from here.
func throw_direction() -> Vector3:
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized()
