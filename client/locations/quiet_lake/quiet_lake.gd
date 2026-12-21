extends LocationBuilder
## Quiet Lake: a bigger, calmer lake than the Forest Pond (unlocks at level 5).
##
## A small island with a lone pine, a dock from the south shore, reed beds and lily pads, birches
## mixed with pines, a fish stall, and a signpost back to the Forest Pond. Built from code with
## LocationBuilder; the arrival point is the SpawnPoint in quiet_lake.tscn.

const LAKE_RADIUS := 15.0
const ISLAND_CENTER := Vector2(-3.5, -4.5)
const ISLAND_RADIUS := 3.4
const PINE_COUNT := 70
const BIRCH_COUNT := 60
const ROCK_COUNT := 36
const GRASS_COUNT := 1600
const REED_CLUSTERS := 26
const LILY_PADS := 40
const STALL_ANGLE_DEGREES := 32.0
## Piles of flat stones for skipping (angles around the lake, 0 = the dock side).
const STONE_PILE_ANGLES: Array[float] = [120.0, 280.0]


func _ready() -> void:
	world_size = 76.0
	grid_cells = 50
	lake_radius = LAKE_RADIUS
	dock_length = 6.5
	_rng.seed = 11
	_noise.seed = 11
	_noise.frequency = 0.045
	add_environment()
	add_ground()
	add_water(Color(0.04, 0.16, 0.26), Color(0.12, 0.36, 0.44))
	_add_island_pine()
	_add_trees()
	_add_rocks()
	_add_grass()
	_add_reeds()
	_add_lily_pads()
	add_dock()
	add_shore_edge(120)
	add_market_stall(STALL_ANGLE_DEGREES, LAKE_RADIUS + 2.9)
	add_signpost(&"forest_pond", -2.2, LAKE_RADIUS + 5.0, Vector2(1.0, 0.3).normalized())
	add_signpost(&"mountain_lake", 2.4, LAKE_RADIUS + 5.4, Vector2(-1.0, 0.3).normalized())
	add_dock_edge_seats()
	for spot: Vector2 in [Vector2(4.6, 18.2), Vector2(6.4, 17.2)]:  # two logs on the shore, facing the lake
		add_seat(Seat.Kind.LOG, spot.x, spot.y, -spot.normalized())
	for angle_degrees: float in STONE_PILE_ANGLES:  # stones for skipping, clear of the island
		add_stone_pile(angle_degrees, LAKE_RADIUS + 1.2)
	add_fishing_spots([[&"east_shore", 80.0], [&"north_shore", 175.0], [&"west_shore", 255.0],
		[&"southwest_shore", 305.0]])


## A lakeside trail all the way round; the path from the spawn down to the dock; past each
## signpost and off towards the Forest Pond (west) and Mountain Lake (east).
func ground_paths() -> Array:
	var trail := ring_points(LAKE_RADIUS + 2.1, 0.0, 360.0, 15.0, 0.45)
	return [
		[trail, 1.3],
		[[Vector2(1.6, 37.5), Vector2(2.6, 31.0), Vector2(1.4, 25.0), Vector2(0.6, 21.0), Vector2(0.0, LAKE_RADIUS + 3.4)], 1.7],
		[[Vector2(0.4, 21.6), Vector2(-2.6, 21.0), Vector2(-7.5, 22.4), Vector2(-14.0, 25.6), Vector2(-22.0, 29.5),
			Vector2(-30.0, 32.5), Vector2(-38.0, 34.0)], 1.2],
		[[Vector2(0.9, 22.0), Vector2(3.4, 21.6), Vector2(8.5, 23.4), Vector2(15.0, 27.0), Vector2(23.0, 30.5),
			Vector2(31.0, 33.0), Vector2(38.0, 34.0)], 1.2],
	]


func ground_clearings() -> Array:
	var stall_angle := deg_to_rad(STALL_ANGLE_DEGREES)
	return [
		[Vector2(1.5, 21.0), 2.6],  # the spawn
		[Vector2(sin(stall_angle), cos(stall_angle)) * (LAKE_RADIUS + 2.1), 2.2],
		[Vector2(5.5, 17.7), 2.0],  # the logs
	]


## Gentle hills with a wide bowl for the lake and a bump for the island.
func height_at(x: float, z: float) -> float:
	var height: float = 0.4 + _noise.get_noise_2d(x, z) * 0.7
	var bowl_radius: float = LAKE_RADIUS + 2.0
	var distance: float = Vector2(x, z).length()
	if distance < bowl_radius:
		var t: float = 1.0 - distance / bowl_radius
		height = lerpf(height, -1.8, smoothstep(0.0, 0.5, t))
	var island_distance: float = Vector2(x, z).distance_to(ISLAND_CENTER)
	if island_distance < ISLAND_RADIUS:
		var rise: float = smoothstep(0.0, 1.0, (ISLAND_RADIUS - island_distance) / (ISLAND_RADIUS * 0.6))
		height = maxf(height, lerpf(-1.8, 0.5, rise))
	return height


