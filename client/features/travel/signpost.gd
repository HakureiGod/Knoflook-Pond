class_name Signpost
extends StaticBody3D
## A wooden signpost that leads to another location. Its board shows the destination's name and
## level; stand in front of it and press E to travel. GameWorld finds signposts through the
## "signposts" group and connects `interaction.interacted` (the authority decides the trip).
## The board faces -Z.

const GROUP := &"signposts"
const POST_HEIGHT := 2.0

## Id from data/locations.json.
@export var destination_id: StringName = &""

var interaction: Interactable
var _label: Label3D


func _ready() -> void:
	add_to_group(GROUP)
	var destination := ContentDB.location(destination_id)
	var place_name := destination.display_name if destination != null else String(destination_id)

	var wood := LowPoly.wood_material(Color("8a5a3b"))
	var post := MeshInstance3D.new()
	post.mesh = LowPoly.cylinder(0.07, 0.08, POST_HEIGHT, 5)
	post.material_override = wood
	post.position.y = POST_HEIGHT / 2.0
	add_child(post)
	# An arrow-shaped board: a plank plus a pointed tip
	var board := MeshInstance3D.new()
	var plank := BoxMesh.new()
	plank.size = Vector3(1.4, 0.42, 0.07)
	board.mesh = plank
	board.material_override = LowPoly.planks_material(Color("c9a46b"))
	board.position = Vector3(0.15, POST_HEIGHT - 0.35, -0.08)
	add_child(board)
	var tip := MeshInstance3D.new()
	tip.mesh = LowPoly.cone(0.3, 0.3, 3)
	tip.material_override = board.material_override
	tip.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	tip.scale = Vector3(1.0, 1.0, 0.25)
	tip.position = Vector3(0.95, POST_HEIGHT - 0.35, -0.08)
	add_child(tip)

	_label = Label3D.new()
	_label.font_size = 40
	_label.pixel_size = 0.005
	_label.modulate = Color("3b2618")
	_label.outline_size = 0
	_label.position = Vector3(0.15, POST_HEIGHT - 0.35, -0.125)
	_label.rotation_degrees.y = 180.0  # readable from the front (-Z)
	add_child(_label)
	_label.text = place_name

	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	(shape.shape as CylinderShape3D).radius = 0.15
	(shape.shape as CylinderShape3D).height = POST_HEIGHT
	shape.position.y = POST_HEIGHT / 2.0
	add_child(shape)

	interaction = Interactable.new()
	interaction.name = "Interaction"
	var area_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.0, 3.0)
	area_shape.shape = box
	area_shape.position = Vector3(0.0, 1.0, -1.2)
	interaction.add_child(area_shape)
	add_child(interaction)
	_update_prompt()
	GameSession.authority.xp_changed.connect(_on_xp_changed)


func _on_xp_changed(_total_xp: int) -> void:
	_update_prompt()


func _update_prompt() -> void:
	var destination := ContentDB.location(destination_id)
	if destination == null:
		interaction.prompt = ""
		return
	var level := ProgressionRules.level_for(GameSession.authority.player.xp, ContentDB.fishing_settings())
	if level >= destination.unlock_level:
		interaction.prompt = "Press E to travel to %s" % destination.display_name
	else:
		interaction.prompt = "%s (needs level %d)" % [destination.display_name, destination.unlock_level]
