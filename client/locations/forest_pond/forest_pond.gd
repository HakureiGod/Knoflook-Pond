extends Node3D
## The Forest Pond: the starting location.
##
## Built from code for now (terrain, water, trees, rocks, grass, pier, campfire, market stall), with collision
## so the player can walk on the ground and the pier. An invisible edge keeps the player out of
## the water, with a gap for the pier. Hand-made art from Blender can replace pieces later
## without changing how the game loads a location (a scene with a SpawnPoint).

const WORLD_SIZE := 60.0
const GRID_CELLS := 40
const POND_RADIUS := 9.0
const TREE_COUNT := 120
const ROCK_COUNT := 40
const GRASS_COUNT := 1200
## The pier runs from the shore towards the pond's centre, along +Z.
const PIER_WIDTH := 1.6
const PIER_LENGTH := 5.5
const PIER_DECK_TOP := 0.36
const PIER_RAMP_LENGTH := 2.0
## Height of the invisible walls at the shoreline and along the pier.
const EDGE_HEIGHT := 3.0
## Where the market stall stands: angle around the pond (0 = the pier) and distance from the middle.
const STALL_ANGLE_DEGREES := 40.0
const STALL_DISTANCE := 11.9
## Where the campfire burns, with logs around it to sit on.
const CAMPFIRE_SPOT := Vector2(-POND_RADIUS - 2.5, 3.0)
## A bench by the path from the spawn, looking out over the pond.
const BENCH_SPOT := Vector2(4.0, 13.4)
## The record board, beside the path from the spawn, facing the path.
const RECORD_BOARD_SPOT := Vector2(-3.1, 12.4)
## The clothes stall, mirrored on the other side of the pier.
const CLOTHES_STALL_ANGLE_DEGREES := -40.0
## The tackle stall, on the far side between the east and north shores.
const TACKLE_STALL_ANGLE_DEGREES := 135.0
## The General Store (props), between the two south-west fishing spots.
const GENERAL_STALL_ANGLE_DEGREES := 202.0
const EDGE_SEGMENTS := 72
## Piles of flat stones for skipping: angles around the pond (0 = the pier) and the distance out.
const STONE_PILE_ANGLES: Array[float] = [112.0, 305.0]
const STONE_PILE_DISTANCE := 10.3

## Physics layer 2 ("camera"): what the camera stays out of. Only the ground is on it: dodging
## trunks, rocks and stalls made the camera jump around while walking (it may see through them).
## Bit value 2; the ground is on layers 1 and 2.
const CAMERA_LAYER_BIT := 2
## Physics layer 3 ("water"): marks the water surface for bobbers. Bit value 4.
const WATER_LAYER_BIT := 4
## Physics layer 4 ("player_blockers"): invisible walls that stop the player but not the camera.
const PLAYER_BLOCKER_LAYER_BIT := 8

const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const DAY_NIGHT_CYCLE_SCENE: PackedScene = preload("res://features/environment/day_night_cycle.tscn")

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
## What ground lies where: grass, the dirt paths, the sandy shore (see _paint_ground()).
var ground_paint: GroundPaint
var _fire_light: OmniLight3D
var _time := 0.0


func _ready() -> void:
	_rng.seed = 7
	_noise.seed = 7
	_noise.frequency = 0.06
	_add_environment()
	_add_ground()
	_add_water()
	_add_trees()
	_add_rocks()
	_add_grass()
	_add_pier()
	_add_shore_edge()
	_add_campfire()
	_add_market_stall()
	_add_signpost()
	_add_record_board()
	_add_seats()
	_add_stone_piles()
	_add_fishing_spots()


func _process(delta: float) -> void:
	_time += delta
	_fire_light.light_energy = 1.6 + sin(_time * 13.0) * 0.15 + sin(_time * 7.3) * 0.1


## Ground height at a point: gentle noise hills with a bowl for the pond.
func height_at(x: float, z: float) -> float:
	var height: float = 0.35 + _noise.get_noise_2d(x, z) * 0.8
	var bowl_radius: float = POND_RADIUS + 2.0
	var distance: float = Vector2(x, z).length()
	if distance < bowl_radius:
		var t: float = 1.0 - distance / bowl_radius
		height = lerpf(height, -1.6, smoothstep(0.0, 0.6, t))
	return height


# --- Pieces ---------------------------------------------------------------------------------

