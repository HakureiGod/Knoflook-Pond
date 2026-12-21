class_name LocationBuilder
extends Node3D
## Shared building blocks for locations made from code: low-poly ground from a height function,
## water, scattered trees/rocks/grass, a dock with invisible shore walls, fishing spots, the fish
## stall and signposts. A location script extends this, overrides height_at() (and optionally
## ground_color()), and calls the pieces it wants from _ready().
##
## Lakes here are round, centred on the origin, with the dock coming in from +Z.

const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const DAY_NIGHT_CYCLE_SCENE: PackedScene = preload("res://features/environment/day_night_cycle.tscn")

## Physics layer 2 ("camera"): only the ground, which the camera stays above (see FollowCamera).
const CAMERA_LAYER_BIT := 2
const WATER_LAYER_BIT := 4
const PLAYER_BLOCKER_LAYER_BIT := 8
const EDGE_HEIGHT := 3.0

## Set these in the location's _ready() before building.
var world_size := 60.0
var grid_cells := 40
var lake_radius := 9.0
var dock_width := 1.6
var dock_length := 5.5
var dock_deck_top := 0.36
var dock_ramp_length := 2.0

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
## What ground lies where (grass, paths, sand...): made in add_ground() from ground_kind(),
## ground_clearings() and ground_paths().
var ground_paint: GroundPaint


## Ground height at a point. Override in each location.
func height_at(_x: float, _z: float) -> float:
	return 0.0


## Colour of one ground triangle (a, b, c are its corners). Override for a different palette.
func ground_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var y: float = (a.y + b.y + c.y) / 3.0
	if y < -0.2:
		return Color("4e5e44")  # lake bed
	if y < 0.22:
		return Color("b99f6a")  # sandy shore
	var center := (a + b + c) / 3.0
	var variation: float = _noise.get_noise_2d(center.x * 3.0, center.z * 3.0) * 0.5 + 0.5
	return Color("4a7f3a").lerp(Color("6b9444"), variation)


## The kind of ground at a point (GroundPaint.Kind). Override for a different land.
func ground_kind(x: float, z: float) -> int:
	var y := height_at(x, z)
	if y < -0.2:
		return GroundPaint.Kind.BED
	if y < 0.22:
		return GroundPaint.Kind.SAND
	return ground_paint.grass_kind(x, z)


## Paths: [[points (Array of Vector2), width], ...] or [points, width, kinds it keeps off],
## drawn as winding dirt paths. Override.
func ground_paths() -> Array:
	return []


## Trampled patches of short grass: [[center (Vector2), radius], ...]. Override.
func ground_clearings() -> Array:
	return []


## True on a path or within `margin` metres of one: scattered trees, rocks and grass stay off.
func on_path(spot: Vector2, margin := 0.6) -> bool:
	return ground_paint != null and ground_paint.on_path(spot, margin)


## A ring of points round the lake's middle at `radius`, from `from_degrees` to `to_degrees`
## (0 = the dock, +Z; going towards +X), for lakeside trails. `wobble` metres in and out.
func ring_points(radius: float, from_degrees: float, to_degrees: float, step_degrees := 18.0, wobble := 0.4) -> Array:
	var points: Array = []
	var steps := maxi(ceili(absf(to_degrees - from_degrees) / step_degrees), 1)
	for i: int in steps + 1:
		var angle := deg_to_rad(lerpf(from_degrees, to_degrees, float(i) / steps))
		var r := radius + wobble * sin(angle * 3.0 + 1.3)
		points.append(Vector2(sin(angle), cos(angle)) * r)
	return points


## Builds ground_paint from ground_kind(), the clearings and the paths.
func paint_ground() -> void:
	ground_paint = GroundPaint.new(world_size)
	ground_paint.fill(ground_kind)
	for clearing: Array in ground_clearings():
		ground_paint.add_clearing(clearing[0], clearing[1])
	for path: Array in ground_paths():
		ground_paint.add_path(path[0], path[1], path[2] if path.size() > 2 else [])


# --- Pieces ---------------------------------------------------------------------------------

func add_environment() -> void:
	var cycle: DayNightCycle = DAY_NIGHT_CYCLE_SCENE.instantiate()
	cycle.name = "DayNightCycle"
	add_child(cycle)


func add_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell: float = world_size / grid_cells
	var half: float = world_size / 2.0
	for gz: int in grid_cells:
		for gx: int in grid_cells:
			var x0: float = -half + gx * cell
			var z0: float = -half + gz * cell
			var a := ground_point(x0, z0)
			var b := ground_point(x0 + cell, z0)
			var c := ground_point(x0 + cell, z0 + cell)
			var d := ground_point(x0, z0 + cell)
			LowPoly.add_flat_triangle(st, a, b, c, ground_color(a, b, c))
			LowPoly.add_flat_triangle(st, a, c, d, ground_color(a, c, d))
	var mesh := st.commit()
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1 | CAMERA_LAYER_BIT
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	paint_ground()
	visual.material_override = ground_paint.material()
	ground.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	ground.add_child(collision)
	add_child(ground)


