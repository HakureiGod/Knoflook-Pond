@tool
class_name MapParts
extends RefCounted
## The bigger parts of a Pond Maps map: bridges, stepping stones, stairs, walls and buildings. Built by
## MapObject. Bridges and stairs start at their object and run along its front (-Z); walls lie along
## its X, with the object in the middle.

const CROSSINGS: Array[StringName] = [&"bridge", &"stone_bridge", &"stepping_stones"]
const STAIRS: Array[StringName] = [&"stairs", &"stone_steps"]
const BLOCKER_LAYER := 8
## How far a bridge stays above the water.
const CLEARANCE := 0.5
## Metres down per metre along. Less than 45 degrees, so players can walk it.
const STAIR_SLOPE := 0.7
const RISER := 0.2
const LONGEST_STAIRS := 40.0
## Below a bridge this high you can walk, so the shore's wall goes on underneath it.
const WALK_UNDER := 2.2

const WOOD := Color("8a6240")
const LIGHT_WOOD := Color("a87c52")
const GREY := Color("85858c")
const DARK_GREY := Color("74747a")


## Collects boxes and other shapes into one mesh per material, and their solid shapes into one body.
class Pile:
	var root: Node3D
	var body := StaticBody3D.new()
	var _tools: Dictionary = {}

	func _init(under: Node3D, is_wood: bool) -> void:
		root = under
		body.name = "Solid"
		if is_wood:
			body.add_to_group(&"wood")  # footsteps sound like wood
		root.add_child(body)

	func shape(mesh: Mesh, at: Transform3D, material: Material) -> void:
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
		(_tools[material] as SurfaceTool).append_from(LowPoly.flat_shaded(mesh) if mesh is PrimitiveMesh else mesh, 0, at)

	func box(size: Vector3, at: Vector3, material: Material, solid := true, turn := Vector3.ZERO) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		var place := Transform3D(Basis.from_euler(turn), at)
		shape(mesh, place, material)
		if solid:
			solid_box(size, place)

	## A box from one point to another; `from` and `to` are the middle of its top.
	func beam(from: Vector3, to: Vector3, wide: float, thick: float, material: Material) -> void:
		var way := to - from
		var turn := Basis.looking_at(way.normalized(), Vector3.UP) if way.normalized().abs() != Vector3.UP else Basis()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(wide, thick, way.length() + 0.02)
		shape(mesh, Transform3D(turn, (from + to) / 2.0 - turn.y * thick / 2.0), material)

	func solid_box(size: Vector3, at: Transform3D, on: CollisionObject3D = null) -> void:
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		var collision := CollisionShape3D.new()
		collision.shape = box_shape
		collision.transform = at
		(on if on != null else body).add_child(collision)

	func finish() -> void:
		for material: Material in _tools:
			var visual := MeshInstance3D.new()
			visual.mesh = (_tools[material] as SurfaceTool).commit()
			visual.material_override = material
			root.add_child(visual)


## Builds one of these under `root`. False if `object` is something else.
static func build(object: MapObject, root: Node3D) -> bool:
	var land := object.map()
	var data := land.data if land != null else null
	if object.kind in CROSSINGS:
		_build_crossing(object, root, data)
		return true
	if object.kind in STAIRS:
		_build_stairs(object, root, data)
		return true
	var pile := Pile.new(root, false)
	match object.kind:
		&"stone_wall": _stone_wall(object, pile, data)
		&"gate": _gate(object, pile)
		&"stone_arch": _stone_arch(pile)
		&"cabin": _cabin(pile)
		&"tent": _tent(pile)
		&"well": _well(pile)
		&"crate": _crate(pile)
		&"barrel": _barrel(pile)
		&"wood_pile": _wood_pile(pile)
		&"rowing_boat": _rowing_boat(pile)
		_:
			root.remove_child(pile.body)
			pile.body.free()
			return false
	pile.finish()
	if "size" in object.info().get("settings", []):
		for child: Node in root.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).scale = Vector3.ONE * object.size
		for collision: Node in pile.body.get_children():  # bodies can't be scaled, their shapes can
			var solid := collision as CollisionShape3D
			solid.position *= object.size
			(solid.shape as BoxShape3D).size *= object.size
	return true


