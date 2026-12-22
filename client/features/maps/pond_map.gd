@tool
class_name PondMap
extends Node3D
## A location made in the Pond Maps editor (addons/pond_maps). It builds the ground, the water and
## everything the game expects of a location from `data`, plants and rocks too; the SpawnPoint and the
## things you place (MapObject) are ordinary child nodes. In the editor only what you see is built, and it can change under the
## brush (land_changed, finish_change).
##
## What it builds isn't saved in the scene: it's made again every time.

const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
const DAY_NIGHT_CYCLE := "res://features/environment/day_night_cycle.tscn"
const CAMERA_LAYER_BIT := 2
const WATER_LAYER_BIT := 4
const PLAYER_BLOCKER_LAYER_BIT := 8
## Ground lower than this gets water drawn over it (the waves are a few centimetres high).
const SHORE := 0.2
## The invisible wall along the shore stands where the ground is this high above the water.
const WALL_AT := 0.08
## Ground steeper than this (metres up per metre) turns to rock.
const STEEP := 1.1

@export var map_name := "New map"
## Players can fish along every shore. Off: only from docks and FishingSpots you add yourself.
@export var fish_from_shore := true
@export var data: PondMapData:
	set(value):
		data = value
		if is_node_ready():
			build()

var ground_paint: GroundPaint
var _ground: MeshInstance3D
var _water: MeshInstance3D
var _plants: PlantLayer
var _water_worked_out := 0  # when (ms), so a brush doesn't do it every frame
## The ground mesh's triangles, six points a square, kept to change just the squares under the brush.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()


func _ready() -> void:
	build()


func build() -> void:
	for old: String in ["Ground", "Water", "WaterSurface", "ShoreEdge", "DayNightCycle", "EditorSun", "EditorSky", "Plants"]:
		var node := get_node_or_null(old)
		if node != null and node.owner == null:
			remove_child(node)
			node.queue_free()
	if data == null:
		return
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1 | CAMERA_LAYER_BIT
	_ground = MeshInstance3D.new()
	ground.add_child(_ground)
	add_child(ground)
	_water = MeshInstance3D.new()
	_water.name = "Water"
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water_material := ShaderMaterial.new()
	water_material.shader = WATER_SHADER
	_water.material_override = water_material
	add_child(_water)
	_plants = PlantLayer.new()
	_plants.name = "Plants"
	add_child(_plants)
	refresh_water()
	_points.resize(data.squares * data.squares * 6)
	_normals.resize(_points.size())
	land_changed(Rect2i(0, 0, data.squares, data.squares))
	finish_change()
	_plants.show_plants(data)
	for object: MapObject in objects():
		if object.kind != &"high_pond":
			object.settle()
			object.build()
	if Engine.is_editor_hint():
		set_meta(&"_edit_lock_", true)  # clicking the ground doesn't select (and drag) the whole map
		_add_editor_look()
		return
	_add_collision(ground)
	_add_water_surface()
	var shore := _shore_line()
	_add_walls(shore)
	if fish_from_shore:
		_add_shore_fishing(shore)
	_plants.add_collision(data)
	var cycle: Node3D = (load(DAY_NIGHT_CYCLE) as PackedScene).instantiate()
	cycle.name = "DayNightCycle"
	add_child(cycle)
	var spawn := get_node_or_null("SpawnPoint") as Node3D
	if spawn != null:  # always just above the ground, wherever it was put
		spawn.position.y = maxf(spawn.position.y, data.height_at(spawn.position.x, spawn.position.z) + 0.6)


func height_at(x: float, z: float) -> float:
	return data.height_at(x, z)


# --- For the editor ---------------------------------------------------------------------------

func set_heights(heights: PackedFloat32Array) -> void:
	data.heights = heights
	land_changed(Rect2i(0, 0, data.squares, data.squares))
	finish_change()


func set_water_level(level: float) -> void:
	data.water_level = level
	land_changed(Rect2i(0, 0, data.squares, data.squares))
	finish_change()


## Replaces all plants and rocks.
func set_plants(plants: PackedFloat32Array, kinds: PackedStringArray) -> void:
	data.plants = plants
	data.plant_kinds = kinds
	plants_changed()


func plants_changed() -> void:
	_plants.show_plants(data)


## The high ponds in this map, the one being dug included.
func ponds() -> Array[MapObject]:
	var result: Array[MapObject] = []
	for child: Node in get_children():
		if child is MapObject and child.kind == &"high_pond" and not child.is_queued_for_deletion():
			result.append(child)
	return result


## Fills the high ponds again, after the land or a pond changed.
func refresh_water() -> void:
	_water_worked_out = Time.get_ticks_msec()
	var levels := PackedFloat32Array()
	for pond: MapObject in ponds():
		var filled := HighWater.fill(data, Vector2(pond.position.x, pond.position.z), pond.water_height - data.water_level)
		pond.show_water(data, filled)
		if filled.is_empty():
			continue
		if levels.is_empty():
			levels.resize(data.heights.size())
			levels.fill(PondMapData.NO_POND)
		var corners: PackedByteArray = filled.corners
		for i: int in corners.size():
			if corners[i] == 1:
				levels[i] = maxf(levels[i], float(filled.level))
	data.pond_levels = levels


