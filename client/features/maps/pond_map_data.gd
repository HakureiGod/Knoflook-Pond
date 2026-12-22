@tool
class_name PondMapData
extends Resource
## The land of a map made in the Pond Maps editor: a square grid of heights. Saved inside the map's
## scene. Heights are kept as drawn; the water level is taken off when reading them, because the
## water itself always lies at height 0 (ducks, bobbers and the server count on that).

## The size of one ground square in metres (two triangles), as in the first maps.
const SQUARE := 1.5
const LOWEST := -6.0
const HIGHEST := 30.0

enum Start { FLAT, HILLS, POND }

## Ground squares along each side.
@export var squares := 40
## One height per corner, row by row: (squares + 1) x (squares + 1).
@export var heights := PackedFloat32Array()
@export var water_level := 0.0
## Plants and rocks (MapCatalog.PLANTS), five numbers each: which of `plant_kinds`, x, z, turn, size.
@export var plants := PackedFloat32Array()
@export var plant_kinds := PackedStringArray()

const PLANT_NUMBERS := 5
const NO_POND := -1000.0

## Per corner: the level (above the normal water) of the high pond over it, or NO_POND. Worked out by
## PondMap.refresh_water; empty while there are no high ponds.
var pond_levels := PackedFloat32Array()


## New land, `size_squares` squares wide.
static func create(size_squares: int, start: Start, seed_value := 7) -> PondMapData:
	var data := PondMapData.new()
	data.squares = size_squares
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.06
	var corners := size_squares + 1
	data.heights.resize(corners * corners)
	var pond := data.size() * 0.18
	for row: int in corners:
		for col: int in corners:
			var spot := data.corner(col, row)
			var height := 0.5
			if start != Start.FLAT:
				height = 0.6 + noise.get_noise_2d(spot.x, spot.y) * (1.6 if start == Start.HILLS else 0.8)
				height = maxf(height, 0.35)  # hills, not puddles
			if start == Start.POND:
				var inside := 1.0 - spot.length() / (pond + 2.0)
				if inside > 0.0:
					height = lerpf(height, -1.6, smoothstep(0.0, 0.6, inside))
			data.heights[row * corners + col] = snappedf(height, 0.001)
	return data


## Width of the whole map in metres.
func size() -> float:
	return squares * SQUARE


func corners() -> int:
	return squares + 1


## Where a corner lies (x, z); the map's middle is at 0, 0.
func corner(col: int, row: int) -> Vector2:
	return Vector2(col, row) * SQUARE - Vector2.ONE * size() / 2.0


## A corner's height above the water.
func corner_height(col: int, row: int) -> float:
	return heights[row * (squares + 1) + col] - water_level


## The ground's height above the water at a point, exactly as drawn (on its triangle). Past the
## edge: the height at the edge.
func height_at(x: float, z: float) -> float:
	var half := size() / 2.0
	var gx := clampf((x + half) / SQUARE, 0.0, squares - 0.0001)
	var gz := clampf((z + half) / SQUARE, 0.0, squares - 0.0001)
	var col := int(gx)
	var row := int(gz)
	var fx := gx - col
	var fz := gz - row
	var a := corner_height(col, row)
	var c := corner_height(col + 1, row + 1)
	if fx >= fz:
		var b := corner_height(col + 1, row)
		return a + (b - a) * fx + (c - b) * fz
	var d := corner_height(col, row + 1)
	return a + (d - a) * fz + (c - d) * fx


## The level of the high pond over a ground triangle (the first of a square: along the top right), or
## NO_POND.
func triangle_pond(col: int, row: int, first: bool) -> float:
	if pond_levels.size() != heights.size():
		return NO_POND
	var at := row * (squares + 1) + col
	var other := at + 1 if first else at + squares + 1
	return maxf(maxf(pond_levels[at], pond_levels[at + squares + 2]), pond_levels[other])


## The height of the water that belongs at a point: a high pond's, or 0, the normal water. (Whether
## the ground there is under it: is_wet.)
func water_at(x: float, z: float) -> float:
	if pond_levels.is_empty():
		return 0.0
	var half := size() / 2.0
	var gx := clampf((x + half) / SQUARE, 0.0, squares - 0.0001)
	var gz := clampf((z + half) / SQUARE, 0.0, squares - 0.0001)
	var level := triangle_pond(int(gx), int(gz), gx - int(gx) >= gz - int(gz))
	return 0.0 if level == NO_POND else level


func is_wet(x: float, z: float) -> bool:
	return height_at(x, z) < water_at(x, z)


## The height above (or below) the water that belongs there.
func above_water(x: float, z: float) -> float:
	return height_at(x, z) - water_at(x, z)


