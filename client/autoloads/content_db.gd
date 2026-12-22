extends Node
## Loads all game data from res://data/*.json once at startup and checks it for mistakes.
##
## Other code asks for definitions by id, e.g. ContentDB.fish(&"pike").
## The server reads the same JSON files, so this is the single source of game data.

const FISH_PATH := "res://data/fish.json"
const LOCATIONS_PATH := "res://data/locations.json"
const FISHING_PATH := "res://data/fishing.json"
const CHARACTERS_PATH := "res://data/characters.json"
const COSMETICS_PATH := "res://data/cosmetics.json"
const GEAR_PATH := "res://data/gear.json"
const WEATHER_PATH := "res://data/weather.json"
const PROPS_PATH := "res://data/props.json"
const REQUESTS_PATH := "res://data/requests.json"
const ACHIEVEMENTS_PATH := "res://data/achievements.json"
const PLACEHOLDER_SPRITE_PATH := "res://assets/fish_sprites/_placeholder.png"

## Problems that make the data unusable. Empty means everything loaded fine.
var errors: PackedStringArray = []
## Things worth knowing that don't break anything (e.g. a fish still using a placeholder sprite).
var warnings: PackedStringArray = []

var _fish: Dictionary[StringName, FishDef] = {}
var _locations: Dictionary[StringName, LocationDef] = {}
var _fishing_settings := FishingSettings.new()
var _character_options := CharacterOptions.new()
var _cosmetic_options := CosmeticOptions.new()
var _gear_options := GearOptions.new()
var _prop_catalog := PropCatalog.new()
var _weather_settings := WeatherSettings.new()
var _request_settings := RequestSettings.new()
var _achievements := AchievementList.new()


## Loads in _init (not _ready) so the data is there before later autoloads, like GameSession,
## are created and start reading it.
func _init() -> void:
	load_all()


## (Re)loads every data file and validates cross-references between them.
func load_all() -> void:
	errors.clear()
	warnings.clear()
	_fish.clear()
	_locations.clear()

	for entry: Variant in _read_list(LOCATIONS_PATH, "locations"):
		var location := LocationDef.from_dict(entry, errors)
		if location != null:
			_add_unique(_locations, location.id, location, "location")

	for entry: Variant in _read_list(FISH_PATH, "fish"):
		var fish_def := FishDef.from_dict(entry, errors)
		if fish_def != null:
			_add_unique(_fish, fish_def.id, fish_def, "fish")

	_fishing_settings = FishingSettings.from_dict(_read_dict(FISHING_PATH), errors)
	_character_options = CharacterOptions.from_dict(_read_dict(CHARACTERS_PATH), errors)
	_cosmetic_options = CosmeticOptions.from_dict(_read_dict(COSMETICS_PATH), errors)
	_gear_options = GearOptions.from_dict(_read_dict(GEAR_PATH), errors)
	_prop_catalog = PropCatalog.from_dict(_read_dict(PROPS_PATH), errors)
	_weather_settings = WeatherSettings.from_dict(_read_dict(WEATHER_PATH), errors)
	_request_settings = RequestSettings.from_dict(_read_dict(REQUESTS_PATH), errors)
	_achievements = AchievementList.from_dict(_read_dict(ACHIEVEMENTS_PATH), errors)

	_check_cross_references()

	for problem: String in errors:
		push_error("ContentDB: " + problem)
	print("ContentDB: %d fish, %d locations, %d errors, %d warnings." % [
		_fish.size(), _locations.size(), errors.size(), warnings.size()])


func fish(id: StringName) -> FishDef:
	return _fish.get(id)


func all_fish() -> Array[FishDef]:
	var result: Array[FishDef] = []
	result.assign(_fish.values())
	return result


func fish_in_location(location_id: StringName) -> Array[FishDef]:
	return all_fish().filter(func(f: FishDef) -> bool: return location_id in f.locations)


func fishing_settings() -> FishingSettings:
	return _fishing_settings


func character_options() -> CharacterOptions:
	return _character_options


func cosmetic_options() -> CosmeticOptions:
	return _cosmetic_options


func gear_options() -> GearOptions:
	return _gear_options


func prop_catalog() -> PropCatalog:
	return _prop_catalog


func weather_settings() -> WeatherSettings:
	return _weather_settings


func request_settings() -> RequestSettings:
	return _request_settings


## A map that isn't in locations.json yet, for the map editor's test run. Every fish can bite there.
func add_test_location(id: StringName, display_name: String, scene_path: String) -> void:
	_locations[id] = LocationDef.from_dict({"id": String(id), "name": display_name, "unlock_level": 1, "scene": scene_path}, errors)
	for fish_def: FishDef in _fish.values():
		fish_def.locations.append(id)


func achievements() -> AchievementList:
	return _achievements


func location(id: StringName) -> LocationDef:
	return _locations.get(id)


func all_locations() -> Array[LocationDef]:
	var result: Array[LocationDef] = []
	result.assign(_locations.values())
	return result


## The texture to draw for a fish. When the real sprite is missing this returns the white
## placeholder silhouette; draw it with `modulate = fish_def.placeholder_color`.
func fish_sprite(fish_def: FishDef) -> Texture2D:
	if fish_def.has_sprite():
		return load(fish_def.sprite_path)
	return load(PLACEHOLDER_SPRITE_PATH)


func _check_cross_references() -> void:
	for achievement: Dictionary in _achievements.all:
		if not String(achievement.reward).is_empty() and not _cosmetic_options.item(achievement.reward).get("reward", false):
			errors.append("achievements.json: '%s' gives '%s', which isn't a reward item." % [achievement.id, achievement.reward])
		if achievement.goal == "fish_in" and not _locations.has(StringName(str(achievement.location))):
			errors.append("achievements.json: '%s' names an unknown location." % achievement.id)
	for keeper: Dictionary in _request_settings.keepers:
		if RequestRules.request_for(keeper, 0, all_fish(), _fishing_settings, _request_settings.coins_factor).is_empty():
			errors.append("requests.json: no fish fits keeper '%s'." % keeper.id)
	for fish_def: FishDef in _fish.values():
		for location_id: StringName in fish_def.locations:
			if not _locations.has(location_id):
				errors.append("fish '%s' is placed in unknown location '%s'." % [fish_def.id, location_id])
		if not fish_def.has_sprite():
			warnings.append("fish '%s' uses the placeholder sprite." % fish_def.id)
	for location_def: LocationDef in _locations.values():
		if fish_in_location(location_def.id).is_empty():
			warnings.append("location '%s' has no fish yet." % location_def.id)
		if location_def.scene_path.is_empty():
			warnings.append("location '%s' has no scene yet." % location_def.id)
		elif not location_def.is_built():
			errors.append("location '%s' points to missing scene %s." % [location_def.id, location_def.scene_path])


func _read_list(path: String, key: String) -> Array:
	if not FileAccess.file_exists(path):
		errors.append("Missing data file %s." % path)
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get(key) is Array:
		errors.append("%s is not valid JSON with a '%s' list." % [path, key])
		return []
	return parsed[key]


func _read_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("Missing data file %s." % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("%s is not valid JSON." % path)
		return {}
	return parsed


func _add_unique(target: Dictionary, id: StringName, value: Variant, kind: String) -> void:
	if target.has(id):
		errors.append("Duplicate %s id '%s'." % [kind, id])
	else:
		target[id] = value
