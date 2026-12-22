class_name CharacterOptions
extends RefCounted
## The character types and colour palettes players choose from (data/characters.json).

## Each: {"id": StringName, "name": String, "body": int, "accent": int, "dressed": bool} (suggested
## colours; dressed: has hair and clothes to choose).
var species: Array[Dictionary] = []
var body_colors: Array[Color] = []
var accent_colors: Array[Color] = []
## Shirts and trousers.
var cloth_colors: Array[Color] = []
## Each: {"id": StringName, "name": String}. The first is what characters from before hairstyles get.
var hair_styles: Array[Dictionary] = []


static func from_dict(data: Dictionary, errors: PackedStringArray) -> CharacterOptions:
	var options := CharacterOptions.new()
	for value: Variant in data.get("body_colors", []):
		options.body_colors.append(Color.from_string(str(value), Color.MAGENTA))
	for value: Variant in data.get("accent_colors", []):
		options.accent_colors.append(Color.from_string(str(value), Color.MAGENTA))
	for value: Variant in data.get("cloth_colors", []):
		options.cloth_colors.append(Color.from_string(str(value), Color.MAGENTA))
	for entry: Variant in data.get("hair_styles", []):
		if entry is Dictionary:
			options.hair_styles.append({"id": StringName(str(entry.get("id", ""))), "name": str(entry.get("name", ""))})
	if options.cloth_colors.size() < 2 or options.hair_styles.is_empty():
		errors.append("characters.json: cloth_colors needs at least two colours and hair_styles at least one style.")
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
		options.species.append({"id": id, "name": str(entry.get("name", id)), "body": body, "accent": accent,
			"dressed": bool(entry.get("dressed", false))})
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
		and appearance.accent >= 0 and appearance.accent < accent_colors.size() \
		and has_hair_style(appearance.hair) \
		and appearance.shirt >= 0 and appearance.shirt < cloth_colors.size() \
		and appearance.trousers >= 0 and appearance.trousers < cloth_colors.size()


func has_hair_style(id: StringName) -> bool:
	return hair_styles.any(func(style: Dictionary) -> bool: return style.id == id)


func cloth_color(index: int) -> Color:
	return cloth_colors[clampi(index, 0, cloth_colors.size() - 1)]


## True if this type has hair and clothes to choose.
func is_dressed(id: StringName) -> bool:
	return bool(species_entry(id).get("dressed", false))


## A type with its suggested colours.
func suggested(id: StringName) -> Appearance:
	var entry := species_entry(id)
	var appearance := Appearance.new()
	appearance.species = id
	appearance.body = int(entry.get("body", 0))
	appearance.accent = int(entry.get("accent", 0))
	return appearance
