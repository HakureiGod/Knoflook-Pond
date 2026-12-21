extends LocationBuilder
## Mountain Lake and Stream: a cold, clear lake in a high valley (unlocks at level 10).
##
## Rocky slopes that turn to grey rock and snow, big snowy peaks in the distance, and a stream that
## comes down the valley from a little waterfall at the foot of a cliff and runs into the lake from
## the north (-Z). A wooden footbridge crosses the stream. Around the lake: a dock from the south
## shore, the fish stall, stone piles, logs, pines and boulders, and a signpost back to Quiet Lake.
## Built from code with LocationBuilder; the arrival point is the SpawnPoint in mountain_lake.tscn.

const LAKE_RADIUS := 13.0
## The stream's middle line, from the lake to the waterfall (x, z). Its water is at y = 0 like the
## lake: the valley floor along it is carved down so the stream stays level and calm.
const STREAM: Array[Vector2] = [Vector2(0.0, -12.0), Vector2(1.6, -18.5), Vector2(-0.8, -25.0),
	Vector2(1.4, -31.0), Vector2(0.6, -35.0)]
const STREAM_HALF_WIDTH := 1.3
## Where the footbridge crosses (a point on the stream line, between its 2nd and 3rd points).
const BRIDGE_T := 0.5
const BRIDGE_WIDTH := 1.5
const VALLEY_FLOOR := 0.35
const PINE_COUNT := 90
const ROCK_COUNT := 60
const GRASS_COUNT := 1300
const PEAK_COUNT := 11
const STALL_ANGLE_DEGREES := 38.0
const STONE_PILE_ANGLES: Array[float] = [100.0, 262.0]
const SNOW_LINE := 7.0
const ROCK_LINE := 4.2

var _ridge := FastNoiseLite.new()


func _ready() -> void:
	world_size = 84.0
	grid_cells = 70
	lake_radius = LAKE_RADIUS
	dock_length = 6.0
	_rng.seed = 23
	_noise.seed = 23
	_noise.frequency = 0.05
	_ridge.seed = 7
	_ridge.frequency = 0.03
	add_environment()
	add_ground()
	add_water(Color(0.03, 0.12, 0.24), Color(0.15, 0.38, 0.5))
	_add_stream()
	_add_waterfall()
	_add_bridge()
	_add_peaks()
	_add_trees()
	_add_rocks()
	_add_grass()
	add_dock()
	add_shore_edge(110, 180.0, STREAM_HALF_WIDTH * 2.0 + 0.4)
	_add_world_edge()
	add_market_stall(STALL_ANGLE_DEGREES, LAKE_RADIUS + 2.9)
	add_signpost(&"quiet_lake", -2.2, LAKE_RADIUS + 5.0, Vector2(1.0, 0.3).normalized())
	add_signpost(&"coast_pier", 2.4, LAKE_RADIUS + 5.4, Vector2(-1.0, 0.3).normalized())
	add_dock_edge_seats()
	for spot: Vector2 in [Vector2(5.8, 16.4), Vector2(7.5, 15.0)]:  # two logs on the shore, facing the lake
		add_seat(Seat.Kind.LOG, spot.x, spot.y, -spot.normalized())
	for angle_degrees: float in STONE_PILE_ANGLES:
		add_stone_pile(angle_degrees, LAKE_RADIUS + 1.2)
	add_fishing_spots([[&"east_shore", 75.0], [&"northeast_shore", 128.0], [&"northwest_shore", 232.0],
		[&"west_shore", 292.0]])


