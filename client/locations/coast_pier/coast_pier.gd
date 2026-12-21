extends LocationBuilder
## Coast and Pier: a sandy beach on the open sea (unlocks at level 15).
##
## The sea lies to the north (-Z) and runs out to the horizon. A long wooden pier with railings goes
## out to sea and ends in a wider platform; a red-and-white lighthouse stands on a rocky headland to
## the east and sweeps its beam at night. Behind the beach: dunes with beach grass, then grassy hills.
## Gulls circle over the pier. Built from code with LocationBuilder (not its lake helpers: the water
## here is everything below sea level); the arrival point is the SpawnPoint in coast_pier.tscn.

## The pier: from the beach at x = PIER_X out to sea (north).
const PIER_X := -6.0
const PIER_WIDTH := 2.4
const PIER_LENGTH := 24.0
const PIER_DECK_TOP := 0.95
const PLATFORM_SIZE := Vector2(6.0, 4.0)
const HEADLAND := Vector2(28.0, -12.0)
const HEADLAND_RADIUS := 10.0
const STALL_SPOT := Vector2(5.0, 1.5)
const STONE_PILE_XS: Array[float] = [-17.0, 12.0]
const DUNE_GRASS_COUNT := 1100
const ROCK_COUNT := 36
const GULL_COUNT := 5
## The sand where the shore walls stand: the waterline plus a little, so players reach wet sand.
const SHORE_LEVEL := 0.05

var _wood := LowPoly.planks_material(Color("8a6240"))
var _lighthouse_beam: MeshInstance3D
var _lighthouse_lamp: MeshInstance3D
var _gulls: Array[Node3D] = []
var _gull_time := 0.0


func _ready() -> void:
	world_size = 84.0
	grid_cells = 70
	_rng.seed = 41
	_noise.seed = 41
	_noise.frequency = 0.06
	add_environment()
	add_ground()
	_add_sea()
	_add_pier()
	_add_shore_walls()
	_add_world_edge()
	_add_lighthouse()
	_add_rocks()
	_add_dune_grass()
	_add_beach_huts()
	_add_gulls()
	var stall := MarketStall.new()
	stall.name = "MarketStall"
	stall.position = Vector3(STALL_SPOT.x, height_at(STALL_SPOT.x, STALL_SPOT.y) - 0.05, STALL_SPOT.y)
	add_child(stall)  # rotation 0: the counter faces the sea (north)
	add_signpost(&"mountain_lake", PIER_X + 4.5, shore_z(PIER_X + 4.5) + 13.0, Vector2(-0.6, 1.0).normalized())
	for x: float in [-13.0, -10.5]:  # driftwood logs on the sand, facing the sea
		add_seat(Seat.Kind.LOG, x, shore_z(x) + 5.0, Vector2(0.0, -1.0))
	for x: float in STONE_PILE_XS:
		var pile := StonePile.new()
		pile.name = "StonePile_%d" % int(x)
		var z: float = shore_z(x) + 1.4
		pile.position = Vector3(x, height_at(x, z), z)  # rotation 0: throws north, out to sea
		add_child(pile)
	_add_fishing_spots()


## Where the beach meets the sea at this x (z of the waterline, away from the headland).
static func shore_z(x: float) -> float:
	return -6.0 + 2.5 * sin(x * 0.06 + 0.5)


