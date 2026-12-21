class_name GroundPaint
extends RefCounted
## What kind of ground lies where in a location, in squares of CELL metres (one 16-pixel tile of
## the Knoflook Idle tileset each), and the material that draws it (assets/shaders/ground.gdshader).
## The shader picks each square's edge and corner pieces from its neighbours, the way Knoflook
## Idle's groundTile() does, so patches of dirt, sand or short grass get tufted grassy edges.
##
##     var paint := GroundPaint.new(world_size)
##     paint.fill(func(x, z): return GroundPaint.Kind.SAND if height_at(x, z) < 0.2 else GroundPaint.Kind.GRASS)
##     paint.add_clearing(Vector2(4, 2), 2.0)
##     paint.add_path([Vector2(0, 20), Vector2(1, 12)], 1.3)
##     ground_mesh.material_override = paint.material()

## Ground kinds: also the block of the tile atlas (assets/art/ground/ground_tiles.png).
enum Kind { GRASS, SHORT, DIRT, SAND, ROCK, SNOW, BED }

const CELL := 0.5
const SHADER := preload("res://assets/shaders/ground.gdshader")
const ATLAS := preload("res://assets/art/ground/ground_tiles.png")
## Share of thick-grass squares with a flower, pebble or tuft (as in Knoflook Idle).
const DECOR_CHANCE := 0.08

var world_size: float
var cells: int
var _kinds: PackedByteArray
var _noise := FastNoiseLite.new()
var _patch_noise := FastNoiseLite.new()
var _texture: ImageTexture


func _init(size: float, seed_value := 11) -> void:
	world_size = size
	cells = ceili(size / CELL)
	_kinds = PackedByteArray()
	_kinds.resize(cells * cells)
	_noise.seed = seed_value
	_noise.frequency = 0.35
	_patch_noise.seed = seed_value + 1
	_patch_noise.frequency = 0.08


## Sets every square from `kind_at(x, z) -> Kind`, asked at the square's middle.
func fill(kind_at: Callable) -> void:
	for row: int in cells:
		for col: int in cells:
			var middle := cell_center(col, row)
			_kinds[row * cells + col] = int(kind_at.call(middle.x, middle.y))
	_texture = null


## Grass with patches of short grass here and there.
func grass_kind(x: float, z: float) -> Kind:
	return Kind.SHORT if _patch_noise.get_noise_2d(x, z) > 0.32 else Kind.GRASS


## A path through `points` (smoothed into a curve), `width` metres wide give or take a little.
## Paths don't go into the water (lake bed) or over rock and snow, nor over the kinds in `keep`
## (on a beach a path just runs out into the sand).
func add_path(points: Array, width: float, keep: Array = []) -> void:
	var curve := smooth(points)
	var travelled := 0.0
	for i: int in curve.size():
		if i > 0:
			travelled += curve[i].distance_to(curve[i - 1])
		var half := width * 0.5 * (0.85 + 0.3 * (_noise.get_noise_1d(travelled * 2.0) * 0.5 + 0.5))
		_stamp(curve[i], half, Kind.DIRT, [Kind.BED, Kind.ROCK, Kind.SNOW] + keep)


## A trampled patch of short grass, round `center` (on grass only).
func add_clearing(center: Vector2, radius: float) -> void:
	var steps := ceili(radius / CELL)
	for dr: int in range(-steps, steps + 1):
		for dc: int in range(-steps, steps + 1):
			var spot := center + Vector2(dc, dr) * CELL
			var wobble := 1.0 + 0.25 * _noise.get_noise_2d(spot.x * 3.0, spot.y * 3.0)
			if spot.distance_to(center) <= radius * wobble and kind_at(spot.x, spot.y) == Kind.GRASS:
				set_kind(spot.x, spot.y, Kind.SHORT)


## The ground kind at a point (GRASS outside the map).
func kind_at(x: float, z: float) -> Kind:
	var cell := cell_of(x, z)
	if cell.x < 0 or cell.y < 0 or cell.x >= cells or cell.y >= cells:
		return Kind.GRASS
	return _kinds[cell.y * cells + cell.x] as Kind


func set_kind(x: float, z: float, kind: Kind) -> void:
	var cell := cell_of(x, z)
	if cell.x >= 0 and cell.y >= 0 and cell.x < cells and cell.y < cells:
		_kinds[cell.y * cells + cell.x] = kind
		_texture = null


## True on a path, or within `margin` metres of one (for keeping trees and grass off paths).
func on_path(spot: Vector2, margin := 0.0) -> bool:
	if margin <= 0.0:
		return kind_at(spot.x, spot.y) == Kind.DIRT
	var steps := ceili(margin / CELL)
	for dr: int in range(-steps, steps + 1):
		for dc: int in range(-steps, steps + 1):
			var offset := Vector2(dc, dr) * CELL
			if offset.length() <= margin + 0.01 and kind_at(spot.x + offset.x, spot.y + offset.y) == Kind.DIRT:
				return true
	return false


func cell_of(x: float, z: float) -> Vector2i:
	var half := world_size / 2.0
	return Vector2i(floori((x + half) / CELL), floori((z + half) / CELL))


func cell_center(col: int, row: int) -> Vector2:
	var half := world_size / 2.0
	return Vector2(-half + (col + 0.5) * CELL, -half + (row + 0.5) * CELL)


## The map as a texture (one byte per square: its Kind), for the shader.
func texture() -> ImageTexture:
	if _texture == null:
		var image := Image.create_from_data(cells, cells, false, Image.FORMAT_R8, _kinds)
		_texture = ImageTexture.create_from_image(image)
	return _texture


## The material for the ground mesh.
func material() -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("atlas", ATLAS)
	result.set_shader_parameter("kind_map", texture())
	result.set_shader_parameter("map_origin", Vector2(-world_size / 2.0, -world_size / 2.0))
	result.set_shader_parameter("map_cells", cells)
	result.set_shader_parameter("cell_size", CELL)
	result.set_shader_parameter("decor_chance", DECOR_CHANCE)
	return result


## A smooth curve through `points` (Catmull-Rom), with a point every 0.2 m or so.
static func smooth(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	if points.size() < 2:
		for point: Vector2 in points:
			result.append(point)
		return result
	for i: int in points.size() - 1:
		var p0: Vector2 = points[maxi(i - 1, 0)]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[i + 1]
		var p3: Vector2 = points[mini(i + 2, points.size() - 1)]
		var steps := maxi(ceili(p1.distance_to(p2) / 0.2), 1)
		for s: int in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			result.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	result.append(points[-1])
	return result


func _stamp(center: Vector2, radius: float, kind: Kind, keep: Array) -> void:
	var steps := ceili(radius / CELL) + 1
	var base := cell_of(center.x, center.y)
	for dr: int in range(-steps, steps + 1):
		for dc: int in range(-steps, steps + 1):
			var col := base.x + dc
			var row := base.y + dr
			if col < 0 or row < 0 or col >= cells or row >= cells:
				continue
			if cell_center(col, row).distance_to(center) > radius:
				continue
			var index := row * cells + col
			if int(_kinds[index]) in keep:
				continue
			_kinds[index] = kind
	_texture = null