# --- Bridges and stepping stones --------------------------------------------------------------

## The top of a bridge: [metres along, height in the map] from its start to its end.
static func walkway(object: MapObject, data: PondMapData) -> PackedVector2Array:
	var result := PackedVector2Array()
	var pieces := maxi(ceili(object.length / 0.75), 2)
	var ground := PackedFloat32Array()
	var needed := PackedFloat32Array()
	for i: int in pieces + 1:
		var spot := object.transform * Vector3(0, 0, -object.length * i / pieces)
		ground.append(data.height_at(spot.x, spot.z) + 0.03)
		needed.append(maxf(ground[i] + 0.05, data.water_at(spot.x, spot.z) + CLEARANCE) if data.is_wet(spot.x, spot.z) else ground[i] + 0.05)
	if object.kind == &"stepping_stones":
		for i: int in pieces + 1:
			var spot := object.transform * Vector3(0, 0, -object.length * i / pieces)
			result.append(Vector2(object.length * i / pieces, maxf(ground[i], data.water_at(spot.x, spot.z) + 0.18)))
		return result
	var from := maxf(ground[0], needed[0] - 0.05)
	var to := maxf(ground[-1], needed[-1] - 0.05)
	var arch := minf(object.length * (0.05 if object.kind == &"bridge" else 0.09), 1.2)
	for i: int in range(1, pieces):
		var t := float(i) / pieces
		arch = maxf(arch, minf((needed[i] - lerpf(from, to, t)) / (4.0 * t * (1.0 - t)), object.length * 0.17))
	for i: int in pieces + 1:
		var t := float(i) / pieces
		result.append(Vector2(object.length * t, lerpf(from, to, t) + arch * 4.0 * t * (1.0 - t)))
	return result


## The height of a bridge's top over a spot, or INF if the spot isn't under it.
static func deck_over(object: MapObject, data: PondMapData, line: PackedVector2Array, x: float, z: float) -> float:
	var spot := object.transform.affine_inverse() * Vector3(x, 0.0, z)
	if absf(spot.x) > object.width / 2.0 + 0.05 or -spot.z < 0.0 or -spot.z > object.length:
		return INF
	var at := -spot.z / object.length * (line.size() - 1)
	var i := mini(int(at), line.size() - 2)
	return lerpf(line[i].y, line[i + 1].y, at - i)


