@tool
class_name Interactable
extends Area3D
## Something the player can use by standing in this area and pressing "interact" (E).
## InteractionController shows `prompt` while the player is inside and emits `interacted`.

const GROUP := &"interactables"

## Emitted when the player presses interact inside the area.
signal interacted()

## Text shown while the player is in range, e.g. "Press E to sell fish".
@export var prompt := ""


func _ready() -> void:
	add_to_group(GROUP)
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # notices bodies on the "world" layer, which includes the player


func contains(body: PhysicsBody3D) -> bool:
	return overlaps_body(body)
