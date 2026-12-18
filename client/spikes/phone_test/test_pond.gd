class_name TestPond
extends Node3D
## Milestone 0 rendering test: a small low-poly pond at sunset, built entirely from code.
##
## Measures what the art style costs on real hardware (phone, browser, PC).
## Repeated objects (trees, rocks, grass) use MultiMesh: one draw call per kind, however many.
## Throwaway: this folder is deleted after Milestone 0.

const WORLD_SIZE := 60.0
const GRID_CELLS := 40
const POND_RADIUS := 9.0
const TREE_COUNT := 120
const ROCK_COUNT := 40
const GRASS_COUNT := 1200
const ORBIT_RADIUS := 17.0
const ORBIT_HEIGHT := 6.5
const ORBIT_SECONDS := 60.0

const WATER_SHADER: Shader = preload("res://spikes/phone_test/water.gdshader")

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _camera: Camera3D
var _sun: DirectionalLight3D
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
	_add_campfire()
	_add_camera()


func _process(delta: float) -> void:
	_time += delta
	var angle: float = _time / ORBIT_SECONDS * TAU
	_camera.position = Vector3(cos(angle) * ORBIT_RADIUS, ORBIT_HEIGHT, sin(angle) * ORBIT_RADIUS)
	_camera.look_at(Vector3(0.0, 0.5, 0.0))
	_fire_light.light_energy = 1.8 + sin(_time * 13.0) * 0.15 + sin(_time * 7.3) * 0.1


func set_shadows(enabled: bool) -> void:
	_sun.shadow_enabled = enabled


func shadows_enabled() -> bool:
	return _sun.shadow_enabled


## Ground height at a point: gentle noise hills with a bowl for the pond.
func height_at(x: float, z: float) -> float:
	var height: float = 0.35 + _noise.get_noise_2d(x, z) * 0.8
	var bowl_radius: float = POND_RADIUS + 2.0
	var distance: float = Vector2(x, z).length()
	if distance < bowl_radius:
		var t: float = 1.0 - distance / bowl_radius
		height = lerpf(height, -1.6, smoothstep(0.0, 0.6, t))
	return height


# --- World pieces ---------------------------------------------------------------------------

func _add_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("4b5a8c")
	sky_material.sky_horizon_color = Color("f0a462")
	sky_material.ground_horizon_color = Color("d08c5c")
	sky_material.ground_bottom_color = Color("3b3242")
	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("d9987a")
	environment.fog_density = 0.01
	environment.fog_sky_affect = 0.25

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-16.0, -40.0, 0.0)
	_sun.light_color = Color("ffd2a6")
	_sun.light_energy = 0.95
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 45.0
	add_child(_sun)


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
			_add_flat_triangle(st, a, b, c, _ground_color(a, b, c))
			_add_flat_triangle(st, a, c, d, _ground_color(a, c, d))
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = _vertex_color_material()
	add_child(ground)


func _add_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(POND_RADIUS * 2.4, POND_RADIUS * 2.4)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _add_trees() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.18
	trunk_mesh.height = 1.2
	trunk_mesh.radial_segments = 5
	trunk_mesh.rings = 0
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.0
	crown_mesh.bottom_radius = 1.1
	crown_mesh.height = 2.6
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 0

	var trunks := _add_multimesh(trunk_mesh, TREE_COUNT)
	var crowns := _add_multimesh(crown_mesh, TREE_COUNT)
	var greens: Array[Color] = [Color("2f6b45"), Color("3c7d4a"), Color("27594a"), Color("4a8a3f")]
	var half: float = WORLD_SIZE / 2.0 - 2.0
	var placed: int = 0
	while placed < TREE_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		if spot.length() < POND_RADIUS + 3.5:
			continue
		var ground_y: float = height_at(spot.x, spot.y)
		var size: float = _rng.randf_range(0.8, 1.5)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		trunks.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 0.6 * size, spot.y)))
		trunks.multimesh.set_instance_color(placed, Color("6b4a32"))
		crowns.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 2.5 * size, spot.y)))
		var crown_color: Color = Color("c8743a") if _rng.randf() < 0.1 else greens[_rng.randi() % greens.size()]
		crowns.multimesh.set_instance_color(placed, crown_color)
		placed += 1


func _add_rocks() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.5
	rock_mesh.height = 0.7
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	var rocks := _add_multimesh(rock_mesh, ROCK_COUNT)
	for i: int in ROCK_COUNT:
		# Half the rocks line the shore, the rest are scattered.
		var angle: float = _rng.randf() * TAU
		var distance: float = POND_RADIUS + _rng.randf_range(-0.5, 1.5) if i % 2 == 0 else _rng.randf_range(POND_RADIUS + 3.0, WORLD_SIZE / 2.0 - 2.0)
		var spot := Vector2(cos(angle), sin(angle)) * distance
		var size: float = _rng.randf_range(0.5, 1.6)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.8, size))
		rocks.multimesh.set_instance_transform(i, Transform3D(basis, Vector3(spot.x, height_at(spot.x, spot.y), spot.y)))
		var grey: float = _rng.randf_range(0.45, 0.62)
		rocks.multimesh.set_instance_color(i, Color(grey, grey, grey * 1.05))