static func _build_crossing(object: MapObject, root: Node3D, data: PondMapData) -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(object.length / 2.0, 0.4), Vector2(object.length, 0.0)])
	if data != null:
		line = walkway(object, data)
		for i: int in line.size():
			line[i].y -= object.position.y
	var stone := object.kind == &"stone_bridge"
	var pile := Pile.new(root, object.kind == &"bridge")
	var wide := object.width
	var points: Array[Vector3] = []
	for spot: Vector2 in line:
		points.append(Vector3(0.0, spot.y, -spot.x))
	if object.kind == &"stepping_stones":
		var material := LowPoly.stone_material(GREY)
		var gap := 0.95
		var stones := maxi(roundi(object.length / gap), 2)
		for i: int in stones + 1:
			var at := float(i) / stones * (points.size() - 1)
			var n := mini(int(at), points.size() - 2)
			var spot := points[n].lerp(points[n + 1], at - n)
			var turn := Basis(Vector3.UP, i * 1.9)
			var side := (0.12 if i % 2 == 0 else -0.12) * wide
			pile.shape(LowPoly.cylinder(minf(0.42, wide * 0.4), minf(0.5, wide * 0.45), 0.7, 7), Transform3D(turn, spot + Vector3(side, -0.35, 0.0)), material)
	else:
		var material := LowPoly.stone_material(GREY) if stone else LowPoly.planks_material(WOOD)
		var dark := LowPoly.stone_material(DARK_GREY) if stone else LowPoly.wood_material(WOOD.darkened(0.12))
		for i: int in points.size() - 1:
			pile.beam(points[i], points[i + 1], wide, 0.4 if stone else 0.12, material)
			for side: float in [-1.0, 1.0]:
				var out := Vector3(side * (wide / 2.0 - (0.1 if stone else 0.05)), 0.0, 0.0)
				if stone:
					pile.beam(points[i] + out + Vector3.UP * 0.55, points[i + 1] + out + Vector3.UP * 0.55, 0.22, 0.56, dark)
				else:
					pile.beam(points[i] + out + Vector3.UP * 0.92, points[i + 1] + out + Vector3.UP * 0.92, 0.08, 0.08, dark)
					pile.beam(points[i] + out + Vector3.UP * 0.5, points[i + 1] + out + Vector3.UP * 0.5, 0.06, 0.06, dark)
		var posts := maxi(roundi(object.length / 1.5), 1)
		for i: int in posts + 1:
			var at := float(i) / posts * (points.size() - 1)
			var n := mini(int(at), points.size() - 2)
			var spot := points[n].lerp(points[n + 1], at - n)
			var bottom := -0.1  # some stand on the ground below
			if data != null and i > 0 and i < posts and i % 2 == 0:
				var under := object.transform * spot
				bottom = minf(data.height_at(under.x, under.z) - 0.3 - object.position.y - spot.y, -0.1)
			for side: float in [-1.0, 1.0]:
				var out := side * (wide / 2.0 - (0.15 if stone else 0.05))
				var top := 0.72 if stone else 1.0
				var thick := 0.32 if stone else 0.12
				pile.box(Vector3(thick, top - bottom, thick), spot + Vector3(out, (top + bottom) / 2.0, 0.0), dark, false)
	pile.finish()
	_add_floor(pile.body, points, wide)
	if Engine.is_editor_hint() or data == null:
		return
	_add_rails(object, root, data, points)


## The smooth surface you walk on.
static func _add_floor(body: StaticBody3D, points: Array[Vector3], wide: float) -> void:
	var faces := PackedVector3Array()
	var out := Vector3(wide / 2.0, 0.0, 0.0)
	for i: int in points.size() - 1:
		var a := points[i] - out
		var b := points[i] + out
		var c := points[i + 1] + out
		var d := points[i + 1] - out
		faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)


## Invisible walls along both sides, a bit past the ends where the water reaches further, and across an
## end that lies in the water. And a place to fish, if there's water under it.
static func _add_rails(object: MapObject, root: Node3D, data: PondMapData, points: Array[Vector3]) -> void:
	var rails := StaticBody3D.new()
	rails.name = "Rails"
	rails.collision_layer = BLOCKER_LAYER
	rails.collision_mask = 0
	root.add_child(rails)
	var wet := false
	for i: int in points.size():
		var spot := object.transform * points[i]
		wet = wet or data.is_wet(spot.x, spot.z)
	for side: float in [-1.0, 1.0]:
		var x := side * (object.width / 2.0 + 0.1)
		var line := points.duplicate()
		line[0].z -= 0.15
		line[-1].z += 0.15
		for end: int in [0, -1]:  # as far as there's water beside it
			var away := 1.0 if end == 0 else -1.0
			for i: int in range(20, 0, -1):
				var beside := object.transform * Vector3(x, 0.0, points[end].z + away * i * 0.1)
				if data.above_water(beside.x, beside.z) < PondMap.WALL_AT + 0.02:
					line[end].z = points[end].z + away * (i * 0.1 + 0.3)
					break
		for i: int in line.size() - 1:
			_rail(rails, Vector3(x, 0, 0) + line[i], Vector3(x, 0, 0) + line[i + 1])
	for end: int in [0, -1]:
		var spot := object.transform * points[end]
		if data.above_water(spot.x, spot.z) < PondMap.WALL_AT:
			var out := Vector3(object.width / 2.0 + 0.1, 0.0, 0.0)
			_rail(rails, points[end] - out, points[end] + out)
	if not wet:
		return
	var low := INF
	var high := -INF
	for point: Vector3 in points:
		low = minf(low, point.y)
		high = maxf(high, point.y)
	var fishing := FishingSpot.new()
	fishing.spot_id = StringName("bridge_%d_%d" % [roundi(object.position.x), roundi(object.position.z)])
	fishing.name = "FishingSpot_%s" % fishing.spot_id
	fishing.position = Vector3(0.0, (low + high) / 2.0 + 1.0, -object.length / 2.0)
	root.add_child(fishing)
	var box := BoxShape3D.new()
	box.size = Vector3(object.width + 0.4, high - low + 2.4, object.length)
	var area := CollisionShape3D.new()
	area.shape = box
	fishing.add_child(area)


