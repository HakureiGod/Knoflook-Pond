class_name Appearance
extends RefCounted
## What a player's character looks like: a type from data/characters.json and two palette colours.

var species: StringName = &"human"
## Indexes into CharacterOptions.body_colors / accent_colors.
var body := 0
var accent := 0


func to_dict() -> Dictionary:
	return {"species": String(species), "body": body, "accent": accent}


static func from_dict(data: Variant) -> Appearance:
	if not data is Dictionary:
		return null
	var appearance := Appearance.new()
	appearance.species = StringName(str(data.get("species", "human")))
	appearance.body = int(data.get("body", 0))
	appearance.accent = int(data.get("accent", 0))
	return appearance


func duplicate_appearance() -> Appearance:
	return Appearance.from_dict(to_dict())


func equals(other: Appearance) -> bool:
	return other != null and other.species == species and other.body == body and other.accent == accent