## Sky, sun and lighting come from the shared day/night cycle; the game world sets its time.
func _add_environment() -> void:
	var cycle: DayNightCycle = DAY_NIGHT_CYCLE_SCENE.instantiate()
	cycle.name = "DayNightCycle"
	add_child(cycle)


func _add_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell: float = WORLD_SIZE / GRID_CELLS
	var half: float = WORLD_SIZE / 2.0
	for gz: int in GRID_CELLS:
		for gx: int in GRID_CELLS:
			var x0: float = -half + gx * cell
			var z0: float = -half + gz * cell
			var a := _ground_point(x0, z0)
			var b := _ground_point(x0 + cell, z0)
			var c := _ground_point(x0 + cell, z0 + cell)
			var d := _ground_point(x0, z0 + cell)
			LowPoly.add_flat_triangle(st, a, b, c, _ground_color(a, b, c))
			LowPoly.add_flat_triangle(st, a, c, d, _ground_color(a, c, d))
	var mesh := st.commit()

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1 | CAMERA_LAYER_BIT
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	_paint_ground()
	visual.material_override = ground_paint.material()
	ground.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	ground.add_child(collision)
	add_child(ground)


## The ground's kinds and paths: a lakeside trail round the pond past the stalls, stone piles and
## campfire; the main path from the spawn down to the pier; side paths to the record board, the
## bench, and past the signpost off towards Quiet Lake. Trampled short grass round the meeting spots.
func _paint_ground() -> void:
	ground_paint = GroundPaint.new(WORLD_SIZE, 7)
	ground_paint.fill(func(x: float, z: float) -> int:
		var y := height_at(x, z)
		if y < -0.2:
			return GroundPaint.Kind.BED
		if y < 0.22:
			return GroundPaint.Kind.SAND
		return ground_paint.grass_kind(x, z))
	ground_paint.add_clearing(CAMPFIRE_SPOT, 3.0)
	ground_paint.add_clearing(Vector2(1.5, 15.0), 2.6)  # the spawn
	for angle_degrees: float in [STALL_ANGLE_DEGREES, CLOTHES_STALL_ANGLE_DEGREES, TACKLE_STALL_ANGLE_DEGREES, GENERAL_STALL_ANGLE_DEGREES]:
		var angle := deg_to_rad(angle_degrees)
		ground_paint.add_clearing(Vector2(sin(angle), cos(angle)) * (STALL_DISTANCE - 0.8), 2.2)
	# The lakeside trail: all the way round.
	var ring: Array = []
	for i: int in 21:
		var angle := deg_to_rad(i * 18.0)
		ring.append(Vector2(sin(angle), cos(angle)) * (POND_RADIUS + 2.1 + 0.35 * sin(angle * 3.0 + 1.3)))
	ground_paint.add_path(ring, 1.3)
	# From the spawn (and the edge of the woods behind it) down to the pier.
	ground_paint.add_path([Vector2(1.2, 29.5), Vector2(2.4, 24.5), Vector2(1.4, 19.5), Vector2(0.9, 16.2),
		Vector2(0.1, 13.6), Vector2(0.0, POND_RADIUS + 2.0)], 1.7)
	# Past the signpost and away west to Quiet Lake.
	ground_paint.add_path([Vector2(0.9, 16.4), Vector2(-1.4, 16.4), Vector2(-3.0, 16.3), Vector2(-6.5, 17.6),
		Vector2(-11.0, 20.2), Vector2(-16.5, 22.6), Vector2(-23.0, 24.4), Vector2(-30.0, 25.5)], 1.2)
	# Little side paths to the record board and the bench.
	ground_paint.add_path([Vector2(0.3, 13.9), Vector2(-1.2, 13.0), Vector2(-2.2, 12.5)], 0.9)
	ground_paint.add_path([Vector2(0.8, 15.0), Vector2(2.4, 14.6), Vector2(3.8, 14.3)], 0.9)


func _add_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(POND_RADIUS * 2.4, POND_RADIUS * 2.4)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# The water surface for bobbers: a thin, non-solid area at water level. Where the ground is
	# higher (the shore), the ground is hit first, so only real water counts.
	var surface := Area3D.new()
	surface.name = "WaterSurface"
	surface.collision_layer = WATER_LAYER_BIT
	surface.collision_mask = 0
	surface.monitoring = false
	var shape := CylinderShape3D.new()
	shape.radius = POND_RADIUS + 1.5
	shape.height = 0.1
	var collision := CollisionShape3D.new()
	collision.shape = shape
	surface.add_child(collision)
	add_child(surface)