## The water plane plus the thin area bobbers land on (ground above water level is hit first).
func add_water(deep := Color(0.05, 0.18, 0.24), shallow := Color(0.14, 0.40, 0.42)) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(lake_radius * 2.4, lake_radius * 2.4)
	plane.subdivide_width = 20
	plane.subdivide_depth = 20
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("deep_color", deep)
	material.set_shader_parameter("shallow_color", shallow)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	var surface := Area3D.new()
	surface.name = "WaterSurface"
	surface.collision_layer = WATER_LAYER_BIT
	surface.collision_mask = 0
	surface.monitoring = false
	var shape := CylinderShape3D.new()
	shape.radius = lake_radius + 1.5
	shape.height = 0.1
	var collision := CollisionShape3D.new()
	collision.shape = shape
	surface.add_child(collision)
	add_child(surface)


## A wooden dock from the +Z shore out over the water, with a ramp up from the sand.
func add_dock() -> void:
	var wood := LowPoly.planks_material(Color("8a6240"))
	var shore_z: float = lake_radius + 1.5
	var dock := StaticBody3D.new()
	dock.name = "Dock"
	dock.add_to_group(&"wood")  # footsteps sound like wood
	add_child(dock)
	var deck := BoxMesh.new()
	deck.size = Vector3(dock_width, 0.12, dock_length)
	var deck_center := Vector3(0.0, dock_deck_top - 0.06, shore_z - dock_length / 2.0)
	add_visual(dock, deck, wood, deck_center)
	var deck_shape := BoxShape3D.new()
	deck_shape.size = deck.size
	add_shape(dock, deck_shape, deck_center)
	for z: float in [shore_z - 1.5, shore_z - dock_length / 2.0, shore_z - dock_length + 0.3]:
		for x: float in [-dock_width / 2.0 + 0.1, dock_width / 2.0 - 0.1]:
			add_visual(dock, LowPoly.cylinder(0.08, 0.08, 2.4, 5), wood, Vector3(x, -0.8, z))
	var ramp_low := Vector3(0.0, height_at(0.0, shore_z + dock_ramp_length) - 0.02, shore_z + dock_ramp_length)
	var ramp_high := Vector3(0.0, dock_deck_top, shore_z)
	var ramp_vector := ramp_high - ramp_low
	var ramp := BoxMesh.new()
	ramp.size = Vector3(dock_width, 0.1, ramp_vector.length())
	var ramp_center := (ramp_low + ramp_high) / 2.0 + Vector3(0.0, -0.05, 0.0)
	var ramp_visual := add_visual(dock, ramp, wood, ramp_center)
	ramp_visual.rotation.x = atan2(ramp_vector.y, -ramp_vector.z)
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = ramp.size
	var ramp_collision := CollisionShape3D.new()
	ramp_collision.shape = ramp_shape
	ramp_collision.position = ramp_center
	ramp_collision.rotation.x = ramp_visual.rotation.x
	dock.add_child(ramp_collision)


## Invisible walls just inside the shoreline (gap for the dock) and railings along the dock.
## `gap_degrees` leaves a gap of `gap_width` metres at that angle (0 = the dock side), e.g. where
## a stream flows in (negative: no gap).
func add_shore_edge(segments := 96, gap_degrees := -1.0, gap_width := 0.0) -> void:
	var edge := StaticBody3D.new()
	edge.name = "ShoreEdge"
	edge.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	edge.collision_mask = 0
	add_child(edge)
	var radius: float = lake_radius + 0.6
	var segment_length: float = TAU * radius / segments * 1.05
	for i: int in segments:
		var angle: float = (i + 0.5) * TAU / segments
		var spot := Vector3(sin(angle) * radius, EDGE_HEIGHT / 2.0, cos(angle) * radius)
		if absf(spot.x) < dock_width / 2.0 + 0.1 and spot.z > 0.0:
			continue
		if gap_degrees >= 0.0:
			var gap_center := Vector3(sin(deg_to_rad(gap_degrees)), 0.0, cos(deg_to_rad(gap_degrees))) * radius
			if Vector2(spot.x - gap_center.x, spot.z - gap_center.z).length() < gap_width / 2.0:
				continue
		var shape := BoxShape3D.new()
		shape.size = Vector3(segment_length, EDGE_HEIGHT, 0.2)
		var wall := CollisionShape3D.new()
		wall.shape = shape
		wall.position = spot
		wall.rotation.y = angle
		edge.add_child(wall)
	var shore_z: float = lake_radius + 1.5
	var dock_end: float = shore_z - dock_length
	var rail_start: float = radius * cos(asin(dock_width / radius)) + 0.6
	var rail_length: float = rail_start - dock_end
	for side: float in [-1.0, 1.0]:
		var rail := BoxShape3D.new()
		rail.size = Vector3(0.2, EDGE_HEIGHT, rail_length)
		add_shape(edge, rail, Vector3(side * (dock_width / 2.0 + 0.1), dock_deck_top + EDGE_HEIGHT / 2.0,
			dock_end + rail_length / 2.0))
	var end_wall := BoxShape3D.new()
	end_wall.size = Vector3(dock_width + 0.4, EDGE_HEIGHT, 0.2)
	add_shape(edge, end_wall, Vector3(0.0, dock_deck_top + EDGE_HEIGHT / 2.0, dock_end - 0.1))