## A bowl for the lake, a carved valley for the stream, and mountains rising towards the edges.
func height_at(x: float, z: float) -> float:
	var spot := Vector2(x, z)
	var distance: float = spot.length()
	var height: float = 0.5 + _noise.get_noise_2d(x, z) * 0.8
	# Mountains: rising from about 22 m out, steepest at the edge of the world.
	var rise: float = clampf((distance - 22.0) / 20.0, 0.0, 1.0)
	height += pow(rise, 1.5) * (12.0 + _ridge.get_noise_2d(x, z) * 6.0)
	# The stream valley: flat and low along the stream, up to the cliff at its end.
	var to_stream: float = stream_distance(spot)
	if z < -LAKE_RADIUS + 2.0 and z > STREAM[STREAM.size() - 1].y - 0.5:
		var valley: float = 1.0 - smoothstep(3.0, 8.0, to_stream)
		height = lerpf(height, VALLEY_FLOOR + _noise.get_noise_2d(x, z) * 0.15, valley)
		if to_stream < STREAM_HALF_WIDTH + 0.6:
			var bank: float = smoothstep(STREAM_HALF_WIDTH + 0.6, STREAM_HALF_WIDTH - 0.3, to_stream)
			height = lerpf(height, -0.7, bank)
	# The lake bowl.
	var bowl_radius: float = LAKE_RADIUS + 2.0
	if distance < bowl_radius:
		var t: float = 1.0 - distance / bowl_radius
		height = lerpf(height, -2.2, smoothstep(0.0, 0.5, t))
	return height


## How far (x, z) is from the stream's middle line.
func stream_distance(spot: Vector2) -> float:
	var best := INF
	for i: int in STREAM.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(spot, STREAM[i], STREAM[i + 1]).distance_to(spot))
	return best


## The ground: lake and stream bed, a gravel (rock) shore, alpine grass with short-grass patches,
## grey rock on steep or high ground, snow on top.
func ground_kind(x: float, z: float) -> int:
	var y := height_at(x, z)
	if y < -0.25 or stream_distance(Vector2(x, z)) < STREAM_HALF_WIDTH:
		return GroundPaint.Kind.BED
	if y < 0.25:
		return GroundPaint.Kind.ROCK
	var variation: float = _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5
	var slope := Vector2(height_at(x + 0.5, z) - height_at(x - 0.5, z), height_at(x, z + 0.5) - height_at(x, z - 0.5)).length()
	if y > SNOW_LINE + variation * 1.5:
		return GroundPaint.Kind.SNOW
	if y > ROCK_LINE + variation or slope > 0.75:
		return GroundPaint.Kind.ROCK
	return ground_paint.grass_kind(x, z)


## Paths: round the lake (the stream cuts it at the north), from the spawn down to the dock, up
## to the bridge, and past the signposts off towards Quiet Lake (west) and the coast (east).
func ground_paths() -> Array:
	var bridge := _bridge_center()
	return [
		[ring_points(LAKE_RADIUS + 2.1, 0.0, 360.0, 15.0, 0.45), 1.3],
		[[Vector2(1.6, 41.0), Vector2(2.6, 34.0), Vector2(1.4, 27.0), Vector2(0.6, 22.0), Vector2(0.0, LAKE_RADIUS + 3.4)], 1.7],
		[[Vector2(-4.0, -(LAKE_RADIUS + 1.8)), bridge + Vector2(-2.6, 1.5), bridge + Vector2(-1.0, 0.3), bridge], 1.2],
		[[bridge, bridge + Vector2(1.2, -0.6), bridge + Vector2(3.5, -2.5), bridge + Vector2(5.0, -6.0)], 1.1],
		[[Vector2(0.4, 19.6), Vector2(-2.6, 19.0), Vector2(-8.0, 20.6), Vector2(-15.0, 24.0), Vector2(-24.0, 28.5),
			Vector2(-33.0, 32.0), Vector2(-42.0, 34.0)], 1.2],
		[[Vector2(0.9, 20.0), Vector2(3.4, 19.6), Vector2(9.0, 21.5), Vector2(16.0, 25.0), Vector2(25.0, 29.0),
			Vector2(34.0, 32.0), Vector2(42.0, 34.0)], 1.2],
	]


func ground_clearings() -> Array:
	var stall_angle := deg_to_rad(STALL_ANGLE_DEGREES)
	return [[Vector2(1.5, 22.0), 2.6], [Vector2(sin(stall_angle), cos(stall_angle)) * (LAKE_RADIUS + 2.1), 2.2]]


