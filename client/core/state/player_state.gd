class_name PlayerState
extends RefCounted
## Everything the player owns and has earned. The authority owns and changes it;
## features only read it. Saving (Milestone 3) stores and restores this.

var inventory := Inventory.new()
var money := 0
## Total XP ever earned. The level is worked out from this (ProgressionRules.level_info).
var xp := 0
## The location the player was last in (where the game starts next time).
var location_id: StringName = &"forest_pond"
## The player's character, or null if they haven't made one yet (the creator opens then).
var appearance: Appearance = null


func to_dict() -> Dictionary:
	return {"inventory": inventory.to_dict(), "money": money, "xp": xp, "location_id": String(location_id),
		"appearance": appearance.to_dict() if appearance != null else null}


static func from_dict(data: Dictionary) -> PlayerState:
	var state := PlayerState.new()
	var inventory_data: Variant = data.get("inventory", {})
	if inventory_data is Dictionary:
		state.inventory = Inventory.from_dict(inventory_data)
	state.money = maxi(int(data.get("money", 0)), 0)
	state.xp = maxi(int(data.get("xp", 0)), 0)
	state.location_id = StringName(str(data.get("location_id", "forest_pond")))
	state.appearance = Appearance.from_dict(data.get("appearance"))
	return state