func _add_trees() -> void:
	var trunks := LowPoly.multimesh(LowPoly.cylinder(0.12, 0.18, 1.2, 5), TREE_COUNT, LowPoly.BARK)
	var crowns := LowPoly.multimesh(LowPoly.cone(1.1, 2.6, 6), TREE_COUNT, LowPoly.LEAVES)
	trunks.name = "TreeTrunks"
	crowns.name = "TreeCrowns"
	add_child(trunks)
	add_child(crowns)
	var bodies := StaticBody3D.new()
	bodies.name = "TreeCollision"
	add_child(bodies)

	var greens: Array[Color] = [Color("328464"), Color("2d7a5d"), Color("2a6f55"), Color("3a8f6c")]  # Knoflook Idle's oak greens
	var half: float = WORLD_SIZE / 2.0 - 2.0
	var placed: int = 0
	while placed < TREE_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		if spot.length() < POND_RADIUS + 3.5 or _near_pier_path(spot):
			continue
		var ground_y: float = height_at(spot.x, spot.y)
		var size: float = _rng.randf_range(0.8, 1.5)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		if _near_stall(spot, 3.0) or ground_paint.on_path(spot, 1.4):
			# Leave this tree out but keep drawing the same random numbers, so every other tree
			# stays where it always was.
			trunks.multimesh.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			crowns.multimesh.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			placed += 1
			continue
		trunks.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 0.6 * size, spot.y)))
		trunks.multimesh.set_instance_color(placed, Color("8e5252"))
		crowns.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 2.5 * size, spot.y)))
		var crown_color: Color = Color("c8743a") if _rng.randf() < 0.1 else greens[_rng.randi() % greens.size()]
		crowns.multimesh.set_instance_color(placed, crown_color)
		_add_shape(bodies, _cylinder_shape(0.2 * size, 3.8 * size), Vector3(spot.x, ground_y + 1.9 * size, spot.y))
		placed += 1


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
	var placed: int = 0
	while placed < ROCK_COUNT:
		# Half the rocks line the shore, the rest are scattered.
		var angle: float = _rng.randf() * TAU
		var distance: float = POND_RADIUS + _rng.randf_range(-0.5, 1.5) if placed % 2 == 0 \
			else _rng.randf_range(POND_RADIUS + 3.0, WORLD_SIZE / 2.0 - 2.0)
		var spot := Vector2(cos(angle), sin(angle)) * distance
		if _near_pier_path(spot):
			continue
		var size: float = _rng.randf_range(0.5, 1.6)
		var position := Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.8, size))
		var grey: float = _rng.randf_range(0.45, 0.62)
		if _near_stall(spot, 3.0) or ground_paint.on_path(spot, 0.6):  # left out, like trees near a stall
			rocks.multimesh.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			placed += 1
			continue
		rocks.multimesh.set_instance_transform(placed, Transform3D(basis, position))
		rocks.multimesh.set_instance_color(placed, Color(grey, grey, grey * 1.05))
		var shape := SphereShape3D.new()
		shape.radius = 0.4 * size
		_add_shape(bodies, shape, position)
		placed += 1


func _add_grass() -> void:
	var grass := LowPoly.multimesh(LowPoly.cone(0.09, 0.4, 3), GRASS_COUNT)
	grass.name = "Grass"
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	var half: float = WORLD_SIZE / 2.0 - 1.0
	var placed: int = 0
	while placed < GRASS_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var ground_y: float = height_at(spot.x, spot.y)
		var size: float = _rng.randf_range(0.7, 1.4)
		var kind := ground_paint.kind_at(spot.x, spot.y)
		if ground_y < 0.15 or kind == GroundPaint.Kind.DIRT or kind == GroundPaint.Kind.SAND:
			continue  # no tufts on the paths or the sand
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		grass.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 0.2 * size, spot.y)))
		grass.multimesh.set_instance_color(placed, Color("2c7656").lerp(Color("4f9c76"), _rng.randf()))
		placed += 1