## Lake bed, gravel shore, alpine grass, grey rock on steep or high ground, snow on top.
func ground_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var y: float = (a.y + b.y + c.y) / 3.0
	var center := (a + b + c) / 3.0
	var variation: float = _noise.get_noise_2d(center.x * 3.0, center.z * 3.0) * 0.5 + 0.5
	if y < -0.25:
		return Color("3e4a4e")
	if y < 0.25:
		return Color("8d8577").lerp(Color("a39a88"), variation)
	var normal := (b - a).cross(c - a).normalized()
	var steep: bool = absf(normal.y) < 0.8
	if y > SNOW_LINE + variation * 1.5:
		return Color("e9eef2").lerp(Color("f7f9fb"), variation)
	if y > ROCK_LINE + variation or steep:
		return Color("6f7378").lerp(Color("8a8f95"), variation)
	return Color("4d7346").lerp(Color("6e8b4f"), variation)


## The stream's water: one water strip per stretch, and the surface bobbers can land on.
func _add_stream() -> void:
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("deep_color", Color(0.06, 0.2, 0.3))
	material.set_shader_parameter("shallow_color", Color(0.2, 0.45, 0.52))
	var surface := Area3D.new()
	surface.name = "StreamSurface"
	surface.collision_layer = WATER_LAYER_BIT
	surface.collision_mask = 0
	surface.monitoring = false
	add_child(surface)
	var banks := StaticBody3D.new()
	banks.name = "StreamBanks"
	banks.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	banks.collision_mask = 0
	add_child(banks)
	var bridge_at := _bridge_center()
	for i: int in STREAM.size() - 1:
		var from := STREAM[i]
		var to := STREAM[i + 1]
		var middle := (from + to) / 2.0
		var length: float = from.distance_to(to) + 0.8  # overlap at the bends
		var yaw: float = atan2(to.x - from.x, to.y - from.y)
		var plane := PlaneMesh.new()
		plane.size = Vector2(STREAM_HALF_WIDTH * 2.0 + 0.8, length)
		plane.subdivide_depth = 6
		var water := MeshInstance3D.new()
		water.name = "Stream_%d" % i
		water.mesh = plane
		water.material_override = material
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water.position = Vector3(middle.x, 0.0, middle.y)
		water.rotation.y = yaw
		add_child(water)
		var shape := BoxShape3D.new()
		shape.size = Vector3(STREAM_HALF_WIDTH * 2.0, 0.1, length)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = water.position
		collision.rotation.y = yaw
		surface.add_child(collision)
		# Invisible walls along both banks (open where the bridge crosses: its railings close it).
		var side := Vector2(cos(yaw), -sin(yaw))  # perpendicular to the flow, on the ground
		for side_sign: float in [-1.0, 1.0]:
			var offset := side * side_sign * (STREAM_HALF_WIDTH + 0.35)
			var wall_from := from + offset
			var wall_to := to + offset
			var pieces: Array[Array] = [[wall_from, wall_to]]
			var flow := (to - from).normalized()
			var along: float = (bridge_at - from).dot(flow)
			if along > 0.0 and along < from.distance_to(to):  # the bridge is on this stretch
				var gap := flow * (BRIDGE_WIDTH / 2.0 + 0.05)
				var cut := from + flow * along + offset
				pieces = [[wall_from, cut - gap], [cut + gap, wall_to]]
			for piece: Array in pieces:
				var a: Vector2 = piece[0]
				var b: Vector2 = piece[1]
				var wall := BoxShape3D.new()
				wall.size = Vector3(0.2, EDGE_HEIGHT, a.distance_to(b) + (0.4 if pieces.size() == 1 else 0.0))
				var wall_collision := CollisionShape3D.new()
				wall_collision.shape = wall
				wall_collision.position = Vector3((a.x + b.x) / 2.0, EDGE_HEIGHT / 2.0, (a.y + b.y) / 2.0)
				wall_collision.rotation.y = yaw
				banks.add_child(wall_collision)