static func _rail(rails: StaticBody3D, from: Vector3, to: Vector3) -> void:
	var along := Vector2(to.x - from.x, to.z - from.z)
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 3.2 + absf(to.y - from.y), along.length() + 0.05)
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.position = (from + to) / 2.0 + Vector3.UP * 1.3
	collision.rotation.y = atan2(along.x, along.y)
	rails.add_child(collision)


## The shortest way over the water near a spot, from bank to bank: [start, end] (x, z), or [] if
## there's none.
static func crossing(data: PondMapData, spot: Vector2, longest := 38.0) -> Array:
	var best: Array = []
	var shortest := longest
	var in_water := data.above_water(spot.x, spot.y) < 0.25
	var toward := data.water_direction(spot) if not in_water else Vector2.ZERO
	if not in_water and toward == Vector2.ZERO:
		return []
	for i: int in 24:
		var way := Vector2.from_angle(TAU * i / 24.0)
		if in_water:
			var back := _bank(data, spot, -way, longest)
			var ahead := _bank(data, spot, way, longest)
			if back == Vector2.INF or ahead == Vector2.INF or back.distance_to(ahead) >= shortest:
				continue
			best = [back, ahead]
		else:
			way = toward.rotated((i - 11.5) * 0.07)
			var water := spot
			while water.distance_to(spot) < 12.0 and data.above_water(water.x, water.y) >= 0.25:
				water += way * 0.25
			if data.above_water(water.x, water.y) >= 0.25:
				continue
			var ahead := _bank(data, water, way, longest)
			var start := water - way * 0.9
			if ahead == Vector2.INF or start.distance_to(ahead) >= shortest:
				continue
			best = [start, ahead]
		shortest = (best[0] as Vector2).distance_to(best[1])
	return best


## The first dry spot from the water, and a step further.
static func _bank(data: PondMapData, from: Vector2, way: Vector2, longest: float) -> Vector2:
	var half := data.size() / 2.0 - 1.0
	var gone := 0.0
	while gone < longest:
		gone += 0.25
		var at := from + way * gone
		if absf(at.x) > half or absf(at.y) > half:
			return Vector2.INF
		if data.above_water(at.x, at.y) >= 0.25:
			return at + way * 0.9
	return Vector2.INF


## A bridge's end put on level ground: not on the crumbling edge of a cliff, but up to 1.5 m further out.
static func firm_end(data: PondMapData, end: Vector2, out: Vector2) -> Vector2:
	var top := -INF
	for i: int in 7:
		var at := end + out * 0.25 * i
		top = maxf(top, data.height_at(at.x, at.y))
	if top - data.height_at(end.x, end.y) < 0.12:
		return end
	for i: int in 7:
		var at := end + out * 0.25 * i
		if data.height_at(at.x, at.y) > top - 0.06:
			return at
	return end


# --- Stairs -----------------------------------------------------------------------------------

## The line down of stairs that start here: [metres along, height in the map]. Flat until the ground
## drops, then down until they meet it. Empty: there's nothing to climb.
static func stair_line(object: MapObject, data: PondMapData) -> PackedVector2Array:
	var top := data.height_at(object.position.x, object.position.z) + 0.03
	var lip := 0.0
	while _ground(object, data, lip + 0.1) > top - 0.15:
		lip += 0.1
		if lip > 5.0:
			return PackedVector2Array()
	var along := lip + 0.4
	while along < LONGEST_STAIRS:
		var y := top - (along - lip) * STAIR_SLOPE
		if _ground(object, data, along) >= y - 0.03:
			break
		along += 0.1
	if (along - lip) * STAIR_SLOPE < 0.4:
		return PackedVector2Array()
	return PackedVector2Array([Vector2(0.0, top), Vector2(lip, top), Vector2(along, top - (along - lip) * STAIR_SLOPE)])