## Sea floor, a gentle beach, dunes, then hills; a rocky headland to the east.
func height_at(x: float, z: float) -> float:
	var inland: float = z - shore_z(x)  # metres from the waterline, positive on land
	var height: float
	if inland < 0.0:
		height = maxf(-3.5, inland * 0.35)
	elif inland < 9.0:
		height = inland * 0.11
	else:
		height = 0.99 + (inland - 9.0) * 0.05 + (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * 1.4 * smoothstep(9.0, 15.0, inland)
		height += maxf(inland - 26.0, 0.0) * 0.3
	# The headland: a rocky hump pushing out into the sea.
	var to_head: float = Vector2(x, z).distance_to(HEADLAND)
	if to_head < HEADLAND_RADIUS * 1.3:
		var hump: float = 3.2 - pow(to_head / HEADLAND_RADIUS, 2.0) * 3.8 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.5
		height = maxf(height, hump)
	return height


func ground_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var center := (a + b + c) / 3.0
	var variation: float = _noise.get_noise_2d(center.x * 3.0, center.z * 3.0) * 0.5 + 0.5
	var inland: float = center.z - shore_z(center.x)
	if center.y < -0.3:
		return Color("7f8f7e")
	if Vector2(center.x, center.z).distance_to(HEADLAND) < HEADLAND_RADIUS * 1.15 and center.y > 0.25:
		return Color("5f6466").lerp(Color("74797a"), variation)
	if center.y < 0.18:
		return Color("a48d66").lerp(Color("ad9670"), variation)  # wet sand
	if inland < 10.0:
		return Color("c9b386").lerp(Color("d2bd91"), variation)  # dry sand
	if inland < 24.0:
		return Color("a3a467").lerp(Color("8e9a58"), variation)  # dunes
	return Color("6f9a4e").lerp(Color("88a85a"), variation)  # grassy hills


## The ground: sea bed, sand (wet and dry), dunes (short grass), grassy hills, the rocky headland.
func ground_kind(x: float, z: float) -> int:
	var y := height_at(x, z)
	var inland: float = z - shore_z(x)
	if y < -0.3:
		return GroundPaint.Kind.BED
	if Vector2(x, z).distance_to(HEADLAND) < HEADLAND_RADIUS * 1.15 and y > 0.25:
		return GroundPaint.Kind.ROCK
	if y < 0.18 or inland < 10.0:
		return GroundPaint.Kind.SAND
	if inland < 24.0:
		return GroundPaint.Kind.SHORT
	return ground_paint.grass_kind(x, z)


## A path up from the beach past the signpost, through the dunes and off inland towards Mountain
## Lake; a side path to the beach huts. On the sand the paths just run out.
func ground_paths() -> Array:
	var sign_spot := Vector2(PIER_X + 4.5, shore_z(PIER_X + 4.5) + 13.0)
	var sand := [GroundPaint.Kind.SAND]
	return [
		[[Vector2(-3.0, 4.0), sign_spot + Vector2(0.8, -1.2), sign_spot + Vector2(1.2, 0.6), sign_spot + Vector2(0.4, 5.0),
			sign_spot + Vector2(-2.5, 11.0), sign_spot + Vector2(-1.0, 18.0), sign_spot + Vector2(-3.0, 28.0), Vector2(-6.0, 42.0)], 1.5, sand],
		[[sign_spot + Vector2(0.4, 2.0), sign_spot + Vector2(-4.0, 2.4), Vector2(-10.0, 9.5), Vector2(-15.0, 8.2),
			Vector2(-19.0, 6.4), Vector2(-21.0, 5.2)], 1.0, sand],
	]


## The sea out to the horizon. The surface bobbers land on lies under the whole map at sea level:
## wherever the ground is higher, a cast hits the ground first, so only real sea counts as water.
func _add_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(320.0, 240.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 36
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("deep_color", Color(0.02, 0.17, 0.28))
	material.set_shader_parameter("shallow_color", Color(0.12, 0.45, 0.52))
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = material
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position = Vector3(0.0, 0.0, -78.0)
	add_child(sea)
	var surface := Area3D.new()
	surface.name = "WaterSurface"
	surface.collision_layer = WATER_LAYER_BIT
	surface.collision_mask = 0
	surface.monitoring = false
	var shape := BoxShape3D.new()
	shape.size = Vector3(world_size, 0.1, world_size)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	surface.add_child(collision)
	add_child(surface)


## The pier: a ramp up from the sand, a long deck on posts, railings, and a wider platform at the end.
func _add_pier() -> void:
	var root_z: float = shore_z(PIER_X) + 1.0
	var end_z: float = root_z - PIER_LENGTH
	var pier := StaticBody3D.new()
	pier.name = "Pier"
	pier.add_to_group(&"wood")
	add_child(pier)
	var deck := BoxMesh.new()
	deck.size = Vector3(PIER_WIDTH, 0.14, PIER_LENGTH)
	var deck_center := Vector3(PIER_X, PIER_DECK_TOP - 0.07, root_z - PIER_LENGTH / 2.0)
	add_visual(pier, deck, _wood, deck_center)
	var deck_shape := BoxShape3D.new()
	deck_shape.size = deck.size
	add_shape(pier, deck_shape, deck_center)
	var platform := BoxMesh.new()
	platform.size = Vector3(PLATFORM_SIZE.x, 0.14, PLATFORM_SIZE.y)
	var platform_center := Vector3(PIER_X, PIER_DECK_TOP - 0.07, end_z - PLATFORM_SIZE.y / 2.0)
	add_visual(pier, platform, _wood, platform_center)
	var platform_shape := BoxShape3D.new()
	platform_shape.size = platform.size
	add_shape(pier, platform_shape, platform_center)
	# Posts down to the sea floor.
	var z: float = root_z - 1.5
	while z > end_z - PLATFORM_SIZE.y:
		var half: float = PIER_WIDTH / 2.0 if z > end_z else PLATFORM_SIZE.x / 2.0
		for x: float in [PIER_X - half + 0.15, PIER_X + half - 0.15]:
			add_visual(pier, LowPoly.cylinder(0.12, 0.12, 5.0, 6), _wood, Vector3(x, PIER_DECK_TOP - 2.6, z))
		z -= 3.0
	# A ramp up from the sand.
	var ramp_length := 4.5
	var low := Vector3(PIER_X, height_at(PIER_X, root_z + ramp_length) - 0.02, root_z + ramp_length)
	var high := Vector3(PIER_X, PIER_DECK_TOP, root_z)
	var slope := high - low
	var ramp := BoxMesh.new()
	ramp.size = Vector3(PIER_WIDTH, 0.12, slope.length())
	var ramp_center := (low + high) / 2.0 + Vector3(0.0, -0.06, 0.0)
	var ramp_visual := add_visual(pier, ramp, _wood, ramp_center)
	ramp_visual.rotation.x = atan2(slope.y, -slope.z)
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = ramp.size
	var ramp_collision := CollisionShape3D.new()
	ramp_collision.shape = ramp_shape
	ramp_collision.position = ramp_center
	ramp_collision.rotation.x = ramp_visual.rotation.x
	pier.add_child(ramp_collision)
	# Railings: visible posts and rails, and walls that keep players on the pier.
	var walls := StaticBody3D.new()
	walls.name = "PierRailings"
	walls.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	walls.collision_mask = 0
	add_child(walls)
	var rail_from: float = root_z + 0.5
	for side: float in [-1.0, 1.0]:
		var x: float = PIER_X + side * (PIER_WIDTH / 2.0 - 0.06)
		_add_railing(Vector3(x, PIER_DECK_TOP, rail_from), Vector3(x, PIER_DECK_TOP, end_z), walls)
		var px: float = PIER_X + side * (PLATFORM_SIZE.x / 2.0 - 0.06)
		_add_railing(Vector3(px, PIER_DECK_TOP, end_z), Vector3(px, PIER_DECK_TOP, end_z - PLATFORM_SIZE.y), walls)
		var inner: float = PIER_X + side * PIER_WIDTH / 2.0
		_add_railing(Vector3(inner, PIER_DECK_TOP, end_z - 0.06), Vector3(px, PIER_DECK_TOP, end_z - 0.06), walls)
	_add_railing(Vector3(PIER_X - PLATFORM_SIZE.x / 2.0, PIER_DECK_TOP, end_z - PLATFORM_SIZE.y + 0.06),
		Vector3(PIER_X + PLATFORM_SIZE.x / 2.0, PIER_DECK_TOP, end_z - PLATFORM_SIZE.y + 0.06), walls)
	# Seats on the platform: a bench facing the sea and two edge seats at the end.
	var bench := Seat.new()
	bench.name = "PierBench"
	bench.kind = Seat.Kind.BENCH
	bench.position = Vector3(PIER_X - 1.6, PIER_DECK_TOP, end_z - 1.0)  # rotation 0: facing the sea
	add_child(bench)
	for x: float in [PIER_X + 0.9, PIER_X + 1.8]:
		var seat := Seat.new()
		seat.name = "PierEdge_%d" % int((x - PIER_X) * 10.0)
		seat.kind = Seat.Kind.EDGE
		seat.position = Vector3(x, PIER_DECK_TOP, end_z - PLATFORM_SIZE.y + 0.35)
		add_child(seat)


## Posts every metre and a top rail from `from` to `to` (deck level), plus a wall behind them.
func _add_railing(from: Vector3, to: Vector3, walls: StaticBody3D) -> void:
	var length: float = from.distance_to(to)
	var steps: int = maxi(int(length / 1.5), 1)
	for i: int in steps + 1:
		add_visual(self, LowPoly.cylinder(0.04, 0.05, 0.9, 5), _wood, from.lerp(to, float(i) / steps) + Vector3(0.0, 0.45, 0.0))
	var rail := BoxMesh.new()
	rail.size = Vector3(0.07, 0.07, length)
	var middle := (from + to) / 2.0
	var yaw: float = atan2(to.x - from.x, to.z - from.z)
	var rail_visual := add_visual(self, rail, _wood, middle + Vector3(0.0, 0.88, 0.0))
	rail_visual.rotation.y = yaw
	var wall := BoxShape3D.new()
	wall.size = Vector3(0.2, EDGE_HEIGHT, length + 0.2)
	var collision := CollisionShape3D.new()
	collision.shape = wall
	collision.position = middle + Vector3(0.0, EDGE_HEIGHT / 2.0, 0.0)
	collision.rotation.y = yaw
	walls.add_child(collision)


## Invisible walls along the waterline (the beach and the headland), open where the pier starts.
func _add_shore_walls() -> void:
	var edge := StaticBody3D.new()
	edge.name = "ShoreEdge"
	edge.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	edge.collision_mask = 0
	add_child(edge)
	var cell := 1.0
	var half: float = world_size / 2.0
	var count: int = int(world_size / cell)
	var pier_root: float = shore_z(PIER_X)
	for i: int in count:
		for j: int in count:
			var x: float = -half + (i + 0.5) * cell
			var z: float = -half + (j + 0.5) * cell
			if height_at(x, z) <= SHORE_LEVEL:
				continue  # walls stand on land cells next to sea cells
			for step: Vector2 in [Vector2(cell, 0.0), Vector2(-cell, 0.0), Vector2(0.0, cell), Vector2(0.0, -cell)]:
				var nx: float = x + step.x
				var nz: float = z + step.y
				if height_at(nx, nz) > SHORE_LEVEL:
					continue
				var wall_spot := Vector2(x + step.x / 2.0, z + step.y / 2.0)
				if absf(wall_spot.x - PIER_X) < PIER_WIDTH / 2.0 + 0.1 and absf(wall_spot.y - pier_root) < 5.0:
					continue  # the pier's ramp
				var shape := BoxShape3D.new()
				shape.size = Vector3(0.2 if step.y == 0.0 else cell + 0.1, EDGE_HEIGHT, 0.2 if step.x == 0.0 else cell + 0.1)
				add_shape(edge, shape, Vector3(wall_spot.x, height_at(wall_spot.x, wall_spot.y) + EDGE_HEIGHT / 2.0 - 0.5, wall_spot.y))


func _add_world_edge() -> void:
	var edge := StaticBody3D.new()
	edge.name = "WorldEdge"
	edge.collision_layer = PLAYER_BLOCKER_LAYER_BIT
	edge.collision_mask = 0
	add_child(edge)
	var half: float = world_size / 2.0 - 1.5
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:  # the sea side has shore walls
		var wall := BoxShape3D.new()
		wall.size = Vector3(world_size if side.x == 0.0 else 0.4, 40.0, world_size if side.y == 0.0 else 0.4)
		add_shape(edge, wall, Vector3(side.x * half, 15.0, side.y * half))


## A red-and-white lighthouse on the headland; its beam sweeps around at night.
func _add_lighthouse() -> void:
	var base := Vector3(HEADLAND.x + 1.0, height_at(HEADLAND.x + 1.0, HEADLAND.y - 2.0) - 0.2, HEADLAND.y - 2.0)
	var tower := StaticBody3D.new()
	tower.name = "Lighthouse"
	tower.position = base
	add_child(tower)
	var stripes := 6
	var stripe_height := 1.4
	for i: int in stripes:
		var bottom_radius: float = lerpf(1.6, 1.05, float(i) / stripes)
		var top_radius: float = lerpf(1.6, 1.05, float(i + 1) / stripes)
		var color := Color("f2efe8") if i % 2 == 0 else Color("c8423b")
		add_visual(tower, LowPoly.cylinder(top_radius, bottom_radius, stripe_height, 10), LowPoly.solid_material(color),
			Vector3(0.0, stripe_height * (i + 0.5), 0.0))
	var top: float = stripes * stripe_height
	add_visual(tower, LowPoly.cylinder(1.35, 1.35, 0.2, 10), LowPoly.solid_material(Color("3a3a3e")), Vector3(0.0, top + 0.1, 0.0))
	var lamp_material := StandardMaterial3D.new()
	lamp_material.albedo_color = Color("fff1b0")
	lamp_material.emission_enabled = true
	lamp_material.emission = Color("ffe48a")
	lamp_material.emission_energy_multiplier = 2.0
	_lighthouse_lamp = add_visual(tower, LowPoly.cylinder(0.75, 0.75, 1.0, 8), lamp_material, Vector3(0.0, top + 0.7, 0.0))
	add_visual(tower, LowPoly.cone(1.0, 0.9, 10), LowPoly.solid_material(Color("c8423b")), Vector3(0.0, top + 1.65, 0.0))
	add_shape(tower, cylinder_shape(1.6, top), Vector3(0.0, top / 2.0, 0.0))
	# The beam: a long, faint cone of light that turns (only shown at night).
	var beam_material := StandardMaterial3D.new()
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.albedo_color = Color(1.0, 0.95, 0.7, 0.18)
	beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_material.disable_fog = true
	_lighthouse_beam = MeshInstance3D.new()
	_lighthouse_beam.name = "Beam"
	var cone := LowPoly.cone(2.5, 26.0, 8)
	_lighthouse_beam.mesh = cone
	_lighthouse_beam.material_override = beam_material
	_lighthouse_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lighthouse_beam.position = Vector3(0.0, top + 0.7, 0.0)
	tower.add_child(_lighthouse_beam)
	# The cone points up; tip it over so it points out sideways from the lamp, then spin it.
	cone_pivot_fix(_lighthouse_beam)


## Moves the beam's cone so its tip sits at the lamp and it points sideways (along -Z of the beam node).
func cone_pivot_fix(beam: MeshInstance3D) -> void:
	var holder := Node3D.new()
	holder.name = "BeamHolder"
	holder.position = beam.position
	beam.get_parent().add_child(holder)
	beam.get_parent().remove_child(beam)
	holder.add_child(beam)
	beam.position = Vector3(0.0, 0.0, -13.0)
	beam.rotation = Vector3(PI / 2.0, 0.0, 0.0)  # the tip (top of the cone) at the lamp
	_lighthouse_beam = beam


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
	while placed < ROCK_COUNT and tries < 5000:
		tries += 1
		var angle: float = _rng.randf() * TAU
		var spot: Vector2 = HEADLAND + Vector2(sin(angle), cos(angle)) * _rng.randf_range(4.0, HEADLAND_RADIUS * 1.2)
		var ground_y: float = height_at(spot.x, spot.y)
		if ground_y < -1.5 or spot.distance_to(Vector2(HEADLAND.x + 1.0, HEADLAND.y - 2.0)) < 3.0 \
				or spot.distance_to(_rocky_point()) < 2.5:
			continue
		var size: float = _rng.randf_range(0.6, 1.8)
		var position := Vector3(spot.x, ground_y, spot.y)
		rocks.multimesh.set_instance_transform(placed, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.7, size)), position))
		var grey: float = _rng.randf_range(0.42, 0.58)
		rocks.multimesh.set_instance_color(placed, Color(grey, grey * 1.03, grey * 1.02))
		var shape := SphereShape3D.new()
		shape.radius = 0.4 * size
		add_shape(bodies, shape, position)
		placed += 1
	rocks.multimesh.visible_instance_count = placed


