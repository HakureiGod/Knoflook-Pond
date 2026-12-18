class_name FishDef
extends RefCounted
## Read-only description of one fish species, loaded from data/fish.json.
## Never changed at runtime: a caught fish is a separate object that refers to this by id.

enum Rarity { COMMON, UNCOMMON, RARE, LEGENDARY }

## Conditions a fish may require. Empty list = can bite any time.
const VALID_CONDITIONS: Array[StringName] = [&"dawn", &"dusk", &"night", &"rain"]

var id: StringName
var display_name: String
var rarity: Rarity
var locations: Array[StringName] = []
var conditions: Array[StringName] = []
var weight_kg_min: float
var weight_kg_max: float
var base_price: int
var sprite_path: String
var placeholder_color: Color


## Builds a FishDef from one JSON entry. Problems are appended to `errors`;
## returns null if the entry is unusable.
static func from_dict(data: Dictionary, errors: PackedStringArray) -> FishDef:
	var def := FishDef.new()
	var label: String = "fish '%s'" % str(data.get("id", "?"))

	def.id = StringName(str(data.get("id", "")))
	if def.id.is_empty():
		errors.append("A fish entry has no id.")
		return null

	def.display_name = str(data.get("name", ""))
	if def.display_name.is_empty():
		errors.append("%s has no name." % label)

	var rarity_text: String = str(data.get("rarity", "")).to_upper()
	if not Rarity.has(rarity_text):
		errors.append("%s has unknown rarity '%s'." % [label, data.get("rarity", "")])
	else:
		def.rarity = Rarity[rarity_text]

	for location_id: Variant in data.get("locations", []):
		def.locations.append(StringName(str(location_id)))
	if def.locations.is_empty():
		errors.append("%s is not placed in any location." % label)

	for condition: Variant in data.get("conditions", []):
		var condition_id := StringName(str(condition))
		if condition_id not in VALID_CONDITIONS:
			errors.append("%s has unknown condition '%s'." % [label, condition_id])
		def.conditions.append(condition_id)

	def.weight_kg_min = float(data.get("weight_kg_min", 0.0))
	def.weight_kg_max = float(data.get("weight_kg_max", 0.0))
	if def.weight_kg_min <= 0.0 or def.weight_kg_max < def.weight_kg_min:
		errors.append("%s has an invalid weight range." % label)

	def.base_price = int(data.get("base_price", 0))
	if def.base_price <= 0:
		errors.append("%s needs a base_price above 0." % label)

	def.sprite_path = str(data.get("sprite", ""))

	var color_text: String = str(data.get("placeholder_color", ""))
	if not Color.html_is_valid(color_text):
		errors.append("%s has an invalid placeholder_color '%s'." % [label, color_text])
		def.placeholder_color = Color.GRAY
	else:
		def.placeholder_color = Color.html(color_text)

	return def


## True if this fish has a real sprite file (otherwise the placeholder is shown).
func has_sprite() -> bool:
	return not sprite_path.is_empty() and ResourceLoader.exists(sprite_path)