## How steep the ground is at a point: metres up per metre along.
func slope_at(x: float, z: float) -> float:
	var step := 0.4
	return Vector2(height_at(x + step, z) - height_at(x - step, z), height_at(x, z + step) - height_at(x, z - step)).length() / (step * 2.0)


## Where a ray meets the ground (`or_water`: or the water over it), or Vector3.INF.
func ray_hit(from: Vector3, direction: Vector3, or_water := false, longest := 400.0) -> Vector3:
	var half := size() / 2.0
	var before := 0.0
	var along := 0.0
	while along < longest:
		var at := from + direction * along
		var above := at.y - _top(at, or_water)
		if above <= 0.0 and along > 0.0:
			for i: int in 12:  # close in on the exact spot
				var middle := (before + along) / 2.0
				var spot := from + direction * middle
				if spot.y - _top(spot, or_water) > 0.0:
					before = middle
				else:
					along = middle
			var hit := from + direction * along
			return hit if absf(hit.x) <= half and absf(hit.z) <= half else Vector3.INF
		before = along
		along += clampf(above * 0.5, 0.2, 5.0)
	return Vector3.INF


func _top(at: Vector3, or_water: bool) -> float:
	return maxf(height_at(at.x, at.z), water_at(at.x, at.z)) if or_water else height_at(at.x, at.z)


# --- Plants -----------------------------------------------------------------------------------

func plant_count() -> int:
	return plants.size() / PLANT_NUMBERS


func plant_kind(i: int) -> String:
	return plant_kinds[int(plants[i * PLANT_NUMBERS])]


func plant_spot(i: int) -> Vector2:
	return Vector2(plants[i * PLANT_NUMBERS + 1], plants[i * PLANT_NUMBERS + 2])


func plant_turn(i: int) -> float:
	return plants[i * PLANT_NUMBERS + 3]


func plant_size(i: int) -> float:
	return plants[i * PLANT_NUMBERS + 4]


func add_plant(kind: String, spot: Vector2, turn: float, plant_scale: float) -> void:
	var index := plant_kinds.find(kind)
	if index < 0:
		index = plant_kinds.size()
		plant_kinds.append(kind)
	plants.append_array(PackedFloat32Array([index, snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(turn, 0.01), snappedf(plant_scale, 0.01)]))


## Takes away the plants within `radius` of a spot. True if there were any. `only_solid`: leaves
## things you walk through (grass, flowers).
func remove_plants(at: Vector2, radius: float, only_solid := false) -> bool:
	var kept := PackedFloat32Array()
	for i: int in plant_count():
		var here := plant_spot(i).distance_to(at) <= radius
		if here and only_solid:
			here = not ((MapCatalog.PLANTS.get(plant_kind(i), {}) as Dictionary).get("block", []) as Array).is_empty()
		if not here:
			kept.append_array(plants.slice(i * PLANT_NUMBERS, (i + 1) * PLANT_NUMBERS))
	var changed := kept.size() != plants.size()
	plants = kept
	return changed


## Whether this kind can grow here: on dry land, in the shallows or out on the water.
func suits_plant(kind: String, spot: Vector2) -> bool:
	var half := size() / 2.0 - 0.5
	if absf(spot.x) > half or absf(spot.y) > half:
		return false
	var y := above_water(spot.x, spot.y)
	match str(MapCatalog.PLANTS[kind].on):
		"water": return y < -0.3
		"shore": return y < 0.05 and y > -0.75
	return y > 0.15


## Whether there's room for one more: far enough from the others.
func has_room(kind: String, spot: Vector2, crowding := 1.0) -> bool:
	var clear := float(MapCatalog.PLANTS[kind].clear)
	for i: int in plant_count():
		var away := plant_spot(i).distance_squared_to(spot)
		if away > 16.0:
			continue
		var other := plant_kind(i)
		var needed := clear / crowding
		if other != kind:
			needed = (clear + float((MapCatalog.PLANTS.get(other, {"clear": 0.5}) as Dictionary).clear)) * 0.3
		if away < needed * needed:
			return false
	return true


## The flat direction to the nearest water, or Vector2.ZERO if there's none within `farthest` metres.
func water_direction(from: Vector2, farthest := 25.0) -> Vector2:
	var distance := 0.5
	while distance < farthest:
		var total := Vector2.ZERO
		for i: int in 32:
			var way := Vector2.from_angle(TAU * i / 32.0)
			var spot := from + way * distance
			if above_water(spot.x, spot.y) < -0.1 and absf(spot.x) < size() / 2.0 and absf(spot.y) < size() / 2.0:
				total += way
		if total.length() > 0.1:
			return total.normalized()
		distance += 0.5
	return Vector2.ZERO
