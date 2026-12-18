class_name GearOptions
extends RefCounted
## Fishing gear (data/gear.json): rods, bobbers, bait and bag upgrades, with their effects.

const KINDS: Array[StringName] = [&"rod", &"bobber", &"bait", &"bag"]

## Most of one bait a player can carry.
var max_bait := 99
## Each item: {"id", "name", "kind" (StringName except name), "price": int, "starter": bool,
## "pack": int (bait), "zone_bonus", "reel_power" (rod), "hook_bonus_ms": int, "color": Color
## (bobber), "bite_speed", "rarity_bonus" (bait), "capacity": int (bag)}, in data order.
var items: Array[Dictionary] = []
var _by_id: Dictionary[StringName, Dictionary] = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> GearOptions:
	var options := GearOptions.new()
	options.max_bait = int(data.get("max_bait", 99))
	var last_capacity := 0
	for entry: Variant in data.get("items", []):
		if not entry is Dictionary:
			continue
		var id := StringName(str(entry.get("id", "")))
		if id.is_empty() or options._by_id.has(id):
			errors.append("gear.json: an item has no id or a duplicate id ('%s')." % id)
			continue
		var item := {
			"id": id,
			"name": str(entry.get("name", id)),
			"kind": StringName(str(entry.get("kind", ""))),
			"price": int(entry.get("price", 0)),
			"starter": bool(entry.get("starter", false)),
			"pack": int(entry.get("pack", 1)),
			"zone_bonus": float(entry.get("zone_bonus", 0.0)),
			"reel_power": float(entry.get("reel_power", 1.0)),
			"hook_bonus_ms": int(entry.get("hook_bonus_ms", 0)),
			"color": Color.from_string(str(entry.get("color", "#e8473c")), Color.MAGENTA),
			"bite_speed": float(entry.get("bite_speed", 1.0)),
			"rarity_bonus": float(entry.get("rarity_bonus", 1.0)),
			"capacity": int(entry.get("capacity", 0)),
		}
		if not item.kind in KINDS:
			errors.append("gear.json: item '%s' has unknown kind '%s'." % [id, item.kind])
		if item.price < 0 or (not item.starter and item.price == 0):
			errors.append("gear.json: item '%s' needs a price above 0 (or to be a starter)." % id)
		if item.kind == &"bait" and (item.starter or item.pack <= 0 or item.bite_speed <= 0.0 or item.rarity_bonus <= 0.0):
			errors.append("gear.json: bait '%s' needs a pack above 0, positive effects and no starter flag." % id)
		if item.kind == &"bag":
			if item.capacity <= last_capacity:
				errors.append("gear.json: bag upgrades must grow in order ('%s')." % id)
			last_capacity = item.capacity
		options.items.append(item)
		options._by_id[id] = item
	for kind: StringName in [&"rod", &"bobber"]:
		if options.items.filter(func(i: Dictionary) -> bool: return i.kind == kind and i.starter).size() != 1:
			errors.append("gear.json: there must be exactly one starter %s." % kind)
	return options


## The item with this id, or {} if there is none.
func item(id: StringName) -> Dictionary:
	return _by_id.get(id, {})


func items_of(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in items:
		if entry.kind == kind:
			result.append(entry)
	return result


## The starter item of a kind (rod or bobber), or {}.
func starter(kind: StringName) -> Dictionary:
	for entry: Dictionary in items:
		if entry.kind == kind and entry.starter:
			return entry
	return {}


## The bag upgrade that must be owned before `bag_item` can be bought, or {} for the first.
func previous_bag(bag_item: Dictionary) -> Dictionary:
	var previous := {}
	for entry: Dictionary in items_of(&"bag"):
		if entry.id == bag_item.id:
			return previous
		previous = entry
	return {}
