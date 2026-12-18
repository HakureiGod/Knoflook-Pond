class_name RainEffect
extends Node3D
## Falling rain around the camera, and raindrop rings on the water. Set `target_intensity`
## (0 = dry, 1 = full rain); it fades towards it. Streaks are simple unshaded boxes, so it stays
## cheap: about 900 drops at most.

const AMOUNT := 900
const AREA := 14.0  # half-width of the box the rain falls in, metres
const HEIGHT := 10.0
const FADE_SECONDS := 6.0

## Where the rain is centred (usually the camera). Set by the game world.
var follow: Node3D
var target_intensity := 0.0
var intensity := 0.0
var _particles: CPUParticles3D
var _material := StandardMaterial3D.new()
## Water materials of the location (water.gdshader) that get raindrop rings.
var _water_materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(0.78, 0.85, 0.95, 0.0)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.02, 0.5, 0.02)
	streak.material = _material
	_particles = CPUParticles3D.new()
	_particles.name = "Drops"
	_particles.mesh = streak
	_particles.amount = AMOUNT
	_particles.lifetime = 0.8
	_particles.preprocess = 0.8
	_particles.local_coords = false
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(AREA, 0.5, AREA)
	_particles.position = Vector3(0, HEIGHT, 0)
	_particles.direction = Vector3(0.05, -1, 0)
	_particles.spread = 2.0
	_particles.gravity = Vector3.ZERO
	_particles.initial_velocity_min = 13.0
	_particles.initial_velocity_max = 15.0
	_particles.emitting = false
	add_child(_particles)


## Finds the location's water so raindrop rings can show on it.
func find_water(location: Node) -> void:
	_water_materials.clear()
	for node: Node in location.find_children("*", "MeshInstance3D", true, false):
		var material := (node as MeshInstance3D).material_override as ShaderMaterial
		if material != null and material.shader != null and material.shader.resource_path.ends_with("water.gdshader"):
			_water_materials.append(material)
	_set_water_rain(intensity)


## Shows the current intensity at once (a freshly loaded location has nothing to fade from).
func snap() -> void:
	intensity = target_intensity
	_apply()


func _process(delta: float) -> void:
	if follow != null:
		global_position = follow.global_position
	if intensity != target_intensity:
		intensity = move_toward(intensity, target_intensity, delta / FADE_SECONDS)
		_apply()


func _apply() -> void:
	_material.albedo_color.a = 0.55 * intensity
	_particles.emitting = intensity > 0.01
	_set_water_rain(intensity)


func _set_water_rain(value: float) -> void:
	for material: ShaderMaterial in _water_materials:
		material.set_shader_parameter("rain_amount", value)
