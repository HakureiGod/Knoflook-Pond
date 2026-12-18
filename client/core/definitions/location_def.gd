class_name LocationDef
extends RefCounted
## Read-only description of one fishing location, loaded from data/locations.json.

var id: StringName
var display_name: String
var unlock_level: int
## The location's scene (res://...). Empty while a location is planned but not built yet.
var scene_path: String


## Builds a LocationDef from one JSON entry. Problems are appended to `errors`;
## returns null if the entry is unusable.
static func from_dict(data: Dictionary, errors: PackedStringArray) -> LocationDef:
	var def := LocationDef.new()
	var label: String = "location '%s'" % str(data.get("id", "?"))

	def.id = StringName(str(data.get("id", "")))
	if def.id.is_empty():
		errors.append("A location entry has no id.")
		return null

	def.display_name = str(data.get("name", ""))
	if def.display_name.is_empty():
		errors.append("%s has no name." % label)

	def.unlock_level = int(data.get("unlock_level", 0))
	if def.unlock_level < 1:
		errors.append("%s needs an unlock_level of 1 or more." % label)

	def.scene_path = str(data.get("scene", ""))
	return def


## True if this location has a scene that can be loaded.
func is_built() -> bool:
	return not scene_path.is_empty() and ResourceLoader.exists(scene_path)