func _add_pier() -> void:
	var wood := LowPoly.planks_material(Color("8a6240"))
	var shore_z: float = POND_RADIUS + 1.5
	var pier := StaticBody3D.new()
	pier.name = "Pier"
	pier.add_to_group(&"wood")  # footsteps sound like wood
	add_child(pier)

	var deck := BoxMesh.new()
	deck.size = Vector3(PIER_WIDTH, 0.12, PIER_LENGTH)
	var deck_center := Vector3(0.0, PIER_DECK_TOP - 0.06, shore_z - PIER_LENGTH / 2.0)
	_add_visual(pier, deck, wood, deck_center)
	var deck_shape := BoxShape3D.new()
	deck_shape.size = deck.size
	_add_shape(pier, deck_shape, deck_center)

	for z: float in [shore_z - 1.5, shore_z - PIER_LENGTH + 0.3]:
		for x: float in [-PIER_WIDTH / 2.0 + 0.1, PIER_WIDTH / 2.0 - 0.1]:
			_add_visual(pier, LowPoly.cylinder(0.08, 0.08, 2.0, 5), wood, Vector3(x, -0.6, z))

	# A short ramp of boards from the sand up onto the deck (the player can't step up 30 cm).
	var ramp_low := Vector3(0.0, height_at(0.0, shore_z + PIER_RAMP_LENGTH) - 0.02, shore_z + PIER_RAMP_LENGTH)
	var ramp_high := Vector3(0.0, PIER_DECK_TOP, shore_z)
	var ramp_vector := ramp_high - ramp_low
	var ramp := BoxMesh.new()
	ramp.size = Vector3(PIER_WIDTH, 0.1, ramp_vector.length())
	var ramp_center := (ramp_low + ramp_high) / 2.0 + Vector3(0.0, -0.05, 0.0)
	var ramp_visual := _add_visual(pier, ramp, wood, ramp_center)
	ramp_visual.rotation.x = atan2(ramp_vector.y, -ramp_vector.z)
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = ramp.size
	var ramp_collision := CollisionShape3D.new()
	ramp_collision.shape = ramp_shape
	ramp_collision.position = ramp_center
	ramp_collision.rotation.x = ramp_visual.rotation.x
	pier.add_child(ramp_collision)


## Invisible walls just inside the shoreline, with a gap where the pier starts, plus invisible
## railings along both sides and the end of the pier.
func _add_shore_edge() -> void:
	var edge := StaticBody3D.new()
	edge.name = "ShoreEdge"
	edge.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	edge.collision_mask = 0
	add_child(edge)
	var radius: float = POND_RADIUS + 0.6
	var segment_length: float = TAU * radius / EDGE_SEGMENTS * 1.05
	for i: int in EDGE_SEGMENTS:
		var angle: float = (i + 0.5) * TAU / EDGE_SEGMENTS
		var spot := Vector3(sin(angle) * radius, EDGE_HEIGHT / 2.0, cos(angle) * radius)
		if absf(spot.x) < PIER_WIDTH / 2.0 + 0.1 and spot.z > 0.0:
			continue  # leave exactly the pier's width open
		var shape := BoxShape3D.new()
		shape.size = Vector3(segment_length, EDGE_HEIGHT, 0.2)
		var wall := CollisionShape3D.new()
		wall.shape = shape
		wall.position = spot
		wall.rotation.y = angle
		edge.add_child(wall)

	var shore_z: float = POND_RADIUS + 1.5
	var pier_end: float = shore_z - PIER_LENGTH
	var rail_start: float = radius * cos(asin(PIER_WIDTH / radius)) + 0.6
	var rail_length: float = rail_start - pier_end
	for side: float in [-1.0, 1.0]:
		var rail := BoxShape3D.new()
		rail.size = Vector3(0.2, EDGE_HEIGHT, rail_length)
		_add_shape(edge, rail, Vector3(side * (PIER_WIDTH / 2.0 + 0.1), PIER_DECK_TOP + EDGE_HEIGHT / 2.0,
			pier_end + rail_length / 2.0))
	var end_wall := BoxShape3D.new()
	end_wall.size = Vector3(PIER_WIDTH + 0.4, EDGE_HEIGHT, 0.2)
	_add_shape(edge, end_wall, Vector3(0.0, PIER_DECK_TOP + EDGE_HEIGHT / 2.0, pier_end - 0.1))


