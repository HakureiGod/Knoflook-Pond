class_name CosmeticOptions
extends RefCounted
## The clothes players can own and wear (data/cosmetics.json): slots and items.

## Shapes CharacterModel knows how to draw.
const SHAPES: Array[StringName] = [&"cap", &"beanie", &"wide_hat", &"bucket_hat", &"top_hat", &"crown",
	&"glasses", &"sunglasses", &"bandana", &"scarf", &"bow_tie",
	&"lily_hat", &"captain_hat", &"fish_hat", &"rain_hat", &"star_glasses", &"garland", &"medal"]

## Each: {"id": StringName, "name": String}, in display order.
var slots: Array[Dictionary] = []
## Each: {"id", "name", "slot", "shape" (StringName except name), "color": Color, "price": int, "starter": bool,
## "reward": bool (comes with an achievement)}.
var items: Array[Dictionary] = []
var _by_id: Dictionary[StringName, Dictionary] = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> CosmeticOptions:
	var options := CosmeticOptions.new()
	var slot_ids := {}
	for entry: Variant in data.get("slots", []):
		if entry is Dictionary and not str(entry.get("id", "")).is_empty():
			var id := StringName(str(entry.id))
			slot_ids[id] = true
			options.slots.append({"id": id, "name": str(entry.get("name", id))})
	if options.slots.is_empty():
		errors.append("cosmetics.json: there are no slots.")
	for entry: Variant in data.get("items", []):
		if not entry is Dictionary:
			continue
		var id := StringName(str(entry.get("id", "")))
		if id.is_empty() or options._by_id.has(id):
			errors.append("cosmetics.json: an item has no id or a duplicate id ('%s')." % id)
			continue
		var item := {
			"id": id,
			"name": str(entry.get("name", id)),
			"slot": StringName(str(entry.get("slot", ""))),
			"shape": StringName(str(entry.get("shape", ""))),
			"color": Color.from_string(str(entry.get("color", "")), Color.MAGENTA),
			"price": int(entry.get("price", 0)),
			"starter": bool(entry.get("starter", false)),
			"reward": bool(entry.get("reward", false)),
		}
		if not slot_ids.has(item.slot):
			errors.append("cosmetics.json: item '%s' uses unknown slot '%s'." % [id, item.slot])
		if not item.shape in SHAPES:
			errors.append("cosmetics.json: item '%s' uses unknown shape '%s'." % [id, item.shape])
		if item.price < 0 or (not item.starter and not item.reward and item.price == 0):
			errors.append("cosmetics.json: item '%s' needs a price above 0 (or to be a starter)." % id)
		options.items.append(item)
		options._by_id[id] = item
	return options


## The item with this id, or {} if there is none.
func item(id: StringName) -> Dictionary:
	return _by_id.get(id, {})


func slot_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for slot: Dictionary in slots:
		ids.append(slot.id)
	return ids


func items_in_slot(slot: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in items:
		if entry.slot == slot:
			result.append(entry)
	return result


## True if the clothes stall sells it (or everyone has it); rewards aren't shown there.
func is_in_shop(id: StringName) -> bool:
	return not item(id).is_empty() and not item(id).reward


## Ids everyone owns from the start.
func starter_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in items:
		if entry.starter:
			ids.append(entry.id)
	return ids
