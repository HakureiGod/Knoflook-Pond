extends Control
## Milestone 1, step 1: a test field for the player and camera.
## Ramps (20°, 35°, 50°: the last is too steep to walk up), steps, platforms to jump on,
## and pillars and trees to check that the camera never clips through them.
## Throwaway: replaced by the forest pond in step 2.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const PLAYER_SCENE: PackedScene = preload("res://features/player/player.tscn")
const CAMERA_SCENE: PackedScene = preload("res://features/camera/follow_camera.tscn")

@onready var _pixels: PixelViewport = %PixelViewport
@onready var _back_button: Button = %BackButton

var _world := Node3D.new()


func _ready() -> void:
	_back_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(BOOT_SCENE))
	_world.name = "World"
	_pixels.add_world(_world)
	_add_environment()
	_add_box("Ground", Vector3(60, 1, 60), Vector3(0, -0.5, 0), Color("6f9a4e"))
	_add_ramps()
	_add_steps()
	_add_platforms()
	_add_obstacles()

	var player: Player = PLAYER_SCENE.instantiate()
	player.position = Vector3(0, 0.1, 8)
	_world.add_child(player)
	var camera: FollowCamera = CAMERA_SCENE.instantiate()
	camera.target = player
	_world.add_child(camera)


func _add_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("5d86c4")
	sky_material.sky_horizon_color = Color("c9dde8")
	sky_material.ground_horizon_color = Color("b9c9a8")
	sky_material.ground_bottom_color = Color("4a5a3e")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# Lighting values tuned for the Compatibility renderer: see docs/decisions/0004.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a8bccc")
	environment.ambient_light_energy = 0.25
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("c9dde8")
	environment.fog_density = 0.004
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_world.add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	_world.add_child(sun)


func _add_ramps() -> void:
	var x := -12.0
	for angle: float in [20.0, 35.0, 50.0]:
		var ramp := _add_box("Ramp%d" % int(angle), Vector3(3, 0.4, 8), Vector3(x, 1.2, -4), Color("c9b07a"))
		ramp.rotation_degrees.x = angle
		x += 4.0


func _add_steps() -> void:
	# Heights 0.15, 0.3, 0.45 m: shows which ledges the rounded capsule walks onto and which need a jump.
	var z := -2.0
	for i: int in 3:
		var height: float = 0.15 * (i + 1)
		_add_box("Step%d" % i, Vector3(3, height, 1.2), Vector3(6, height / 2.0, z), Color("9a8a70"))
		z -= 1.2


func _add_platforms() -> void:
	_add_box("PlatformLow", Vector3(2.5, 0.8, 2.5), Vector3(11, 0.4, 2), Color("8a6240"))
	_add_box("PlatformHigh", Vector3(2.5, 1.4, 2.5), Vector3(11, 0.7, -2), Color("8a6240"))
	_add_box("PlatformTop", Vector3(2.5, 2.0, 2.5), Vector3(11, 1.0, -6), Color("8a6240"))


func _add_obstacles() -> void:
	for spot: Vector3 in [Vector3(-4, 0, 10), Vector3(4, 0, 12), Vector3(0, 0, 16)]:
		_add_box("Pillar", Vector3(1, 4, 1), spot + Vector3(0, 2, 0), Color("a0a4a8"))
	for spot: Vector3 in [Vector3(-8, 0, 14), Vector3(8, 0, 16), Vector3(-2, 0, 20), Vector3(12, 0, 10)]:
		_add_tree(spot)


func _add_tree(spot: Vector3) -> void:
	var tree := StaticBody3D.new()
	tree.name = "Tree"
	tree.position = spot
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.15
	trunk.bottom_radius = 0.22
	trunk.height = 1.5
	trunk.radial_segments = 6
	trunk.rings = 0
	_add_mesh(tree, trunk, Vector3(0, 0.75, 0), Color("6b4a32"))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.4
	crown.height = 3.2
	crown.radial_segments = 6
	crown.rings = 0
	_add_mesh(tree, crown, Vector3(0, 3.1, 0), Color("3c7d4a"))
	var shape := CylinderShape3D.new()
	shape.radius = 0.25
	shape.height = 4.7
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, 2.35, 0)
	tree.add_child(collision)
	_world.add_child(tree)


## Adds a solid, visible box with matching collision. Returns its body so it can be rotated.
func _add_box(box_name: String, size: Vector3, center: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = center
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(body, mesh, Vector3.ZERO, color)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_world.add_child(body)
	return body


func _add_mesh(parent: Node3D, mesh: Mesh, offset: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	parent.add_child(instance)
