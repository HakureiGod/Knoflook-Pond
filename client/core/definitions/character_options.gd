class_name CharacterOptions
extends RefCounted
## The character types and colour palettes players choose from (data/characters.json).

## Each: {"id": StringName, "name": String, "body": int, "accent": int} (suggested colours).
var species: Array[Dictionary] = []
var body_colors: Array[Color] = []
var accent_colors: Array[Color] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> CharacterOptions:
	var options := CharacterOptions.new()
	for value: Variant in data.get("body_colors", []):
		options.body_colors.append(Color.from_string(str(value), Color.MAGENTA))
	for value: Variant in data.get("accent_colors", []):
		options.accent_colors.append(Color.from_string(str(value), Color.MAGENTA))
	if options.body_colors.is_empty() or options.accent_colors.is_empty():
		errors.append("characters.json: body_colors and accent_colors may not be empty.")
	var seen := {}
	for entry: Variant in data.get("species", []):
		if not entry is Dictionary:
			continue
		var id := StringName(str(entry.get("id", "")))
		if id.is_empty() or seen.has(id):
			errors.append("characters.json: a species has no id or a duplicate id ('%s')." % id)
			continue
		seen[id] = true
		var body := int(entry.get("body", 0))
		var accent := int(entry.get("accent", 0))
		if body < 0 or body >= options.body_colors.size() or accent < 0 or accent >= options.accent_colors.size():
			errors.append("characters.json: species '%s' suggests a colour outside the palettes." % id)
		options.species.append({"id": id, "name": str(entry.get("name", id)), "body": body, "accent": accent})
	if options.species.is_empty():
		errors.append("characters.json: there are no species.")
	return options


func species_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in species:
		ids.append(entry.id)
	return ids


func species_entry(id: StringName) -> Dictionary:
	for entry: Dictionary in species:
		if entry.id == id:
			return entry
	return {}


## True if this appearance only uses types and colours that exist.
func is_valid(appearance: Appearance) -> bool:
	return appearance != null and not species_entry(appearance.species).is_empty() \
		and appearance.body >= 0 and appearance.body < body_colors.size() \
		and appearance.accent >= 0 and appearance.accent < accent_colors.size()


## A type with its suggested colours.
func suggested(id: StringName) -> Appearance:
	var entry := species_entry(id)
	var appearance := Appearance.new()
	appearance.species = id
	appearance.body = int(entry.get("body", 0))
	appearance.accent = int(entry.get("accent", 0))
	return appearance
