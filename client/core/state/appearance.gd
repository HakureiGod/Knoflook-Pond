class_name Appearance
extends RefCounted
## What a player's character looks like: a type from data/characters.json, two palette colours,
## and what they wear in each slot of data/cosmetics.json ("" = nothing).

var species: StringName = &"human"
## Indexes into CharacterOptions.body_colors / accent_colors.
var body := 0
var accent := 0
## Cosmetic item ids, one per slot ("" = nothing worn there).
var hat: StringName = &""
var face: StringName = &""
var neck: StringName = &""
## For types with a modelled body: a hairstyle, and the colours of their clothes (indexes into
## CharacterOptions.cloth_colors).
var hair: StringName = &"short"
var shirt := 0
var trousers := 1


func to_dict() -> Dictionary:
	return {"species": String(species), "body": body, "accent": accent,
		"hat": String(hat), "face": String(face), "neck": String(neck),
		"hair": String(hair), "shirt": shirt, "trousers": trousers}


static func from_dict(data: Variant) -> Appearance:
	if not data is Dictionary:
		return null
	var appearance := Appearance.new()
	appearance.species = StringName(str(data.get("species", "human")))
	appearance.body = int(data.get("body", 0))
	appearance.accent = int(data.get("accent", 0))
	appearance.hat = StringName(str(data.get("hat", "")))
	appearance.face = StringName(str(data.get("face", "")))
	appearance.neck = StringName(str(data.get("neck", "")))
	appearance.hair = StringName(str(data.get("hair", "short")))
	appearance.shirt = int(data.get("shirt", 0))
	appearance.trousers = int(data.get("trousers", 1))
	return appearance


## The item worn in `slot` ("hat", "face" or "neck").
func worn(slot: StringName) -> StringName:
	match slot:
		&"hat": return hat
		&"face": return face
		&"neck": return neck
	return &""


func set_worn(slot: StringName, item_id: StringName) -> void:
	match slot:
		&"hat": hat = item_id
		&"face": face = item_id
		&"neck": neck = item_id


func duplicate_appearance() -> Appearance:
	return Appearance.from_dict(to_dict())


func equals(other: Appearance) -> bool:
	return other != null and other.to_dict() == to_dict()