func _add_dune_grass() -> void:
	var grass := LowPoly.multimesh(LowPoly.cone(0.06, 0.6, 3), DUNE_GRASS_COUNT)
	grass.name = "DuneGrass"
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)
	var half: float = world_size / 2.0 - 1.0
	var placed := 0
	var tries := 0
	while placed < DUNE_GRASS_COUNT and tries < 30000:
		tries += 1
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var inland: float = spot.y - shore_z(spot.x)
		if inland < 8.0 or (inland < 12.0 and _rng.randf() < 0.7) or _near_landmark(spot) \
				or spot.distance_to(HEADLAND) < HEADLAND_RADIUS or on_path(spot, 0.3):
			continue
		var size: float = _rng.randf_range(0.6, 1.4)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.2, 0.2))
		grass.multimesh.set_instance_transform(placed, Transform3D(basis.scaled(Vector3.ONE * size),
			Vector3(spot.x, height_at(spot.x, spot.y) + 0.28 * size, spot.y)))
		grass.multimesh.set_instance_color(placed, Color("b7bd7a").lerp(Color("8fa35e"), _rng.randf()))
		placed += 1
	grass.multimesh.visible_instance_count = placed


## Two little beach huts in bright colours behind the beach.
func _add_beach_huts() -> void:
	var huts := StaticBody3D.new()
	huts.name = "BeachHuts"
	add_child(huts)
	var colors: Array[Color] = [Color("4f8fc4"), Color("e0a23c")]
	for i: int in 2:
		var x: float = -24.0 + i * 3.4
		var z: float = shore_z(x) + 11.0
		var ground_y: float = height_at(x, z)
		var walls := BoxMesh.new()
		walls.size = Vector3(2.4, 2.2, 2.2)
		add_visual(huts, walls, LowPoly.planks_material(colors[i]), Vector3(x, ground_y + 1.0, z))
		var door := BoxMesh.new()
		door.size = Vector3(0.8, 1.5, 0.05)
		add_visual(huts, door, LowPoly.solid_material(Color("f2efe8")), Vector3(x, ground_y + 0.75, z - 1.12))
		var roof := add_visual(huts, LowPoly.flat_shaded(LowPoly.cone(1.9, 1.0, 4)), LowPoly.solid_material(Color("8c3b33")),
			Vector3(x, ground_y + 2.6, z))
		roof.rotation.y = PI / 4.0
		var shape := BoxShape3D.new()
		shape.size = walls.size
		add_shape(huts, shape, Vector3(x, ground_y + 1.0, z))


