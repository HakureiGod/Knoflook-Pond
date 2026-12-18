class_name CaughtFish
extends RefCounted
## One fish the player has caught and is carrying. Refers to its species (FishDef) by id;
## its value is worked out from the data when it is sold, not stored here.

## Unique within the player's inventory, so a specific fish can be sold or shown.
var uid := 0
var fish_id: StringName
var weight_kg := 0.0
## When it was caught (Unix time, seconds).
var caught_at := 0


func to_dict() -> Dictionary:
	return {"uid": uid, "fish_id": String(fish_id), "weight_kg": weight_kg, "caught_at": caught_at}


## Rebuilds a fish from saved data; returns null if the data is unusable.
static func from_dict(data: Dictionary) -> CaughtFish:
	var fish := CaughtFish.new()
	fish.uid = int(data.get("uid", 0))
	fish.fish_id = StringName(str(data.get("fish_id", "")))
	fish.weight_kg = float(data.get("weight_kg", 0.0))
	fish.caught_at = int(data.get("caught_at", 0))
	if fish.uid <= 0 or fish.fish_id.is_empty() or fish.weight_kg <= 0.0:
		return null
	return fish