static func _ground(object: MapObject, data: PondMapData, along: float) -> float:
	var spot := object.transform * Vector3(0.0, 0.0, -along)
	return data.height_at(spot.x, spot.z)


static func _build_stairs(object: MapObject, root: Node3D, data: PondMapData) -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(0.3, 0.0), Vector2(2.3, -1.4)])
	if data != null:
		line = stair_line(object, data)
		if line.is_empty():
			if Engine.is_editor_hint():
				root.add_child(MapObject.note("Stairs go at the edge of a cliff"))
			return
		for i: int in 3:
			line[i].y -= object.position.y
	var wood := object.kind == &"stairs"
	var pile := Pile.new(root, wood)
	var material := LowPoly.planks_material(LIGHT_WOOD) if wood else LowPoly.stone_material(GREY)
	var steps := maxi(roundi((line[1].y - line[2].y) / RISER), 1)
	var tread := (line[2].x - line[1].x) / steps
	var drop := (line[1].y - line[2].y) / steps
	for i: int in steps + 1:
		var y := line[1].y - drop * i
		var middle := line[1].x + tread * (i - 0.5)
		var deep := tread
		if i == 0:
			middle = line[1].x / 2.0
			deep = maxf(line[1].x, 0.1)
		var under := y - 1.4
		if data != null:
			under = minf(_ground(object, data, middle + deep / 2.0), _ground(object, data, middle - deep / 2.0)) - 0.3 - object.position.y
		var tall := maxf(y - under, 0.15)
		pile.box(Vector3(object.width, tall, deep + 0.02), Vector3(0.0, y - tall / 2.0, -middle), material, false)
		# Solid from the side; you walk on the slope over it.
		pile.solid_box(Vector3(object.width, maxf(tall - drop, 0.05), deep), Transform3D(Basis(), Vector3(0.0, y - drop - maxf(tall - drop, 0.05) / 2.0, -middle)))
	pile.finish()
	var points: Array[Vector3] = []
	for spot: Vector2 in line:
		points.append(Vector3(0.0, spot.y, -spot.x))
	_add_floor(pile.body, points, object.width)


## How far bridges, stairs and walls reach from their object.
static func reach(object: MapObject) -> float:
	if object.kind in STAIRS and object.map() != null and object.map().data != null:
		var line := stair_line(object, object.map().data)
		return line[2].x if not line.is_empty() else 1.0
	return object.length


## Where stairs put down here start, and which way they go down: [spot, way]. Works from the top and
## from the foot of a cliff.
static func stairs_start(data: PondMapData, spot: Vector2) -> Array:
	var here := data.height_at(spot.x, spot.y)
	var up := 0.0
	var down := 0.0
	var up_way := Vector2.DOWN
	var down_way := Vector2.DOWN
	for i: int in 32:
		var way := Vector2.from_angle(TAU * i / 32.0)
		var total := 0.0
		for d: float in [1.0, 1.75, 2.5, 3.25, 4.0]:
			total += data.height_at(spot.x + way.x * d, spot.y + way.y * d) - here
		if total > up:
			up = total
			up_way = way
		if total < down:
			down = total
			down_way = way
	if up <= -down:
		return [spot, down_way]
	var top := here
	for i: int in 24:
		var at := spot + up_way * 0.25 * i
		top = maxf(top, data.height_at(at.x, at.y))
	for i: int in 24:
		var at := spot + up_way * 0.25 * i
		if data.height_at(at.x, at.y) > top - 0.12:
			return [at + up_way * 0.2, -up_way]
	return [spot, -up_way]


# --- Walls and buildings ----------------------------------------------------------------------

