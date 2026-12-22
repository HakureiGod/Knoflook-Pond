class_name PropCatalog
extends RefCounted
## The props sold at the General Store (data/props.json): things a player places in the world,
## like a campfire or a deck chair, and instruments to play. Each item: {id, name, price, about, seat,
## instrument, reward}. Rewards (the contest cup) are won, not sold. Instruments aren't put down: they're played (Props > Play).

var items: Array[Dictionary] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> PropCatalog:
	var catalog := PropCatalog.new()
	var list: Variant = data.get("props", [])
	if not list is Array:
		errors.append("props.json: 'props' must be a list.")
		return catalog
	for entry: Variant in list:
		if not entry is Dictionary or str(entry.get("id", "")).is_empty():
			errors.append("props.json: every prop needs an id.")
			continue
		catalog.items.append({
			"id": StringName(str(entry.id)),
			"name": str(entry.get("name", entry.id)),
			"price": maxi(int(entry.get("price", 0)), 0),
			"about": str(entry.get("about", "")),
			"seat": bool(entry.get("seat", false)),
			"instrument": bool(entry.get("instrument", false)),
			"reward": bool(entry.get("reward", false)),
		})
	return catalog


## The prop with this id, or {}.
func item(id: StringName) -> Dictionary:
	for entry: Dictionary in items:
		if entry.id == id:
			return entry
	return {}
