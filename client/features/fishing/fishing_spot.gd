@tool
class_name FishingSpot
extends Area3D
## A place where the player can fish. Locations put these near water (pier ends, shores).
##
## The spot's id goes along with every cast, so the server can later check that the player
## really stands at a fishing spot, and which fish can bite there.

const GROUP := &"fishing_spots"

## Unique within its location, e.g. &"pier_end".
@export var spot_id: StringName = &""


func _ready() -> void:
	add_to_group(GROUP)
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # notices bodies on the "world" layer, which includes the player


func contains(body: PhysicsBody3D) -> bool:
	return overlaps_body(body)
