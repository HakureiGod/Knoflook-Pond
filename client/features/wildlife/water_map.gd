class_name WaterMap
extends RefCounted
## Where a location's water is, read from its layout file (data/layouts/<id>.json, made by
## LayoutExport): a 0.5 m grid of water and dry cells. Animals use it to stay in or out of the water.

## Where the layout files are. (Not LayoutExport.layout_path: tests/ isn't in the exported game.)
const LAYOUT_DIR := "res://data/layouts"
## The height of the water surface (all locations' water planes sit here).
const WATER_Y := 0.04

var cell := 0.5
var min_x := 0.0
var min_z := 0.0
var columns := 0
var _rows: PackedStringArray = []
## Bounds of the location (x, z min and max), for picking points on land.
var bounds := Rect2()


## The water map of a location, or null if its layout file is missing.
static func load_for(location_id: StringName) -> WaterMap:
	var path := "%s/%s.json" % [LAYOUT_DIR, location_id]
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("water") is Dictionary:
		return null
	var map := WaterMap.new()
	var water: Dictionary = data.water
	map.cell = float(water.get("cell", 0.5))
	map.min_x = float(water.get("min_x", 0.0))
	map.min_z = float(water.get("min_z", 0.0))
	map.columns = int(water.get("columns", 0))
	map._rows = PackedStringArray(water.get("rows", []))
	var b: Dictionary = data.get("bounds", {})
	map.bounds = Rect2(float(b.get("min_x", -30)), float(b.get("min_z", -30)),
		float(b.get("max_x", 30)) - float(b.get("min_x", -30)), float(b.get("max_z", 30)) - float(b.get("min_z", -30)))
	return map


func is_water(x: float, z: float) -> bool:
	var column := floori((x - min_x) / cell)
	var row := floori((z - min_z) / cell)
	if row < 0 or row >= _rows.size() or column < 0 or column >= _rows[row].length():
		return false
	return _rows[row][column] == "1"


## Water with at least `margin` metres of water all around (so a duck isn't against the shore).
func is_open_water(x: float, z: float, margin: float) -> bool:
	if not is_water(x, z):
		return false
	for angle_step: int in 8:
		var angle := TAU * angle_step / 8.0
		if not is_water(x + cos(angle) * margin, z + sin(angle) * margin):
			return false
	return true


## True if the straight line from a to b stays on water (checked every half metre).
func water_path(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(ceili(a.distance_to(b) / 0.5), 1)
	for i: int in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		if not is_water(p.x, p.y):
			return false
	return true


## True if there is water within `distance` metres (land near the shore).
func near_water(x: float, z: float, distance: float) -> bool:
	for angle_step: int in 12:
		var angle := TAU * angle_step / 12.0
		for d: float in [distance * 0.5, distance]:
			if is_water(x + cos(angle) * d, z + sin(angle) * d):
				return true
	return false


## A random point of open water, or Vector2.INF after `tries` misses.
func random_open_water(rng: RandomNumberGenerator, margin: float, tries := 60) -> Vector2:
	for i: int in tries:
		var x := rng.randf_range(bounds.position.x, bounds.end.x)
		var z := rng.randf_range(bounds.position.y, bounds.end.y)
		if is_open_water(x, z, margin):
			return Vector2(x, z)
	return Vector2.INF
