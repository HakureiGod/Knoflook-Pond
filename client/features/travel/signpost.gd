class_name Signpost
extends StaticBody3D
## A wooden signpost that leads to another location. Its board shows the destination's name and
## level; stand in front of it and press E to travel. GameWorld finds signposts through the
## "signposts" group and connects `interaction.interacted` (the authority decides the trip).
## The board faces -Z.

const GROUP := &"signposts"
const POST_HEIGHT := SignpostVisual.POST_HEIGHT

## Id from data/locations.json.
@export var destination_id: StringName = &""

var interaction: Interactable


func _ready() -> void:
	add_to_group(GROUP)
	var destination := ContentDB.location(destination_id)
	var place_name := destination.display_name if destination != null else String(destination_id)

	SignpostVisual.build(self, place_name)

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
