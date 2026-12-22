class_name RodVisual
extends Node3D
## A fishing rod, held at its own origin and pointing forward and up. For our own player and others.

const LENGTH := 1.5
## Where characters without hands hold it, from their feet.
const MOUNT := Vector3(0.3, 0.85, -0.12)

var tip: Marker3D


func _init() -> void:
	name = "FishingRod"
	position = MOUNT
	rotation_degrees = Vector3(28.0, 0.0, 0.0)
	var stick := MeshInstance3D.new()
	stick.mesh = LowPoly.cylinder(0.012, 0.025, LENGTH, 5)
	stick.material_override = LowPoly.solid_material(Color("6b4a32"))
	stick.rotation_degrees = Vector3(-90.0, 0.0, 0.0)  # lay the cylinder along -Z
	stick.position = Vector3(0.0, 0.0, -LENGTH / 2.0 + 0.1)
	add_child(stick)
	tip = Marker3D.new()
	tip.position = Vector3(0.0, 0.0, -LENGTH + 0.1)
	add_child(tip)


## Keeps it in the character's hand, if it has one (`visual` holds the character and this rod).
func follow_hand(visual: Node3D) -> void:
	var model := visual.get_node_or_null("Character") as CharacterModel
	if model != null and model.body != null and is_inside_tree():
		position = visual.to_local(model.body.hand_position())
	else:
		position = MOUNT
