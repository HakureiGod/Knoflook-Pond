class_name Inventory
extends RefCounted
## The fish the player carries, up to `capacity`. Only the authority changes it
## (add/remove); features read it and listen to GameAuthority.inventory_changed.

var capacity := 20
var _fish: Array[CaughtFish] = []
var _next_uid := 1


func size() -> int:
	return _fish.size()


func is_full() -> bool:
	return _fish.size() >= capacity


## A copy of the list, oldest first (changing it does not change the inventory).
func all_fish() -> Array[CaughtFish]:
	return _fish.duplicate()


func get_fish(uid: int) -> CaughtFish:
	for fish: CaughtFish in _fish:
		if fish.uid == uid:
			return fish
	return null


## Adds a fish and returns it with its new uid, or null if the bag is full.
func add(fish_id: StringName, weight_kg: float, caught_at: int) -> CaughtFish:
	if is_full():
		return null
	var fish := CaughtFish.new()
	fish.uid = _next_uid
	_next_uid += 1
	fish.fish_id = fish_id
	fish.weight_kg = weight_kg
	fish.caught_at = caught_at
	_fish.append(fish)
	return fish


## Removes the fish with these uids; returns the ones actually removed.
func remove(uids: Array[int]) -> Array[CaughtFish]:
	var removed: Array[CaughtFish] = []
	var kept: Array[CaughtFish] = []
	for fish: CaughtFish in _fish:
		if fish.uid in uids:
			removed.append(fish)
		else:
			kept.append(fish)
	_fish = kept
	return removed


func to_dict() -> Dictionary:
	var list: Array[Dictionary] = []
	for fish: CaughtFish in _fish:
		list.append(fish.to_dict())
	return {"capacity": capacity, "next_uid": _next_uid, "fish": list}


## Rebuilds an inventory from saved data, skipping broken or duplicate entries.
static func from_dict(data: Dictionary) -> Inventory:
	var inventory := Inventory.new()
	inventory.capacity = maxi(int(data.get("capacity", inventory.capacity)), 1)
	var highest_uid := 0
	for entry: Variant in data.get("fish", []):
		if not entry is Dictionary:
			continue
		var fish := CaughtFish.from_dict(entry)
		if fish == null or inventory.get_fish(fish.uid) != null:
			continue
		inventory._fish.append(fish)
		highest_uid = maxi(highest_uid, fish.uid)
	inventory._next_uid = maxi(int(data.get("next_uid", 1)), highest_uid + 1)
	return inventory