## A few white gulls circling over the pier (scenery only).
func _add_gulls() -> void:
	var white := LowPoly.solid_material(Color("f4f5f2"))
	var grey := LowPoly.solid_material(Color("9aa3a8"))
	for i: int in GULL_COUNT:
		var gull := Node3D.new()
		gull.name = "Gull_%d" % i
		var body := BoxMesh.new()
		body.size = Vector3(0.18, 0.16, 0.5)
		add_visual(gull, body, white, Vector3.ZERO)
		for side: float in [-1.0, 1.0]:
			var wing := MeshInstance3D.new()
			var wing_mesh := BoxMesh.new()
			wing_mesh.size = Vector3(0.6, 0.03, 0.22)
			wing.mesh = wing_mesh
			wing.material_override = grey if i % 2 == 0 else white
			wing.position = Vector3(side * 0.35, 0.03, 0.0)
			wing.name = "Wing" + ("L" if side < 0.0 else "R")
			gull.add_child(wing)
		gull.scale = Vector3.ONE * 1.5  # bigger than life so they read at the low resolution
		gull.set_meta("radius", _rng.randf_range(5.0, 11.0))
		gull.set_meta("height", _rng.randf_range(6.0, 11.0))
		gull.set_meta("speed", _rng.randf_range(0.25, 0.45) * (1.0 if i % 2 == 0 else -1.0))
		gull.set_meta("phase", _rng.randf() * TAU)
		add_child(gull)
		_gulls.append(gull)