static func _stone_wall(object: MapObject, pile: Pile, data: PondMapData) -> void:
	var material := LowPoly.stone_material(GREY)
	var dark := LowPoly.stone_material(DARK_GREY)
	var steps := maxi(roundi(object.length / 1.5), 1)
	var deep := object.length / steps
	for i: int in steps:
		var x := -object.length / 2.0 + deep * (i + 0.5)
		var low := 0.0
		var high := 0.0
		if data != null:
			var a := object.transform * Vector3(x - deep / 2.0, 0.0, 0.0)
			var b := object.transform * Vector3(x + deep / 2.0, 0.0, 0.0)
			low = minf(data.height_at(a.x, a.z), data.height_at(b.x, b.z)) - object.position.y
			high = maxf(data.height_at(a.x, a.z), data.height_at(b.x, b.z)) - object.position.y
		var top := (low + high) / 2.0 + 0.8 + 0.06 * (i % 2)
		pile.box(Vector3(deep + 0.02, top - low + 0.3, 0.42), Vector3(x, (top + low - 0.3) / 2.0, 0.0), material)
		pile.box(Vector3(deep + 0.04, 0.12, 0.54), Vector3(x, top + 0.06, 0.0), dark)


static func _gate(object: MapObject, pile: Pile) -> void:
	var wood := LowPoly.wood_material(WOOD)
	var light := LowPoly.wood_material(LIGHT_WOOD)
	var half := object.width / 2.0
	for side: float in [-1.0, 1.0]:
		pile.box(Vector3(0.2, 2.6, 0.2), Vector3(side * (half + 0.1), 1.2, 0.0), wood)
		pile.box(Vector3(0.12, 0.12, 0.7), Vector3(side * (half + 0.1), 2.3, 0.0), wood, false)
	pile.box(Vector3(object.width + 0.9, 0.2, 0.24), Vector3(0.0, 2.55, 0.0), wood)
	pile.box(Vector3(object.width * 0.6, 0.4, 0.08), Vector3(0.0, 2.2, 0.0), light, false)


static func _stone_arch(pile: Pile) -> void:
	var stone := LowPoly.stone_material(GREY)
	var dark := LowPoly.stone_material(DARK_GREY)
	for side: float in [-1.0, 1.0]:
		pile.box(Vector3(0.75, 2.9, 0.75), Vector3(side * 1.4, 1.25, 0.0), stone)
		pile.box(Vector3(0.95, 0.35, 0.95), Vector3(side * 1.4, 0.1, 0.0), dark)
		pile.box(Vector3(0.7, 0.5, 0.65), Vector3(side * 0.85, 2.75, 0.0), stone, true, Vector3(0, 0, -side * 0.5))
	pile.box(Vector3(1.4, 0.5, 0.7), Vector3(0.0, 3.05, 0.0), stone)
	pile.box(Vector3(0.45, 0.62, 0.8), Vector3(0.0, 3.08, 0.0), dark)
	pile.box(Vector3(0.6, 0.45, 0.5), Vector3(2.2, 0.15, 0.5), stone, true, Vector3(0.2, 0.6, 0.15))  # a fallen piece