## A high pond came, went or moved.
func water_changed() -> void:
	if data != null and is_node_ready():
		finish_change()
		plants_changed()


## The things placed in this map.
func objects() -> Array[MapObject]:
	var result: Array[MapObject] = []
	for child: Node in get_children():
		if child is MapObject and not child.is_queued_for_deletion() and not child.has_meta(&"preview"):
			result.append(child)
	return result


## Redraws the ground in these squares, right away (while a brush is moving).
func land_changed(squares: Rect2i) -> void:
	var area := squares.intersection(Rect2i(0, 0, data.squares, data.squares))
	for row: int in range(area.position.y, area.end.y):
		for col: int in range(area.position.x, area.end.x):
			var low := data.corner(col, row)
			var high := low + Vector2.ONE * PondMapData.SQUARE
			var a := Vector3(low.x, data.corner_height(col, row), low.y)
			var b := Vector3(high.x, data.corner_height(col + 1, row), low.y)
			var c := Vector3(high.x, data.corner_height(col + 1, row + 1), high.y)
			var d := Vector3(low.x, data.corner_height(col, row + 1), high.y)
			var at := (row * data.squares + col) * 6
			var first := (c - a).cross(b - a).normalized()
			var second := (d - a).cross(c - a).normalized()
			_points[at] = a
			_points[at + 1] = b
			_points[at + 2] = c
			_points[at + 3] = a
			_points[at + 4] = c
			_points[at + 5] = d
			for i: int in 3:
				_normals[at + i] = first
				_normals[at + 3 + i] = second
	if Time.get_ticks_msec() - _water_worked_out > 120 and not ponds().is_empty():
		refresh_water()
	_ground.mesh = _mesh(_points, _normals)
	_water.mesh = _water_mesh()
	var corner := data.corner(area.position.x, area.position.y)
	_plants.ground_changed(Rect2(corner, Vector2(area.size) * PondMapData.SQUARE).grow(0.1))


## The slower part, once a change is done: what kind of ground lies where.
func finish_change() -> void:
	refresh_water()
	ground_paint = GroundPaint.new(data.size())
	ground_paint.fill(_kind_at)
	_ground.material_override = ground_paint.material()
	if not Engine.is_editor_hint():
		return
	for object: MapObject in objects():  # back on the ground
		object.settle()
		if object.kind in MapObject.FOLLOW_THE_GROUND:
			object.build()
	var spawn := get_node_or_null("SpawnPoint") as Node3D
	if spawn != null:
		spawn.position.y = maxf(data.height_at(spawn.position.x, spawn.position.z), data.water_at(spawn.position.x, spawn.position.z)) + 1.0


func _kind_at(x: float, z: float) -> int:
	var y := data.above_water(x, z)
	if y < -0.2:
		return GroundPaint.Kind.BED
	if y < 0.22:
		return GroundPaint.Kind.SAND
	if data.slope_at(x, z) > STEEP:
		return GroundPaint.Kind.ROCK
	return ground_paint.grass_kind(x, z)


## In the editor: the game's daylight (10 in the morning) instead of Godot's own bright preview, and
## a figure where players start, looking the way they'll look.
func _add_editor_look() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "EditorSun"
	sun.light_color = Color("fff1dc")
	sun.light_energy = 0.108
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("7b9ed2")
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a8bccc")
	environment.ambient_light_energy = 0.9
	var sky := WorldEnvironment.new()
	sky.name = "EditorSky"
	sky.environment = environment
	add_child(sky)
	var spawn := get_node_or_null("SpawnPoint") as Node3D
	if spawn == null or spawn.has_node("StartFigure"):
		return
	var figure := Node3D.new()
	figure.name = "StartFigure"
	spawn.add_child(figure)
	var gold := LowPoly.solid_material(Color("ffd166"))
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.3
	capsule.radial_segments = 8
	capsule.rings = 2
	body.mesh = capsule
	body.material_override = gold
	body.position.y = -0.3
	figure.add_child(body)
	var nose := MeshInstance3D.new()
	nose.mesh = LowPoly.cone(0.22, 0.7, 4)
	nose.material_override = gold
	nose.position = Vector3(0.0, -0.1, -0.65)
	nose.rotation.x = -PI / 2.0
	figure.add_child(nose)
	var label := Label3D.new()
	label.text = "Players start here"
	label.font_size = 48
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 1.0
	figure.add_child(label)


# --- Pieces -----------------------------------------------------------------------------------

