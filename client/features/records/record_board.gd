@tool
class_name RecordBoard
extends StaticBody3D
## A wooden notice board with pinned notes: press E in front of it to read the record board.
## GameWorld finds boards through the "record_boards" group and connects `interaction.interacted`.
## The board's front faces -Z.

const GROUP := &"record_boards"
const POST_HEIGHT := 2.1
const BOARD_SIZE := Vector2(1.5, 0.95)
const NOTE_COLORS: Array[Color] = [Color("f2ede0"), Color("ffd166"), Color("cfe8d8"), Color("f2ede0"), Color("f4c7b8")]

var interaction: Interactable


func _ready() -> void:
	add_to_group(GROUP)
	var wood := LowPoly.wood_material(Color("8a5a3b"))
	var board_y := POST_HEIGHT - BOARD_SIZE.y / 2.0 - 0.15
	for x: float in [-BOARD_SIZE.x / 2.0 + 0.05, BOARD_SIZE.x / 2.0 - 0.05]:
		var post := MeshInstance3D.new()
		post.mesh = LowPoly.cylinder(0.06, 0.07, POST_HEIGHT, 5)
		post.material_override = wood
		post.position = Vector3(x, POST_HEIGHT / 2.0, 0.0)
		add_child(post)
	var back := MeshInstance3D.new()
	var plank := BoxMesh.new()
	plank.size = Vector3(BOARD_SIZE.x, BOARD_SIZE.y, 0.06)
	back.mesh = plank
	back.material_override = LowPoly.planks_material(Color("b08550"))
	back.position = Vector3(0.0, board_y, -0.07)
	add_child(back)
	var roof := MeshInstance3D.new()
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(BOARD_SIZE.x + 0.25, 0.07, 0.3)
	roof.mesh = roof_mesh
	roof.material_override = wood
	roof.position = Vector3(0.0, POST_HEIGHT + 0.02, -0.05)
	roof.rotation_degrees.x = -12.0
	add_child(roof)
	# Pinned notes, a little crooked, and the title above them.
	var spots: Array[Vector3] = [Vector3(-0.48, -0.1, 0.0), Vector3(-0.12, -0.05, 0.0), Vector3(0.24, -0.12, 0.0),
		Vector3(0.52, -0.02, 0.0), Vector3(0.05, -0.32, 0.0)]
	for i: int in spots.size():
		var note := MeshInstance3D.new()
		var paper := BoxMesh.new()
		paper.size = Vector3(0.26, 0.3, 0.01)
		note.mesh = paper
		note.material_override = LowPoly.solid_material(NOTE_COLORS[i])
		note.position = Vector3(spots[i].x, board_y + spots[i].y, -0.105)
		note.rotation_degrees.z = (i * 37 % 13) - 6.0
		add_child(note)
	var title := Label3D.new()
	title.text = "RECORDS"
	title.font_size = 44
	title.pixel_size = 0.005
	title.modulate = Color("3b2618")
	title.outline_size = 0
	title.position = Vector3(0.0, board_y + BOARD_SIZE.y / 2.0 - 0.13, -0.105)
	title.rotation_degrees.y = 180.0  # readable from the front (-Z)
	add_child(title)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BOARD_SIZE.x + 0.1, POST_HEIGHT, 0.2)
	shape.shape = box
	shape.position = Vector3(0.0, POST_HEIGHT / 2.0, -0.05)
	add_child(shape)

	interaction = Interactable.new()
	interaction.name = "Interaction"
	interaction.prompt = "Press E to read the notice board"
	var area_shape := CollisionShape3D.new()
	var area_box := BoxShape3D.new()
	area_box.size = Vector3(2.4, 2.0, 2.4)
	area_shape.shape = area_box
	area_shape.position = Vector3(0.0, 1.0, -1.2)
	interaction.add_child(area_shape)
	add_child(interaction)