## A little waterfall where the stream comes out of the cliff.
func _add_waterfall() -> void:
	var top := STREAM[STREAM.size() - 1]
	var behind := top + (top - STREAM[STREAM.size() - 2]).normalized() * 1.2
	var cliff_height: float = maxf(height_at(behind.x, behind.y), 2.0)
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("deep_color", Color(0.55, 0.68, 0.74))
	material.set_shader_parameter("shallow_color", Color(0.85, 0.92, 0.95))
	var fall := MeshInstance3D.new()
	fall.name = "Waterfall"
	var quad := QuadMesh.new()
	quad.size = Vector2(STREAM_HALF_WIDTH * 1.4, cliff_height + 0.3)
	fall.mesh = quad
	fall.material_override = material
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall.position = Vector3(top.x, (cliff_height + 0.3) / 2.0 - 0.15, top.y - 0.3)
	add_child(fall)
	# Foam where it lands.
	var foam := MeshInstance3D.new()
	foam.name = "WaterfallFoam"
	foam.mesh = LowPoly.cylinder(STREAM_HALF_WIDTH * 0.9, STREAM_HALF_WIDTH * 1.1, 0.06, 8)
	foam.material_override = LowPoly.solid_material(Color(0.92, 0.96, 0.98))
	foam.position = Vector3(top.x, 0.03, top.y + 0.2)
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)


func _bridge_center() -> Vector2:
	return STREAM[1].lerp(STREAM[2], BRIDGE_T)


## A wooden footbridge across the stream: a deck, a ramp at each end, posts and railings.
func _add_bridge() -> void:
	var wood := LowPoly.planks_material(Color("8a6240"))
	var center := _bridge_center()
	var flow := (STREAM[2] - STREAM[1]).normalized()
	var across := Vector2(-flow.y, flow.x)  # the bridge runs across the stream
	var yaw: float = atan2(across.x, across.y)
	var bridge := StaticBody3D.new()
	bridge.name = "Footbridge"
	bridge.add_to_group(&"wood")  # footsteps sound like wood
	bridge.position = Vector3(center.x, 0.0, center.y)
	bridge.rotation.y = yaw
	add_child(bridge)
	var deck_length: float = STREAM_HALF_WIDTH * 2.0 + 1.2
	var deck_top := 0.62
	var deck := BoxMesh.new()
	deck.size = Vector3(BRIDGE_WIDTH, 0.12, deck_length)
	add_visual(bridge, deck, wood, Vector3(0.0, deck_top - 0.06, 0.0))
	var deck_shape := BoxShape3D.new()
	deck_shape.size = deck.size
	add_shape(bridge, deck_shape, Vector3(0.0, deck_top - 0.06, 0.0))
	var ramp_length := 1.8
	for end: float in [-1.0, 1.0]:
		var high := Vector3(0.0, deck_top, end * deck_length / 2.0)
		var ground_spot := center + across * end * (deck_length / 2.0 + ramp_length)
		var low := Vector3(0.0, height_at(ground_spot.x, ground_spot.y) - 0.02, end * (deck_length / 2.0 + ramp_length))
		var slope := high - low
		var ramp := BoxMesh.new()
		ramp.size = Vector3(BRIDGE_WIDTH, 0.1, slope.length())
		var ramp_center := (high + low) / 2.0 + Vector3(0.0, -0.05, 0.0)
		var ramp_visual := add_visual(bridge, ramp, wood, ramp_center)
		ramp_visual.rotation.x = atan2(-slope.y, slope.z) if end > 0.0 else atan2(slope.y, -slope.z)
		var ramp_shape := BoxShape3D.new()
		ramp_shape.size = ramp.size
		var ramp_collision := CollisionShape3D.new()
		ramp_collision.shape = ramp_shape
		ramp_collision.position = ramp_center
		ramp_collision.rotation.x = ramp_visual.rotation.x
		bridge.add_child(ramp_collision)
	# Posts and rails along both sides (the rails also keep players out of the water).
	var rail_length: float = deck_length + 1.2
	var railings := StaticBody3D.new()
	railings.name = "BridgeRailings"
	railings.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	railings.collision_mask = 0
	bridge.add_child(railings)
	for side: float in [-1.0, 1.0]:
		var x: float = side * (BRIDGE_WIDTH / 2.0 - 0.06)
		for z: float in [-deck_length / 2.0, 0.0, deck_length / 2.0]:
			add_visual(bridge, LowPoly.cylinder(0.05, 0.06, 0.9, 5), wood, Vector3(x, deck_top + 0.45, z))
		var rail := BoxMesh.new()
		rail.size = Vector3(0.07, 0.07, deck_length)
		add_visual(bridge, rail, wood, Vector3(x, deck_top + 0.85, 0.0))
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(0.2, EDGE_HEIGHT, rail_length)
		add_shape(railings, rail_shape, Vector3(side * (BRIDGE_WIDTH / 2.0 + 0.05), EDGE_HEIGHT / 2.0, 0.0))