func _add_campfire() -> void:
	var spot := CAMPFIRE_SPOT
	var ground_y: float = height_at(spot.x, spot.y)
	var campfire := StaticBody3D.new()
	campfire.name = "Campfire"
	campfire.position = Vector3(spot.x, ground_y, spot.y)
	add_child(campfire)

	var stone := LowPoly.stone_material(Color("7d7f82"))
	for i: int in 7:
		var angle: float = i * TAU / 7.0
		var stone_mesh := SphereMesh.new()
		stone_mesh.radius = 0.16
		stone_mesh.height = 0.2
		stone_mesh.radial_segments = 5
		stone_mesh.rings = 2
		_add_visual(campfire, LowPoly.flat_shaded(stone_mesh), stone, Vector3(cos(angle) * 0.55, 0.06, sin(angle) * 0.55))
	var flame := _add_visual(campfire, LowPoly.cone(0.35, 0.8, 5), LowPoly.glow_material(Color("ffb347")), Vector3(0, 0.4, 0))
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_shape(campfire, _cylinder_shape(0.7, 0.6), Vector3(0, 0.3, 0))

	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color("ff9a4a")
	_fire_light.omni_range = 7.0
	_fire_light.position = Vector3(0, 1.0, 0)
	campfire.add_child(_fire_light)


## The fish stall, in the open strip between the shore and the trees, north-east of the pier,
## with its counter facing the pond.
## The clothes stall stands the same way on the other side (north-west of the pier), and the
## tackle stall across the pond.
func _add_market_stall() -> void:
	_add_stall("MarketStall", MarketStall.Goods.FISH, STALL_ANGLE_DEGREES)
	_add_stall("ClothesStall", MarketStall.Goods.CLOTHES, CLOTHES_STALL_ANGLE_DEGREES)
	_add_stall("TackleStall", MarketStall.Goods.TACKLE, TACKLE_STALL_ANGLE_DEGREES)
	_add_stall("GeneralStall", MarketStall.Goods.GENERAL, GENERAL_STALL_ANGLE_DEGREES)


func _add_stall(stall_name: String, goods: MarketStall.Goods, angle_degrees: float) -> void:
	var angle := deg_to_rad(angle_degrees)
	var spot := Vector2(sin(angle), cos(angle)) * STALL_DISTANCE
	var stall := MarketStall.new()
	stall.name = stall_name
	stall.goods = goods
	stall.position = Vector3(spot.x, height_at(spot.x, spot.y) - 0.05, spot.y)
	stall.rotation.y = angle  # its counter (-Z) then faces the middle of the pond
	add_child(stall)


## Places to sit: three logs around the campfire (facing the fire), a bench by the path looking
## at the pond, and two spots at the end of the pier with legs over the water.
func _add_seats() -> void:
	var index := 0
	for angle_degrees: float in [125.0, 180.0, 235.0]:  # on the side away from the pond
		var angle := deg_to_rad(angle_degrees)
		var out := Vector2(cos(angle), sin(angle))
		var spot := CAMPFIRE_SPOT + out * 1.45
		_add_seat("CampfireLog_%d" % index, Seat.Kind.LOG, spot, -out)
		index += 1
	_add_seat("Bench", Seat.Kind.BENCH, BENCH_SPOT, -BENCH_SPOT.normalized())
	var pier_end: float = POND_RADIUS + 1.5 - PIER_LENGTH
	for x: float in [-0.42, 0.42]:
		var seat := Seat.new()
		seat.name = "PierEdge_%s" % ("left" if x < 0.0 else "right")
		seat.kind = Seat.Kind.EDGE
		seat.position = Vector3(x, PIER_DECK_TOP, pier_end + 0.35)
		add_child(seat)


## A seat on the ground at `spot`, the sitter facing `facing` (a flat direction).
func _add_seat(seat_name: String, kind: Seat.Kind, spot: Vector2, facing: Vector2) -> void:
	var seat := Seat.new()
	seat.name = seat_name
	seat.kind = kind
	seat.position = Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
	seat.rotation.y = atan2(-facing.x, -facing.y)
	add_child(seat)


## Two piles of flat stones at the shore, each facing the middle of the pond.
func _add_stone_piles() -> void:
	for angle_degrees: float in STONE_PILE_ANGLES:
		var angle := deg_to_rad(angle_degrees)
		var spot := Vector2(sin(angle), cos(angle)) * STONE_PILE_DISTANCE
		var pile := StonePile.new()
		pile.name = "StonePile_%d" % int(angle_degrees)
		pile.position = Vector3(spot.x, height_at(spot.x, spot.y), spot.y)
		pile.rotation.y = atan2(spot.x, spot.y)  # -Z points at the middle
		add_child(pile)