func _process(delta: float) -> void:
	_gull_time += delta
	var center := Vector3(PIER_X, 0.0, shore_z(PIER_X) - PIER_LENGTH * 0.6)
	for gull: Node3D in _gulls:
		var angle: float = gull.get_meta("phase") + _gull_time * float(gull.get_meta("speed"))
		var radius: float = gull.get_meta("radius")
		gull.position = center + Vector3(sin(angle) * radius, float(gull.get_meta("height")) + sin(_gull_time * 0.7 + radius) * 0.6, cos(angle) * radius)
		var heading: float = angle + (PI / 2.0 if float(gull.get_meta("speed")) > 0.0 else -PI / 2.0)
		gull.rotation = Vector3(0.0, heading + PI, sin(_gull_time * 0.5) * 0.25)
		var flap: float = sin(_gull_time * 6.0 + radius) * 0.5
		(gull.get_node("WingL") as Node3D).rotation.z = flap
		(gull.get_node("WingR") as Node3D).rotation.z = -flap
	# The lighthouse beam turns and shows only in the dark.
	if _lighthouse_beam != null:
		var holder := _lighthouse_beam.get_parent() as Node3D
		holder.rotation.y += delta * 0.6
		var hour: float = GameSession.authority.clock.time_of_day if GameSession.authority != null else 12.0
		_lighthouse_beam.visible = hour < 6.0 or hour > 19.5