static func _cabin(pile: Pile) -> void:
	var logs := LowPoly.planks_material(Color("9a6c48"))
	var dark := LowPoly.wood_material(Color("6b4a32"))
	var roof := LowPoly.planks_material(Color("7a3f3a"))
	var glass := LowPoly.glow_material(Color("ffd98a"))
	pile.box(Vector3(4.2, 0.6, 3.6), Vector3(0.0, 0.0, 0.0), LowPoly.stone_material(DARK_GREY))
	pile.box(Vector3(4.0, 2.4, 3.4), Vector3(0.0, 1.5, 0.0), logs)
	for x: float in [-2.0, 2.0]:
		for z: float in [-1.7, 1.7]:
			pile.box(Vector3(0.24, 2.4, 0.24), Vector3(x, 1.5, z), dark, false)
	var gable := PrismMesh.new()  # the wall under the roof
	gable.size = Vector3(3.4, 1.5, 4.0)
	pile.shape(gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.0, 3.45, 0.0)), logs)
	pile.solid_box(Vector3(4.0, 1.0, 2.0), Transform3D(Basis(), Vector3(0.0, 3.2, 0.0)))
	var tilt := atan2(1.5, 1.7)
	for side: float in [-1.0, 1.0]:
		pile.box(Vector3(4.8, 0.14, 2.65), Vector3(0.0, 3.42, side * 1.02), roof, true, Vector3(side * tilt, 0.0, 0.0))
	pile.box(Vector3(0.95, 1.75, 0.1), Vector3(-0.8, 1.17, -1.73), dark, false)
	pile.box(Vector3(0.09, 0.09, 0.1), Vector3(-0.48, 1.15, -1.82), glass, false)
	pile.box(Vector3(0.9, 0.35, 0.6), Vector3(-0.8, 0.1, -2.05), LowPoly.stone_material(GREY))
	for window: Vector3 in [Vector3(1.0, 1.65, -1.72), Vector3(1.0, 1.65, 1.72)]:
		pile.box(Vector3(0.95, 0.85, 0.08), window, dark, false)
		pile.box(Vector3(0.75, 0.65, 0.12), window, glass, false)
		pile.box(Vector3(0.06, 0.65, 0.15), window, dark, false)
	pile.box(Vector3(0.6, 1.9, 0.6), Vector3(1.3, 4.0, 0.7), LowPoly.stone_material(GREY))


static func _tent(pile: Pile) -> void:
	var cloth := PrismMesh.new()
	cloth.size = Vector3(2.4, 1.6, 2.8)
	pile.shape(cloth, Transform3D(Basis(), Vector3(0.0, 0.78, 0.0)), LowPoly.solid_material(Color("d28a3c")))
	var opening := PrismMesh.new()
	opening.size = Vector3(1.1, 1.2, 0.04)
	pile.shape(opening, Transform3D(Basis(), Vector3(0.0, 0.58, -1.41)), LowPoly.solid_material(Color("4a3226")))
	var wood := LowPoly.wood_material(WOOD)
	for z: float in [-1.45, 1.45]:
		pile.box(Vector3(0.07, 1.75, 0.07), Vector3(0.0, 0.85, z), wood, false)
	pile.solid_box(Vector3(2.0, 0.6, 2.7), Transform3D(Basis(), Vector3(0.0, 0.3, 0.0)))
	pile.solid_box(Vector3(1.0, 0.9, 2.7), Transform3D(Basis(), Vector3(0.0, 0.95, 0.0)))


static func _well(pile: Pile) -> void:
	var stone := LowPoly.stone_material(GREY)
	var wood := LowPoly.wood_material(WOOD)
	pile.shape(LowPoly.cylinder(0.8, 0.85, 0.85, 8), Transform3D(Basis(), Vector3(0.0, 0.38, 0.0)), stone)
	pile.shape(LowPoly.cylinder(0.62, 0.62, 0.04, 8), Transform3D(Basis(), Vector3(0.0, 0.81, 0.0)), LowPoly.solid_material(Color("1d4a5c")))
	pile.solid_box(Vector3(1.5, 0.9, 1.5), Transform3D(Basis(), Vector3(0.0, 0.4, 0.0)))
	for x: float in [-0.75, 0.75]:
		pile.box(Vector3(0.12, 2.1, 0.12), Vector3(x, 1.0, 0.0), wood)
	pile.box(Vector3(1.6, 0.1, 0.1), Vector3(0.0, 1.55, 0.0), wood, false)
	pile.box(Vector3(0.26, 0.3, 0.26), Vector3(0.0, 1.15, 0.0), LowPoly.wood_material(LIGHT_WOOD), false)
	for side: float in [-1.0, 1.0]:
		pile.box(Vector3(2.0, 0.08, 0.85), Vector3(0.0, 2.2, side * 0.33), LowPoly.planks_material(Color("7a3f3a")), false, Vector3(side * 0.6, 0.0, 0.0))