func _add_grass() -> void:
	var tuft_mesh := CylinderMesh.new()
	tuft_mesh.top_radius = 0.0
	tuft_mesh.bottom_radius = 0.09
	tuft_mesh.height = 0.4
	tuft_mesh.radial_segments = 3
	tuft_mesh.rings = 0
	var grass := _add_multimesh(tuft_mesh, GRASS_COUNT)
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half: float = WORLD_SIZE / 2.0 - 1.0
	var placed: int = 0
	while placed < GRASS_COUNT:
		var spot := Vector2(_rng.randf_range(-half, half), _rng.randf_range(-half, half))
		var ground_y: float = height_at(spot.x, spot.y)
		if ground_y < 0.15:
			continue
		var size: float = _rng.randf_range(0.7, 1.4)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		grass.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(spot.x, ground_y + 0.2 * size, spot.y)))
		grass.multimesh.set_instance_color(placed, Color("5f9a45").lerp(Color("a8b84e"), _rng.randf()))
		placed += 1


func _add_pier() -> void:
	var wood := _solid_material(Color("8a6240"))
	var shore_z: float = POND_RADIUS + 1.5
	var deck_length: float = 5.5
	var deck := MeshInstance3D.new()
	var deck_mesh := BoxMesh.new()
	deck_mesh.size = Vector3(1.6, 0.12, deck_length)
	deck.mesh = deck_mesh
	deck.material_override = wood
	deck.position = Vector3(0.0, 0.3, shore_z - deck_length / 2.0)
	add_child(deck)
	for z: float in [shore_z - 1.5, shore_z - deck_length + 0.3]:
		for x: float in [-0.7, 0.7]:
			var post := MeshInstance3D.new()
			var post_mesh := CylinderMesh.new()
			post_mesh.top_radius = 0.08
			post_mesh.bottom_radius = 0.08
			post_mesh.height = 2.0
			post_mesh.radial_segments = 5
			post_mesh.rings = 0
			post.mesh = post_mesh
			post.material_override = wood
			post.position = Vector3(x, -0.6, z)
			add_child(post)
	# A capsule the size of a player, for scale.
	var player := MeshInstance3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.1
	body.radial_segments = 6
	body.rings = 2
	player.mesh = body
	player.material_override = _solid_material(Color("e8d9a8"))
	player.position = Vector3(0.0, 0.9, shore_z - deck_length + 0.6)
	add_child(player)


func _add_campfire() -> void:
	var spot := Vector2(-POND_RADIUS - 2.5, 3.0)
	var ground_y: float = height_at(spot.x, spot.y)
	var flame := MeshInstance3D.new()
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.0
	flame_mesh.bottom_radius = 0.35
	flame_mesh.height = 0.8
	flame_mesh.radial_segments = 5
	flame_mesh.rings = 0
	flame.mesh = flame_mesh
	var flame_material := StandardMaterial3D.new()
	flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_material.albedo_color = Color("ffb347")
	flame.material_override = flame_material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = Vector3(spot.x, ground_y + 0.4, spot.y)
	add_child(flame)

	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color("ff9a4a")
	_fire_light.omni_range = 7.0
	_fire_light.position = Vector3(spot.x, ground_y + 1.0, spot.y)
	add_child(_fire_light)


func _add_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 90.0
	add_child(_camera)


# --- Helpers --------------------------------------------------------------------------------

func _ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func _ground_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var y: float = (a.y + b.y + c.y) / 3.0
	if y < -0.2:
		return Color("5b6b4e")  # pond bed
	if y < 0.22:
		return Color("c9b07a")  # sandy shore
	var center := (a + b + c) / 3.0
	var variation: float = _noise.get_noise_2d(center.x * 3.0, center.z * 3.0) * 0.5 + 0.5
	return Color("4f8a3e").lerp(Color("78a44a"), variation)


## Adds one triangle with its own face normal, which gives the faceted low-poly look.
func _add_flat_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for point: Vector3 in [a, b, c]:
		st.set_color(color)
		st.set_normal(normal)
		st.add_vertex(point)


## Copies a mesh so every triangle has its own face normal (faceted instead of smooth).
func _flat_shaded(source: Mesh) -> ArrayMesh:
	var arrays: Array = source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[i]]
		var b: Vector3 = vertices[indices[i + 1]]
		var c: Vector3 = vertices[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		for point: Vector3 in [a, b, c]:
			st.set_normal(normal)
			st.add_vertex(point)
	return st.commit()


func _add_multimesh(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _flat_shaded(mesh)
	multimesh.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = _vertex_color_material()
	add_child(instance)
	return instance


func _vertex_color_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	return material


func _solid_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