## Big snowy peaks far away, outside the world (scenery only).
func _add_peaks() -> void:
	# Blue-grey (far away) and not hidden by the haze, so they always show on the skyline.
	var rock := LowPoly.stone_material(Color("8e99a8"))
	var snow := LowPoly.solid_material(Color("eef3f8"))
	for material: StandardMaterial3D in [rock, snow]:
		material.disable_fog = true
	var peaks := Node3D.new()
	peaks.name = "DistantPeaks"
	add_child(peaks)
	for i: int in PEAK_COUNT:
		var angle: float = TAU * i / PEAK_COUNT + _rng.randf_range(-0.2, 0.2)
		if absf(wrapf(angle, -PI, PI)) < 0.35:
			continue  # keep the view past the dock (south) open
		var distance: float = _rng.randf_range(56.0, 74.0)
		var height: float = _rng.randf_range(30.0, 50.0)
		var radius: float = height * _rng.randf_range(0.55, 0.75)
		var base := Vector3(sin(angle) * distance, -2.0, cos(angle) * distance)
		var mountain := MeshInstance3D.new()
		mountain.mesh = LowPoly.flat_shaded(LowPoly.cone(radius, height, 6))
		mountain.material_override = rock
		mountain.position = base + Vector3(0.0, height / 2.0, 0.0)
		mountain.rotation.y = _rng.randf() * TAU
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		peaks.add_child(mountain)
		var cap_height: float = height * 0.32
		var cap := MeshInstance3D.new()
		cap.mesh = LowPoly.flat_shaded(LowPoly.cone(radius * 0.32 * 1.04, cap_height, 6))
		cap.material_override = snow
		cap.position = base + Vector3(0.0, height - cap_height / 2.0 + 0.05, 0.0)
		cap.rotation.y = mountain.rotation.y
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		peaks.add_child(cap)


func _add_trees() -> void:
	var trunks := LowPoly.multimesh(LowPoly.cylinder(0.12, 0.18, 1.2, 5), PINE_COUNT, LowPoly.BARK)
	var crowns := LowPoly.multimesh(LowPoly.cone(1.0, 2.8, 6), PINE_COUNT, LowPoly.LEAVES)
	add_child(trunks)
	add_child(crowns)
	var bodies := StaticBody3D.new()
	bodies.name = "TreeCollision"
	add_child(bodies)
	var half: float = world_size / 2.0 - 3.0
	var placed := 0
	var tries := 0
	while placed < PINE_COUNT and tries < 20000:
		tries += 1
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var ground_y: float = height_at(spot.x, spot.y)
		if spot.length() < LAKE_RADIUS + 4.0 or ground_y < 0.3 or ground_y > ROCK_LINE + 0.5 \
				or stream_distance(spot) < 4.0 or near_dock_path(spot, 9.0) or _near_landmark(spot) or on_path(spot, 1.4):
			continue
		var size: float = _rng.randf_range(0.8, 1.5)
		trunks.multimesh.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ONE * size),
			Vector3(spot.x, ground_y + 0.6 * size, spot.y)))
		trunks.multimesh.set_instance_color(placed, Color("71413b"))
		crowns.multimesh.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(spot.x, ground_y + 2.5 * size, spot.y)))
		crowns.multimesh.set_instance_color(placed, [Color("24523b"), Color("23674e"), Color("2a6f55")][placed % 3])
		add_shape(bodies, cylinder_shape(0.2 * size, 2.0 * size), Vector3(spot.x, ground_y + size, spot.y))
		placed += 1
	trunks.multimesh.visible_instance_count = placed
	crowns.multimesh.visible_instance_count = placed


