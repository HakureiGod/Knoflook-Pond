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


## How steep the ground is at a point: metres up per metre along.
func slope_at(x: float, z: float) -> float:
	var step := 0.4
	return Vector2(height_at(x + step, z) - height_at(x - step, z), height_at(x, z + step) - height_at(x, z - step)).length() / (step * 2.0)


## Where a ray meets the ground, or Vector3.INF.
func ray_hit(from: Vector3, direction: Vector3, longest := 400.0) -> Vector3:
	var half := size() / 2.0
	var before := 0.0
	var along := 0.0
	while along < longest:
		var at := from + direction * along
		var above := at.y - height_at(at.x, at.z)
		if above <= 0.0 and along > 0.0:
			for i: int in 12:  # close in on the exact spot
				var middle := (before + along) / 2.0
				var spot := from + direction * middle
				if spot.y - height_at(spot.x, spot.z) > 0.0:
					before = middle
				else:
					along = middle
			var hit := from + direction * along
			return hit if absf(hit.x) <= half and absf(hit.z) <= half else Vector3.INF
		before = along
		along += clampf(above * 0.5, 0.2, 5.0)
	return Vector3.INF
