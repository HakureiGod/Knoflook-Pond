@tool
class_name HighWater
extends RefCounted
## Works out where a pond above the normal water level lies: it fills the hollow it's put in, up to
## its level, and never higher than where it would run over the edge.

## Ground up to this much above the water still counts as the pond (its wet edge; see PondMap.WALL_AT).
const EDGE := 0.08
## A pond stays at least this far below the lowest point of its bank.
const SPARE := 0.1
## Lower than this it would run into the normal water's waves.
const LOWEST_LEVEL := 0.2


## The pond at `spot` (x, z). `wanted`: its level above the normal water. Returns {"level": float,
## "corners": PackedByteArray (1 = under it or at its edge, per ground corner)}, or {} if there's no
## hollow there.
static func fill(data: PondMapData, spot: Vector2, wanted: float) -> Dictionary:
	var seed_corner := lowest_corner(data, spot)
	var level := minf(wanted, spill_level(data, seed_corner) - EDGE - SPARE)
	if data.heights[seed_corner] - data.water_level >= level or level < LOWEST_LEVEL:
		return {}
	var corners := PackedByteArray()
	corners.resize(data.heights.size())
	corners[seed_corner] = 1
	var limit := level + EDGE + data.water_level
	var to_do := PackedInt32Array([seed_corner])
	while not to_do.is_empty():
		var at := to_do[-1]
		to_do.remove_at(to_do.size() - 1)
		for next: int in _neighbours(data, at):
			if corners[next] == 0 and data.heights[next] < limit:
				corners[next] = 1
				to_do.append(next)
	return {"level": level, "corners": corners}


## The lowest ground corner close to a spot: where water put down there would gather.
static func lowest_corner(data: PondMapData, spot: Vector2) -> int:
	var middle := Vector2i(((spot + Vector2.ONE * data.size() / 2.0) / PondMapData.SQUARE).round())
	var best := -1
	for row: int in range(middle.y - 1, middle.y + 2):
		for col: int in range(middle.x - 1, middle.x + 2):
			var i := clampi(row, 0, data.squares) * data.corners() + clampi(col, 0, data.squares)
			if best < 0 or data.heights[i] < data.heights[best]:
				best = i
	return best


## How high water can rise from this corner before it runs off the map: the lowest pass on any way out.
static func spill_level(data: PondMapData, from: int) -> float:
	# Always goes on from the lowest shore reached so far; heights are sorted into 5 cm steps.
	const STEP := 0.05
	var steps := int((PondMapData.HIGHEST - PondMapData.LOWEST) / STEP) + 2
	var waiting: Array = []
	waiting.resize(steps)
	var seen := PackedByteArray()
	seen.resize(data.heights.size())
	seen[from] = 1
	var bucket := clampi(int((data.heights[from] - PondMapData.LOWEST) / STEP), 0, steps - 1)
	waiting[bucket] = [from]
	var highest := data.heights[from]
	while bucket < steps:
		var list: Variant = waiting[bucket]
		if list == null or (list as Array).is_empty():
			bucket += 1
			continue
		var at: int = (list as Array).pop_back()
		highest = maxf(highest, data.heights[at])
		var col := at % data.corners()
		var row := at / data.corners()
		# Off the map, or over a bank into the normal water.
		if col == 0 or row == 0 or col == data.squares or row == data.squares \
				or (data.heights[at] < data.water_level and highest - data.water_level > PondMap.SHORE):
			return highest - data.water_level
		for next: int in _neighbours(data, at):
			if seen[next] == 0:
				seen[next] = 1
				# Lower ground behind a pass fills at once: it never goes back to a lower step.
				var into := clampi(int((data.heights[next] - PondMapData.LOWEST) / STEP), bucket, steps - 1)
				if waiting[into] == null:
					waiting[into] = []
				(waiting[into] as Array).append(next)
	return PondMapData.HIGHEST


## The corners joined to this one by an edge of the ground's triangles.
static func _neighbours(data: PondMapData, at: int) -> PackedInt32Array:
	var corners := data.corners()
	var col := at % corners
	var row := at / corners
	var result := PackedInt32Array()
	if col > 0:
		result.append(at - 1)
	if col < corners - 1:
		result.append(at + 1)
	if row > 0:
		result.append(at - corners)
	if row < corners - 1:
		result.append(at + corners)
	if col > 0 and row > 0:
		result.append(at - corners - 1)
	if col < corners - 1 and row < corners - 1:
		result.append(at + corners + 1)
	return result


## The water of a filled pond as triangles, seen from `middle`.
static func surface(data: PondMapData, corners: PackedByteArray, level: float, middle: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var wide := data.corners()
	for row: int in data.squares:
		for col: int in data.squares:
			var at := row * wide + col
			if corners[at] + corners[at + 1] + corners[at + wide] + corners[at + wide + 1] == 0:
				continue
			var low := data.corner(col, row)
			var a := Vector3(low.x, data.corner_height(col, row), low.y)
			var b := Vector3(low.x + PondMapData.SQUARE, data.corner_height(col + 1, row), low.y)
			var c := Vector3(low.x + PondMapData.SQUARE, data.corner_height(col + 1, row + 1), low.y + PondMapData.SQUARE)
			var d := Vector3(low.x, data.corner_height(col, row + 1), low.y + PondMapData.SQUARE)
			if corners[at] + corners[at + 1] + corners[at + wide + 1] > 0:
				result.append_array(surface_of(a, b, c, level))
			if corners[at] + corners[at + wide] + corners[at + wide + 1] > 0:
				result.append_array(surface_of(a, c, d, level))
	for i: int in result.size():
		result[i] -= middle
	return result


## The part of a ground triangle that lies under the water, as triangles at the water's height.
static func surface_of(a: Vector3, b: Vector3, c: Vector3, level: float) -> PackedVector3Array:
	var limit := level + EDGE
	var shape: Array[Vector3] = []
	var points := [a, b, c]
	for i: int in 3:
		var from: Vector3 = points[i]
		var to: Vector3 = points[(i + 1) % 3]
		if from.y < limit:
			shape.append(Vector3(from.x, level, from.z))
		if (from.y < limit) != (to.y < limit):
			var cut := from.lerp(to, (limit - from.y) / (to.y - from.y))
			shape.append(Vector3(cut.x, level, cut.z))
	var result := PackedVector3Array()
	for i: int in range(1, shape.size() - 1):
		result.append_array(PackedVector3Array([shape[0], shape[i], shape[i + 1]]))
	return result


## The height of the water's surface at a spot in the running game (the topmost), or `fallback`.
static func surface_at(world: World3D, x: float, z: float, fallback: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -10.0, z), PondMap.WATER_LAYER_BIT)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := world.direct_space_state.intersect_ray(query)
	return fallback if hit.is_empty() else float(hit.position.y)