func _add_island_pine() -> void:
	var y: float = height_at(ISLAND_CENTER.x, ISLAND_CENTER.y)
	var tree := StaticBody3D.new()
	tree.name = "IslandPine"
	tree.position = Vector3(ISLAND_CENTER.x, y, ISLAND_CENTER.y)
	add_child(tree)
	add_visual(tree, LowPoly.flat_shaded(LowPoly.cylinder(0.14, 0.22, 1.6, 5)), LowPoly.bark_material(Color("71413b")), Vector3(0, 0.8, 0))
	add_visual(tree, LowPoly.flat_shaded(LowPoly.cone(1.5, 3.6, 6)), LowPoly.leaves_material(Color("2d7a5d")), Vector3(0, 3.2, 0))
	add_shape(tree, cylinder_shape(0.25, 3.0), Vector3(0, 1.5, 0))


## Pines (cones) and birches (white trunks with round, light crowns) around the lake.
func _add_trees() -> void:
	var pine_trunks := LowPoly.multimesh(LowPoly.cylinder(0.12, 0.18, 1.2, 5), PINE_COUNT, LowPoly.BARK)
	var pine_crowns := LowPoly.multimesh(LowPoly.cone(1.1, 2.6, 6), PINE_COUNT, LowPoly.LEAVES)
	var birch_crown_mesh := SphereMesh.new()
	birch_crown_mesh.radius = 1.0
	birch_crown_mesh.height = 1.7
	birch_crown_mesh.radial_segments = 6
	birch_crown_mesh.rings = 3
	var birch_trunks := LowPoly.multimesh(LowPoly.cylinder(0.08, 0.12, 2.4, 5), BIRCH_COUNT, LowPoly.BARK)
	var birch_crowns := LowPoly.multimesh(birch_crown_mesh, BIRCH_COUNT, LowPoly.LEAVES)
	for node: MultiMeshInstance3D in [pine_trunks, pine_crowns, birch_trunks, birch_crowns]:
		add_child(node)
	var bodies := StaticBody3D.new()
	bodies.name = "TreeCollision"
	add_child(bodies)

	var half: float = world_size / 2.0 - 2.0
	var pines := 0
	var birches := 0
	while pines < PINE_COUNT or birches < BIRCH_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		if spot.length() < LAKE_RADIUS + 4.0 or near_dock_path(spot, 9.0) or _near_stall(spot) or on_path(spot, 1.4):
			continue
		var ground_y: float = height_at(spot.x, spot.y)
		var size: float = _rng.randf_range(0.8, 1.4)
		var crown_height: float
		var make_birch: bool = birches < BIRCH_COUNT and (pines >= PINE_COUNT or _rng.randf() < 0.5)
		if make_birch:
			var trunk := Transform3D(Basis().scaled(Vector3.ONE * size), Vector3(spot.x, ground_y + 1.2 * size, spot.y))
			birch_trunks.multimesh.set_instance_transform(birches, trunk)
			birch_trunks.multimesh.set_instance_color(birches, Color("e8e4da").lerp(Color("cfc9bb"), _rng.randf()))
			crown_height = ground_y + 2.9 * size
			var crown := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(spot.x, crown_height, spot.y))
			birch_crowns.multimesh.set_instance_transform(birches, crown)
			birch_crowns.multimesh.set_instance_color(birches, Color("4f9c76").lerp(Color("5daf8d"), _rng.randf()))
			birches += 1
		elif pines < PINE_COUNT:
			var trunk := Transform3D(Basis().scaled(Vector3.ONE * size), Vector3(spot.x, ground_y + 0.6 * size, spot.y))
			pine_trunks.multimesh.set_instance_transform(pines, trunk)
			pine_trunks.multimesh.set_instance_color(pines, Color("7e4a47"))
			crown_height = ground_y + 2.4 * size
			var crown := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(spot.x, crown_height, spot.y))
			pine_crowns.multimesh.set_instance_transform(pines, crown)
			pine_crowns.multimesh.set_instance_color(pines, [Color("328464"), Color("2d7a5d"), Color("2a6f55")][pines % 3])
			pines += 1
		else:
			continue
		add_shape(bodies, cylinder_shape(0.2 * size, 2.0 * size), Vector3(spot.x, ground_y + size, spot.y))


