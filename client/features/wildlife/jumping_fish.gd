class_name JumpingFish
extends Node3D
## Now and then a fish leaps out of the open water near the player and splashes back in, leaving a
## ring on the surface.

const MIN_WAIT := 7.0
const MAX_WAIT := 18.0
const JUMP_SECONDS := 0.75

var wildlife: Wildlife
var _fish: Node3D
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D
var _wait := 4.0
var _jump_t := -1.0
var _ring_t := -1.0
var _start := Vector3.ZERO
var _direction := Vector3.FORWARD


func setup(owner_wildlife: Wildlife) -> void:
	wildlife = owner_wildlife
	_fish = Node3D.new()
	add_child(_fish)
	var body := Wildlife.mesh(_fish, Wildlife.sphere(0.07, 0.14, 6), Color("b8c4c8"), Vector3.ZERO)
	body.scale = Vector3(0.7, 1.0, 2.4)
	var tail := Wildlife.mesh(_fish, Wildlife.box(Vector3(0.01, 0.1, 0.07)), Color("8a9aa0"), Vector3(0, 0, 0.18))
	tail.rotation.x = 0.0
	_fish.visible = false
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 16
	torus.ring_segments = 3
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.albedo_color = Color(0.85, 0.92, 0.95, 0.0)
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _ring_material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func _process(delta: float) -> void:
	if _jump_t >= 0.0:
		_jump_t += delta / JUMP_SECONDS
		var t := minf(_jump_t, 1.0)
		_fish.global_position = _start + _direction * t * 1.0 + Vector3(0, sin(t * PI) * 0.55, 0)
		_fish.rotation.x = lerpf(0.9, -0.9, t)  # nose up, then nose down
		if _jump_t >= 1.0:
			_jump_t = -1.0
			_fish.visible = false
			_splash(_fish.global_position)
	if _ring_t >= 0.0:
		_ring_t += delta / 1.4
		_ring.scale = Vector3.ONE * (0.15 + _ring_t * 0.6)
		_ring_material.albedo_color.a = 0.6 * (1.0 - _ring_t)
		if _ring_t >= 1.0:
			_ring_t = -1.0
			_ring.visible = false
	_wait -= delta
	if _wait <= 0.0:
		_wait = wildlife.rng.randf_range(MIN_WAIT, MAX_WAIT)
		_jump()


func _jump() -> void:
	if wildlife.player == null:
		return
	var p := wildlife.player.global_position
	for i: int in 25:
		var angle := wildlife.rng.randf() * TAU
		var spot := Vector2(p.x, p.z) + Vector2(cos(angle), sin(angle)) * wildlife.rng.randf_range(4.0, 14.0)
		if wildlife.water.is_open_water(spot.x, spot.y, 1.5):
			var heading := wildlife.rng.randf() * TAU
			_direction = Vector3(sin(heading), 0, cos(heading))
			_start = Vector3(spot.x, WaterMap.WATER_Y - 0.05, spot.y)
			_fish.rotation.y = atan2(-_direction.x, -_direction.z) + PI
			_fish.visible = true
			_jump_t = 0.0
			_splash(_start, 0.3)
			return


func _splash(at: Vector3, volume := 0.6) -> void:
	_ring.global_position = Vector3(at.x, WaterMap.WATER_Y + 0.01, at.z)
	_ring.visible = true
	_ring_t = 0.0
	wildlife.sound_at(&"bobber_splash", at, volume)
