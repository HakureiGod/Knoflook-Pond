@tool
extends RefCounted
## The brushes that shape the land of a PondMapData. Each stroke() does a little (it's called every
## frame while the mouse is down) and returns the squares that changed.

enum Tool { NONE, RAISE, LOWER, FLATTEN, SMOOTH, BUMPS, DIG }

## Metres per second at full strength.
const SPEED := 5.0
## How deep "Dig pond" goes below the water.
const POND_DEPTH := 1.6

static var _noise: FastNoiseLite


## `at`: the brush's middle (x, z). `strength` and `softness`: 0 to 1. `target`: the height above the
## water that Flatten goes to.
static func stroke(data: PondMapData, tool: Tool, at: Vector2, radius: float, strength: float,
		softness: float, target: float, delta: float) -> Rect2i:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.frequency = 0.35
	var half := data.size() / 2.0
	var first := Vector2i(((at - Vector2.ONE * radius + Vector2.ONE * half) / PondMapData.SQUARE).floor()).clampi(0, data.squares)
	var last := Vector2i(((at + Vector2.ONE * radius + Vector2.ONE * half) / PondMapData.SQUARE).ceil()).clampi(0, data.squares)
	var corners := data.corners()
	var before := data.heights
	var after := before.duplicate()
	var step := strength * strength * SPEED * delta
	var blend := 1.0 - exp(-strength * 12.0 * delta)
	for row: int in range(first.y, last.y + 1):
		for col: int in range(first.x, last.x + 1):
			var spot := data.corner(col, row)
			var weight := falloff(spot.distance_to(at), radius, softness)
			if weight <= 0.0:
				continue
			var i := row * corners + col
			var height := before[i]
			match tool:
				Tool.RAISE:
					height += step * weight
				Tool.LOWER:
					height -= step * weight
				Tool.FLATTEN:
					height = lerpf(height, target + data.water_level, blend * weight)
				Tool.SMOOTH:
					height = lerpf(height, _around(before, col, row, corners), blend * weight)
				Tool.BUMPS:
					height += _noise.get_noise_2d(spot.x, spot.y) * step * 1.5 * weight
				Tool.DIG:  # only ever down, and never deeper than a pond
					var bed := data.water_level - POND_DEPTH * smoothstep(0.0, 0.7, weight) + 0.3 * (1.0 - weight)
					height = minf(height, lerpf(height, bed, blend))
			after[i] = clampf(height, PondMapData.LOWEST, PondMapData.HIGHEST)
	data.heights = after
	return Rect2i(first - Vector2i.ONE, last - first + Vector2i.ONE * 2)


## 1 in the middle of the brush, 0 at its edge. Softness 0: the same everywhere.
static func falloff(distance: float, radius: float, softness: float) -> float:
	if distance >= radius:
		return 0.0
	var hard := radius * (1.0 - softness)
	return 1.0 if distance <= hard else smoothstep(0.0, 1.0, (radius - distance) / maxf(radius - hard, 0.001))


static func _around(heights: PackedFloat32Array, col: int, row: int, corners: int) -> float:
	var total := 0.0
	var count := 0
	for r: int in range(maxi(row - 1, 0), mini(row + 1, corners - 1) + 1):
		for c: int in range(maxi(col - 1, 0), mini(col + 1, corners - 1) + 1):
			total += heights[r * corners + c]
			count += 1
	return total / count