func _add_rocks() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.5
	rock_mesh.height = 0.7
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	var rocks := LowPoly.multimesh(rock_mesh, ROCK_COUNT, LowPoly.STONE)
	rocks.name = "Rocks"
	add_child(rocks)
	var bodies := StaticBody3D.new()
	bodies.name = "RockCollision"
	add_child(bodies)
	var placed := 0
	while placed < ROCK_COUNT:
		var angle: float = _rng.randf() * TAU
		var distance: float = LAKE_RADIUS + _rng.randf_range(-0.6, 0.9) if placed % 2 == 0 \
			else _rng.randf_range(LAKE_RADIUS + 4.0, world_size / 2.0 - 2.0)
		var spot := Vector2(cos(angle), sin(angle)) * distance
		if near_dock_path(spot, 9.0) or _near_stall(spot) or on_path(spot, 0.6):
			continue
		var size: float = _rng.randf_range(0.5, 1.4)
		var position := Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.75, size))
		rocks.multimesh.set_instance_transform(placed, Transform3D(basis, position))
		var grey: float = _rng.randf_range(0.5, 0.66)
		rocks.multimesh.set_instance_color(placed, Color(grey, grey * 1.02, grey * 1.06))
		var shape := SphereShape3D.new()
		shape.radius = 0.4 * size
		add_shape(bodies, shape, position)
		placed += 1


func _add_grass() -> void:
	var grass := LowPoly.multimesh(LowPoly.cone(0.09, 0.4, 3), GRASS_COUNT)
	grass.name = "Grass"
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	var half: float = world_size / 2.0 - 1.0
	var placed := 0
	while placed < GRASS_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var ground_y: float = height_at(spot.x, spot.y)
		if ground_y < 0.15 or on_path(spot, 0.0) or ground_paint.kind_at(spot.x, spot.y) == GroundPaint.Kind.SAND:
			continue
		var size: float = _rng.randf_range(0.7, 1.4)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		grass.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 0.2 * size, spot.y)))
		grass.multimesh.set_instance_color(placed, Color("2c7656").lerp(Color("4f9c76"), _rng.randf()))
		placed += 1


## Clusters of tall reeds standing in the shallow water near the shore.
func _add_reeds() -> void:
	var per_cluster := 9
	var reeds := LowPoly.multimesh(LowPoly.cylinder(0.015, 0.03, 1.2, 3), REED_CLUSTERS * per_cluster)
	reeds.name = "Reeds"
	reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reeds)
	var index := 0
	var clusters := 0
	while clusters < REED_CLUSTERS:
		var angle: float = _rng.randf() * TAU
		var center := Vector2(sin(angle), cos(angle)) * (LAKE_RADIUS - _rng.randf_range(0.4, 1.6))
		if near_dock_path(center, 0.0) or absf(center.x) < 4.0 and center.y > 0.0:
			continue  # keep the water in front of the dock open
		for i: int in per_cluster:
			var offset := Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))
			var height: float = _rng.randf_range(0.8, 1.4)
			var tilt := Basis(Vector3(offset.y, 0, -offset.x).normalized(), _rng.randf_range(0.0, 0.15))
			reeds.multimesh.set_instance_transform(index, Transform3D(tilt.scaled(Vector3(1, height, 1)),
				Vector3(center.x + offset.x, 0.5 * height * 1.2 - 0.25, center.y + offset.y)))
			reeds.multimesh.set_instance_color(index, Color("7d8f3e").lerp(Color("a89a55"), _rng.randf()))
			index += 1
		clusters += 1


## Flat lily pads floating on the water (decoration only; bobbers pass through).
func _add_lily_pads() -> void:
	var pads := LowPoly.multimesh(LowPoly.cylinder(0.35, 0.35, 0.02, 7), LILY_PADS)
	pads.name = "LilyPads"
	pads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pads)
	var placed := 0
	while placed < LILY_PADS:
		var angle: float = _rng.randf() * TAU
		var spot := Vector2(sin(angle), cos(angle)) * _rng.randf_range(LAKE_RADIUS * 0.45, LAKE_RADIUS - 1.2)
		if spot.distance_to(ISLAND_CENTER) < ISLAND_RADIUS + 0.5 or absf(spot.x) < 3.0 and spot.y > 0.0:
			continue
		var size: float = _rng.randf_range(0.6, 1.3)
		pads.multimesh.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, 1, size)),
			Vector3(spot.x, 0.07, spot.y)))
		pads.multimesh.set_instance_color(placed, Color("4f8a3c").lerp(Color("78a845"), _rng.randf()))
		placed += 1


func _near_stall(spot: Vector2) -> bool:
	for pile_degrees: float in STONE_PILE_ANGLES:  # and the stone piles
		var pile_angle := deg_to_rad(pile_degrees)
		if spot.distance_to(Vector2(sin(pile_angle), cos(pile_angle)) * (LAKE_RADIUS + 1.2)) < 1.8:
			return true
	var angle := deg_to_rad(STALL_ANGLE_DEGREES)
	return spot.distance_to(Vector2(sin(angle), cos(angle)) * (LAKE_RADIUS + 2.9)) < 3.5