## The tip of the headland, where the rocky point fishing spot is.
func _rocky_point() -> Vector2:
	return HEADLAND + Vector2(-5.5, -4.5)


func _add_fishing_spots() -> void:
	var end_z: float = shore_z(PIER_X) + 1.0 - PIER_LENGTH
	add_fishing_spot(&"pier_end", Vector3(PIER_X, PIER_DECK_TOP + 1.0, end_z - PLATFORM_SIZE.y / 2.0),
		Vector3(PLATFORM_SIZE.x, 2.0, PLATFORM_SIZE.y), 0.0)
	add_fishing_spot(&"pier_middle", Vector3(PIER_X, PIER_DECK_TOP + 1.0, end_z + PIER_LENGTH * 0.45),
		Vector3(PIER_WIDTH, 2.0, PIER_LENGTH * 0.5), 0.0)
	for entry: Array in [[&"west_beach", -20.0], [&"east_beach", 8.0]]:
		var x: float = entry[1]
		var z: float = shore_z(x) + 1.2
		add_fishing_spot(entry[0], Vector3(x, height_at(x, z) + 1.0, z), Vector3(6.0, 2.5, 3.0), 0.0)
	var point := _rocky_point()
	var toward_sea := (point - HEADLAND).normalized()
	add_fishing_spot(&"rocky_point", Vector3(point.x, height_at(point.x, point.y) + 1.0, point.y),
		Vector3(4.0, 2.5, 3.0), atan2(toward_sea.x, toward_sea.y))


## Keeps grass off the stall, the huts, the logs, the stone piles and the signpost.
func _near_landmark(spot: Vector2) -> bool:
	if spot.distance_to(STALL_SPOT) < 3.5 or absf(spot.x - PIER_X) < 2.5 and spot.y < shore_z(PIER_X) + 7.0:
		return true
	for x: float in STONE_PILE_XS:
		if spot.distance_to(Vector2(x, shore_z(x) + 1.4)) < 1.8:
			return true
	if spot.x < -20.0 and spot.x > -27.0 and absf(spot.y - (shore_z(spot.x) + 11.0)) < 2.5:
		return true  # the huts
	return spot.distance_to(Vector2(PIER_X + 4.5, shore_z(PIER_X + 4.5) + 13.0)) < 2.0