static func _crate(pile: Pile) -> void:
	pile.box(Vector3.ONE * 0.76, Vector3(0.0, 0.38, 0.0), LowPoly.planks_material(LIGHT_WOOD))
	var dark := LowPoly.wood_material(WOOD)
	for y: float in [0.05, 0.71]:
		pile.box(Vector3(0.84, 0.1, 0.84), Vector3(0.0, y, 0.0), dark, false)


static func _barrel(pile: Pile) -> void:
	var wood := LowPoly.planks_material(LIGHT_WOOD)
	pile.shape(LowPoly.cylinder(0.38, 0.3, 0.45, 8), Transform3D(Basis(), Vector3(0.0, 0.22, 0.0)), wood)
	pile.shape(LowPoly.cylinder(0.3, 0.38, 0.45, 8), Transform3D(Basis(), Vector3(0.0, 0.67, 0.0)), wood)
	for y: float in [0.2, 0.7]:
		pile.shape(LowPoly.cylinder(0.38, 0.38, 0.07, 8), Transform3D(Basis(), Vector3(0.0, y, 0.0)), LowPoly.solid_material(Color("4d4f58")))
	pile.solid_box(Vector3(0.64, 0.9, 0.64), Transform3D(Basis(), Vector3(0.0, 0.45, 0.0)))


static func _wood_pile(pile: Pile) -> void:
	var bark := LowPoly.bark_material(Color("8e5252"))
	var cut := LowPoly.solid_material(Color("d9b98a"))
	for row: int in 3:
		for i: int in 4 - row:
			var at := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3((i - (3 - row) / 2.0) * 0.36, 0.17 + row * 0.31, 0.0))
			pile.shape(LowPoly.cylinder(0.18, 0.18, 1.3, 6), at, bark)
			pile.shape(LowPoly.cylinder(0.14, 0.14, 1.33, 6), at, cut)
	pile.solid_box(Vector3(1.4, 0.95, 1.3), Transform3D(Basis(), Vector3(0.0, 0.45, 0.0)))


## Floats with its bow along the front.
static func _rowing_boat(pile: Pile) -> void:
	var outline: Array[Vector2] = [Vector2(0.0, -1.7), Vector2(0.5, -0.9), Vector2(0.62, 0.1), Vector2(0.48, 1.3), Vector2(-0.48, 1.3), Vector2(-0.62, 0.1), Vector2(-0.5, -0.9)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var top_a := Vector3(a.x, 0.42, a.y)
		var top_b := Vector3(b.x, 0.42, b.y)
		var low_a := Vector3(a.x * 0.7, -0.15, a.y * 0.85)
		var low_b := Vector3(b.x * 0.7, -0.15, b.y * 0.85)
		var in_a := Vector3(a.x * 0.84, 0.42, a.y * 0.9)
		var in_b := Vector3(b.x * 0.84, 0.42, b.y * 0.9)
		var floor_a := Vector3(a.x * 0.66, 0.1, a.y * 0.8)
		var floor_b := Vector3(b.x * 0.66, 0.1, b.y * 0.8)
		for quad: Array in [[top_a, top_b, low_b, low_a], [in_a, in_b, top_b, top_a], [floor_a, floor_b, in_b, in_a]]:
			for n: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(quad[n])
		for point: Vector3 in [Vector3(0, 0.1, 0), floor_a, floor_b]:
			st.add_vertex(point)
	st.generate_normals()
	var hull := st.commit()
	pile.shape(hull, Transform3D(), LowPoly.planks_material(Color("9c4a3c")))
	var wood := LowPoly.wood_material(LIGHT_WOOD)
	for z: float in [-0.5, 0.6]:
		pile.box(Vector3(1.0, 0.06, 0.26), Vector3(0.0, 0.3, z), wood, false)
	for side: float in [-1.0, 1.0]:
		pile.box(Vector3(0.05, 0.05, 1.9), Vector3(side * 0.28, 0.46, 0.1), wood, false, Vector3(0.0, side * 0.1, 0.0))
	pile.solid_box(Vector3(1.1, 0.7, 2.8), Transform3D(Basis(), Vector3(0.0, 0.1, 0.0)))
