class_name PlayerState
extends RefCounted
## Everything the player owns and has earned. The authority owns and changes it;
## features only read it. Saving (Milestone 3) stores and restores this.

var inventory := Inventory.new()
var money := 0
## Total XP ever earned. The level is worked out from this (ProgressionRules.level_info).
var xp := 0


func to_dict() -> Dictionary:
	return {"inventory": inventory.to_dict(), "money": money, "xp": xp}


static func from_dict(data: Dictionary) -> PlayerState:
	var state := PlayerState.new()
	var inventory_data: Variant = data.get("inventory", {})
	if inventory_data is Dictionary:
		state.inventory = Inventory.from_dict(inventory_data)
	state.money = maxi(int(data.get("money", 0)), 0)
	state.xp = maxi(int(data.get("xp", 0)), 0)
	return state
