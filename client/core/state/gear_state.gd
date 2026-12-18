class_name GearState
extends RefCounted
## The fishing gear a player owns and uses: rods, bobbers and bag upgrades they own, how much of
## each bait they have, and which rod, bobber and bait they use ("" bait = none).

## Rod, bobber and bag upgrade ids owned (starters are added by ensure_starters).
var owned: Array[StringName] = []
## Bait id -> how many are left (never 0: used-up bait is removed).
var bait: Dictionary[StringName, int] = {}
var rod: StringName = &""
var bobber: StringName = &""
var bait_in_use: StringName = &""


func to_dict() -> Dictionary:
	var bait_counts := {}
	for id: StringName in bait:
		bait_counts[String(id)] = bait[id]
	return {"owned": Array(owned).map(func(id: StringName) -> String: return String(id)), "bait": bait_counts,
		"rod": String(rod), "bobber": String(bobber), "bait_in_use": String(bait_in_use)}


static func from_dict(data: Variant) -> GearState:
	var gear := GearState.new()
	if not data is Dictionary:
		return gear
	var owned_data: Variant = data.get("owned", [])
	if owned_data is Array:
		for id: Variant in owned_data:
			if not StringName(str(id)) in gear.owned:
				gear.owned.append(StringName(str(id)))
	var bait_data: Variant = data.get("bait", {})
	if bait_data is Dictionary:
		for id: Variant in bait_data:
			var count := int(bait_data[id])
			if count > 0:
				gear.bait[StringName(str(id))] = count
	gear.rod = StringName(str(data.get("rod", "")))
	gear.bobber = StringName(str(data.get("bobber", "")))
	gear.bait_in_use = StringName(str(data.get("bait_in_use", "")))
	return gear


## Adds the starter rod and bobber, forgets ids that no longer exist, and makes sure what is in
## use is owned (falling back to the starters, or no bait).
func ensure_starters(options: GearOptions) -> void:
	owned = owned.filter(func(id: StringName) -> bool:
		return not options.item(id).is_empty() and options.item(id).kind != &"bait")
	for kind: StringName in [&"rod", &"bobber"]:
		var starter_item := options.starter(kind)
		if not starter_item.is_empty() and not starter_item.id in owned:
			owned.append(starter_item.id)
	for id: StringName in bait.keys():
		if options.item(id).get("kind", &"") != &"bait":
			bait.erase(id)
	if not GearRules.can_use(self, &"rod", rod, options):
		rod = options.starter(&"rod").get("id", &"")
	if not GearRules.can_use(self, &"bobber", bobber, options):
		bobber = options.starter(&"bobber").get("id", &"")
	if not GearRules.can_use(self, &"bait", bait_in_use, options):
		bait_in_use = &""


func duplicate_gear() -> GearState:
	return GearState.from_dict(to_dict())