## A signpost to Quiet Lake beside the path from the spawn to the pier, facing the path.
func _add_signpost() -> void:
	var post := Signpost.new()
	post.name = "Signpost_quiet_lake"
	post.destination_id = &"quiet_lake"
	post.position = Vector3(-2.2, height_at(-2.2, 15.5) - 0.05, 15.5)
	post.rotation.y = atan2(-1.0, 0.3)  # the board faces the path (+X, slightly towards the pond)
	add_child(post)


func _add_record_board() -> void:
	var board := RecordBoard.new()
	board.name = "RecordBoard"
	board.position = Vector3(RECORD_BOARD_SPOT.x, height_at(RECORD_BOARD_SPOT.x, RECORD_BOARD_SPOT.y) - 0.05, RECORD_BOARD_SPOT.y)
	board.rotation.y = atan2(-1.0, 0.0)  # the front (-Z) faces the path (+X)
	add_child(board)


## Where the player can fish: the end of the pier and four stretches of shore.
func _add_fishing_spots() -> void:
	var pier_end_z: float = POND_RADIUS + 1.5 - PIER_LENGTH
	_add_fishing_spot(&"pier_end", Vector3(0.0, PIER_DECK_TOP + 1.0, pier_end_z + 1.2), Vector3(2.4, 2.0, 2.4), 0.0)
	var shore_radius: float = POND_RADIUS + 1.6
	for entry: Array in [[&"east_shore", 90.0], [&"north_shore", 180.0], [&"northwest_shore", 225.0], [&"west_shore", 262.0]]:
		var angle := deg_to_rad(entry[1])
		var center := Vector3(sin(angle) * shore_radius, 0.0, cos(angle) * shore_radius)
		center.y = height_at(center.x, center.z) + 1.0
		_add_fishing_spot(entry[0], center, Vector3(5.0, 2.5, 3.0), angle)


func _add_fishing_spot(id: StringName, center: Vector3, size: Vector3, yaw: float) -> void:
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


# --- Helpers --------------------------------------------------------------------------------

## True within `radius` of a stall or the space in front of it (or near the campfire circle or the
## bench), so no tree or rock grows there.
func _near_stall(spot: Vector2, radius: float) -> bool:
	for angle_degrees: float in [STALL_ANGLE_DEGREES, CLOTHES_STALL_ANGLE_DEGREES, TACKLE_STALL_ANGLE_DEGREES, GENERAL_STALL_ANGLE_DEGREES]:
		var angle := deg_to_rad(angle_degrees)
		var stall := Vector2(sin(angle), cos(angle)) * STALL_DISTANCE
		var front := Vector2(sin(angle), cos(angle)) * (STALL_DISTANCE - 1.6)
		if spot.distance_to(stall) < radius or spot.distance_to(front) < radius * 0.6:
			return true
	# The stone piles, the campfire circle and the bench stay clear too.
	for angle_degrees: float in STONE_PILE_ANGLES:
		var angle := deg_to_rad(angle_degrees)
		if spot.distance_to(Vector2(sin(angle), cos(angle)) * STONE_PILE_DISTANCE) < 1.8:
			return true
	return spot.distance_to(CAMPFIRE_SPOT) < 3.2 or spot.distance_to(BENCH_SPOT) < 1.8 \
		or spot.distance_to(RECORD_BOARD_SPOT) < 2.0


## True near the path from the spawn area to the pier, so nothing blocks the way.
func _near_pier_path(spot: Vector2) -> bool:
	return absf(spot.x) < 2.5 and spot.y > POND_RADIUS - 1.0 and spot.y < POND_RADIUS + 7.0 + PIER_RAMP_LENGTH


func _ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func _ground_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var y: float = (a.y + b.y + c.y) / 3.0
	if y < -0.2:
		return Color("4e5e44")  # pond bed
	if y < 0.22:
		return Color("b99f6a")  # sandy shore
	var center := (a + b + c) / 3.0
	var variation: float = _noise.get_noise_2d(center.x * 3.0, center.z * 3.0) * 0.5 + 0.5
	return Color("4a7f3a").lerp(Color("6b9444"), variation)


func _add_visual(parent: Node3D, mesh: Mesh, material: Material, position: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = position
	parent.add_child(visual)
	return visual


func _add_shape(body: StaticBody3D, shape: Shape3D, position: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = position
	body.add_child(collision)


func _cylinder_shape(radius: float, height: float) -> CylinderShape3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	return shape