## A fishing spot at the end of the dock plus spots along the shore at the given angles
## (degrees; 0 = the dock side).
func add_fishing_spots(shore_angles: Array) -> void:
	var dock_end_z: float = lake_radius + 1.5 - dock_length
	add_fishing_spot(&"dock_end", Vector3(0.0, dock_deck_top + 1.0, dock_end_z + 1.2), Vector3(2.4, 2.0, 2.4), 0.0)
	var shore_radius: float = lake_radius + 1.6
	for entry: Array in shore_angles:
		var angle := deg_to_rad(entry[1])
		var center := Vector3(sin(angle) * shore_radius, 0.0, cos(angle) * shore_radius)
		center.y = height_at(center.x, center.z) + 1.0
		add_fishing_spot(entry[0], center, Vector3(5.0, 2.5, 3.0), angle)


func add_fishing_spot(id: StringName, center: Vector3, size: Vector3, yaw: float) -> void:
	var spot := FishingSpot.new()
	spot.name = "FishingSpot_%s" % id
	spot.spot_id = id
	spot.position = center
	spot.rotation.y = yaw
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	spot.add_child(collision)
	add_child(spot)


## The fish stall at an angle around the lake, its counter facing the water.
func add_market_stall(angle_degrees: float, distance: float) -> void:
	var angle := deg_to_rad(angle_degrees)
	var spot := Vector2(sin(angle), cos(angle)) * distance
	var stall := MarketStall.new()
	stall.name = "MarketStall"
	stall.position = Vector3(spot.x, height_at(spot.x, spot.y) - 0.05, spot.y)
	stall.rotation.y = angle
	add_child(stall)


## A signpost to another location, at (x, z), its sign facing `facing` (a direction on the ground).
## A seat (log or bench) on the ground at (x, z), the sitter facing `facing` (a flat direction).
func add_seat(kind: Seat.Kind, x: float, z: float, facing: Vector2) -> void:
	var seat := Seat.new()
	seat.name = "Seat_%d" % get_children().filter(func(n: Node) -> bool: return n is Seat).size()
	seat.kind = kind
	seat.position = Vector3(x, height_at(x, z), z)
	seat.rotation.y = atan2(-facing.x, -facing.y)
	add_child(seat)


## Two places to sit at the end of the dock, legs over the water.
func add_dock_edge_seats() -> void:
	var dock_end: float = lake_radius + 1.5 - dock_length
	for x: float in [-0.42, 0.42]:
		var seat := Seat.new()
		seat.name = "DockEdge_%s" % ("left" if x < 0.0 else "right")
		seat.kind = Seat.Kind.EDGE
		seat.position = Vector3(x, dock_deck_top, dock_end + 0.35)
		add_child(seat)


## A pile of flat stones for skipping at `angle_degrees` around the lake (0 = the dock side, +Z),
## `distance` from the middle, facing the middle.
func add_stone_pile(angle_degrees: float, distance: float) -> void:
	var angle := deg_to_rad(angle_degrees)
	var spot := Vector2(sin(angle), cos(angle)) * distance
	var pile := StonePile.new()
	pile.name = "StonePile_%d" % int(angle_degrees)
	pile.position = Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
	pile.rotation.y = atan2(spot.x, spot.y)
	add_child(pile)


func add_signpost(destination_id: StringName, x: float, z: float, facing: Vector2) -> void:
	var post := Signpost.new()
	post.name = "Signpost_%s" % destination_id
	post.destination_id = destination_id
	post.position = Vector3(x, height_at(x, z) - 0.05, z)
	post.rotation.y = atan2(-facing.x, -facing.y)  # the sign's front (-Z) looks along `facing`
	add_child(post)


# --- Helpers --------------------------------------------------------------------------------

func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## True if (x, z) is on the dock, its ramp, or the path leading to it.
func near_dock_path(spot: Vector2, path_length := 7.0) -> bool:
	return absf(spot.x) < 2.5 and spot.y > lake_radius - dock_length - 0.5 \
		and spot.y < lake_radius + path_length + dock_ramp_length


func add_visual(parent: Node3D, mesh: Mesh, material: Material, position: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = position
	parent.add_child(visual)
	return visual


func add_shape(body: StaticBody3D, shape: Shape3D, position: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = position
	body.add_child(collision)


func cylinder_shape(radius: float, height: float) -> CylinderShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	return shape
