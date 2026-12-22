@tool
class_name SignpostVisual
extends RefCounted
## What a signpost looks like: a post with an arrow-shaped board. Apart from Signpost, so the map
## editor can show it too. The board faces -Z.

const POST_HEIGHT := 2.0


static func build(parent: Node3D, place_name: String) -> void:
	var wood := LowPoly.wood_material(Color("8a5a3b"))
	var post := MeshInstance3D.new()
	post.mesh = LowPoly.cylinder(0.07, 0.08, POST_HEIGHT, 5)
	post.material_override = wood
	post.position.y = POST_HEIGHT / 2.0
	parent.add_child(post)
	# An arrow-shaped board: a plank plus a pointed tip
	var board := MeshInstance3D.new()
	var plank := BoxMesh.new()
	plank.size = Vector3(1.4, 0.42, 0.07)
	board.mesh = plank
	board.material_override = LowPoly.planks_material(Color("c9a46b"))
	board.position = Vector3(0.15, POST_HEIGHT - 0.35, -0.08)
	parent.add_child(board)
	var tip := MeshInstance3D.new()
	tip.mesh = LowPoly.cone(0.3, 0.3, 3)
	tip.material_override = board.material_override
	tip.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	tip.scale = Vector3(1.0, 1.0, 0.25)
	tip.position = Vector3(0.95, POST_HEIGHT - 0.35, -0.08)
	parent.add_child(tip)
	var label := Label3D.new()
	label.font_size = 40
	label.pixel_size = 0.005
	label.modulate = Color("3b2618")
	label.outline_size = 0
	label.position = Vector3(0.15, POST_HEIGHT - 0.35, -0.125)
	label.rotation_degrees.y = 180.0  # readable from the front (-Z)
	label.text = place_name
	parent.add_child(label)