## Boulders: some along the shore and the stream, the rest on the slopes.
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
	var tries := 0
	while placed < ROCK_COUNT and tries < 20000:
		tries += 1
		var spot: Vector2
		if placed % 3 == 0:
			var angle: float = _rng.randf() * TAU
			spot = Vector2(sin(angle), cos(angle)) * (LAKE_RADIUS + _rng.randf_range(0.8, 2.0))
		else:
			var half: float = world_size / 2.0 - 3.0
			spot = Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		if spot.length() < LAKE_RADIUS + 0.6 or stream_distance(spot) < STREAM_HALF_WIDTH + 1.2 \
				or near_dock_path(spot, 9.0) or _near_landmark(spot) or on_path(spot, 0.6):
			continue
		var size: float = _rng.randf_range(0.6, 2.2) if placed % 3 != 0 else _rng.randf_range(0.5, 1.2)
		var position := Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.7, size))
		rocks.multimesh.set_instance_transform(placed, Transform3D(basis, position))
		var grey: float = _rng.randf_range(0.48, 0.64)
		rocks.multimesh.set_instance_color(placed, Color(grey, grey * 1.02, grey * 1.07))
		var shape := SphereShape3D.new()
		shape.radius = 0.4 * size
		add_shape(bodies, shape, position)
		placed += 1
	rocks.multimesh.visible_instance_count = placed


func _add_grass() -> void:
	var grass := LowPoly.multimesh(LowPoly.cone(0.08, 0.35, 3), GRASS_COUNT)
	grass.name = "Grass"
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	var half: float = world_size / 2.0 - 1.0
	var placed := 0
	var tries := 0
	while placed < GRASS_COUNT and tries < 40000:
		tries += 1
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var ground_y: float = height_at(spot.x, spot.y)
		if ground_y < 0.3 or ground_y > ROCK_LINE - 0.3 or stream_distance(spot) < STREAM_HALF_WIDTH + 0.4 \
				or on_path(spot, 0.0) or ground_paint.kind_at(spot.x, spot.y) == GroundPaint.Kind.ROCK:
			continue
		var size: float = _rng.randf_range(0.7, 1.3)
		grass.multimesh.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(spot.x, ground_y + 0.17 * size, spot.y)))
		grass.multimesh.set_instance_color(placed, Color("2c7656").lerp(Color("4f9c76"), _rng.randf()))
		placed += 1
	grass.multimesh.visible_instance_count = placed


## Invisible walls around the edge of the world, so nobody walks off the mountains.
func _add_world_edge() -> void:
	var edge := StaticBody3D.new()
	edge.name = "WorldEdge"
	edge.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	edge.collision_mask = 0
	add_child(edge)
	var half: float = world_size / 2.0 - 1.5
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(world_size if side.x == 0.0 else 0.4, 60.0, world_size if side.y == 0.0 else 0.4)
		add_shape(edge, wall, Vector3(side.x * half, 20.0, side.y * half))


## Keeps trees and rocks off the stall, the stone piles, the logs and the bridge ends.
func _near_landmark(spot: Vector2) -> bool:
	var stall_angle := deg_to_rad(STALL_ANGLE_DEGREES)
	if spot.distance_to(Vector2(sin(stall_angle), cos(stall_angle)) * (LAKE_RADIUS + 2.9)) < 3.5:
		return true
	for pile_degrees: float in STONE_PILE_ANGLES:
		var pile_angle := deg_to_rad(pile_degrees)
		if spot.distance_to(Vector2(sin(pile_angle), cos(pile_angle)) * (LAKE_RADIUS + 1.2)) < 1.8:
			return true
	if spot.distance_to(Vector2(6.6, 15.7)) < 2.5 or spot.distance_to(_bridge_center()) < 5.0:
		return true
	return spot.distance_to(Vector2(-2.2, LAKE_RADIUS + 5.0)) < 2.0 \
		or spot.distance_to(Vector2(2.4, LAKE_RADIUS + 5.4)) < 2.0  # the signposts