static func _mesh(points: PackedVector3Array, normals: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Water over every square with low ground in it.
func _water_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	for row: int in data.squares:
		for col: int in data.squares:
			var lowest := minf(minf(data.corner_height(col, row), data.corner_height(col + 1, row)),
				minf(data.corner_height(col, row + 1), data.corner_height(col + 1, row + 1)))
			if lowest > SHORE:
				continue
			var low := data.corner(col, row)
			var high := low + Vector2.ONE * PondMapData.SQUARE
			var a := Vector3(low.x, 0.0, low.y)
			var b := Vector3(high.x, 0.0, low.y)
			var c := Vector3(high.x, 0.0, high.y)
			var d := Vector3(low.x, 0.0, high.y)
			points.append_array(PackedVector3Array([a, b, c, a, c, d]))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	return _mesh(points, normals)


func _add_collision(ground: StaticBody3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = _ground.mesh.create_trimesh_shape()
	ground.add_child(collision)


## The thin layer bobbers land on. Where the ground is higher, the ground is hit first.
func _add_water_surface() -> void:
	var surface := Area3D.new()
	surface.name = "WaterSurface"
	surface.collision_layer = WATER_LAYER_BIT
	surface.collision_mask = 0
	surface.monitoring = false
	var box := BoxShape3D.new()
	box.size = Vector3(data.size(), 0.1, data.size())
	var collision := CollisionShape3D.new()
	collision.shape = box
	surface.add_child(collision)
	add_child(surface)


## The line where land meets water, as short pieces [from, to, top of the wall], left open where a
## dock or a bridge starts. Under a high bridge the wall stops below it.
func _shore_line() -> Array:
	var docks := objects().filter(func(object: MapObject) -> bool: return object.kind == &"dock")
	var bridges := objects().filter(func(object: MapObject) -> bool: return object.kind in MapParts.CROSSINGS)
	var decks := bridges.map(func(bridge: MapObject) -> PackedVector2Array: return MapParts.walkway(bridge, data))
	var line := []
	for i: int in range(0, _points.size(), 3):
		var square := i / 6
		var pond := data.triangle_pond(square % data.squares, square / data.squares, i % 6 == 0)
		var wall_at := WALL_AT + (0.0 if pond == PondMapData.NO_POND else pond)
		var ends: Array[Vector3] = []
		for side: int in 3:
			var from := _points[i + side]
			var to := _points[i + (side + 1) % 3]
			if (from.y < wall_at) != (to.y < wall_at):
				ends.append(from.lerp(to, (wall_at - from.y) / (to.y - from.y)))
		if ends.size() != 2 or ends[0].is_equal_approx(ends[1]):
			continue
		var pieces := 1 if docks.is_empty() and bridges.is_empty() else maxi(ceili(ends[0].distance_to(ends[1]) / 0.2), 1)
		for n: int in pieces:
			var from := ends[0].lerp(ends[1], float(n) / pieces)
			var to := ends[0].lerp(ends[1], float(n + 1) / pieces)
			var middle := (from + to) / 2.0
			var top := PondMapData.HIGHEST + 10.0
			for b: int in bridges.size():
				top = minf(top, MapParts.deck_over(bridges[b], data, decks[b], middle.x, middle.z) - 0.4)
			if top < from.y + MapParts.WALK_UNDER:
				continue
			if not docks.any(func(dock: MapObject) -> bool: return dock.opens_shore(middle.x, middle.z)):
				line.append([from, to, top])
	return line


## Fishing spots all along the shore, a few metres each.
func _add_shore_fishing(shore: Array) -> void:
	var spots: Array[Vector3] = []
	for piece: Array in shore:
		var at: Vector3 = (piece[0] + piece[1]) / 2.0
		if spots.any(func(other: Vector3) -> bool: return other.distance_squared_to(at) < 7.0):
			continue
		spots.append(at)
		var spot := FishingSpot.new()
		spot.spot_id = StringName("shore_%d" % spots.size())
		spot.name = "FishingSpot_%s" % spot.spot_id
		spot.position = at + Vector3.UP
		var box := BoxShape3D.new()
		box.size = Vector3(4.5, 3.0, 4.5)
		var collision := CollisionShape3D.new()
		collision.shape = box
		spot.add_child(collision)
		add_child(spot)


## Invisible walls that keep the player on land: along every shore, and round the edge of the map. They
## are so high that nobody jumps over one from a cliff.
func _add_walls(shore: Array) -> void:
	var faces := PackedVector3Array()
	for piece: Array in shore:
		_add_wall(faces, piece[0], piece[1], piece[0].y - 1.0, piece[2])
	var half := data.size() / 2.0 - 0.3
	var edge: Array[Vector3] = [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]
	for i: int in 4:
		_add_wall(faces, edge[i], edge[(i + 1) % 4], PondMapData.LOWEST, PondMapData.HIGHEST + 10.0)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var walls := StaticBody3D.new()
	walls.name = "ShoreEdge"
	walls.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	walls.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	walls.add_child(collision)
	add_child(walls)


static func _add_wall(faces: PackedVector3Array, from: Vector3, to: Vector3, bottom: float, top: float) -> void:
	var a := Vector3(from.x, bottom, from.z)
	var b := Vector3(to.x, bottom, to.z)
	var c := Vector3(to.x, top, to.z)
	var d := Vector3(from.x, top, from.z)
	faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
