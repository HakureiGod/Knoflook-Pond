class_name SkippingStone
extends Node3D
## One thrown stone, flying out over the water and skipping with shrinking hops. Each touch leaves
## a ring and a plip; the last one sinks with a plunk. If a hop would land on dry ground (the far
## shore), the stone stops there. Only a show: the authority already counted the skips. Frees
## itself when done.

const FIRST_HOP := 3.0
const HOP_SHRINK := 0.82
const FIRST_SKIP := 2.4
const RING_SECONDS := 1.3

var _segments: Array[Dictionary] = []  # {from, to, height, seconds, splash: StringName}
var _segment := 0
var _t := 0.0
var _stone: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _sink_t := -1.0
var _wildlife: Wildlife


## Plans the flight. `hand` is where it leaves the hand; `water` decides where it can touch down.
func throw(hand: Vector3, direction: Vector3, skips: int, water: WaterMap, wildlife: Wildlife) -> void:
	_wildlife = wildlife
	_stone = Wildlife.mesh(self, LowPoly.cylinder(0.09, 0.11, 0.035, 7), Color("9aa1a6"), Vector3.ZERO)
	_stone.scale = Vector3.ONE * 1.5  # bigger than life so it reads at the low resolution
	_stone.global_position = hand
	var first := hand + direction * FIRST_HOP
	var y := HighWater.surface_at(get_world_3d(), first.x, first.z, WaterMap.WATER_Y) + 0.02
	var at := hand
	var hop := FIRST_HOP
	var height := 0.9
	for touch: int in skips + 1:
		var next := Vector3(at.x, y, at.z) + direction * hop
		var on_water := water == null or water.is_water(next.x, next.z)
		var splash: StringName = &"skip" if touch < skips else &"plunk"
		if not on_water:
			next.y = wildlife.ground_height(next.x, next.z, y) + 0.03 if wildlife != null else y
			splash = &""
		_segments.append({"from": at, "to": next, "height": height, "seconds": 0.1 + hop * 0.09, "splash": splash})
		if not on_water:
			break
		at = next
		hop = FIRST_SKIP * pow(HOP_SHRINK, touch)
		height = 0.45 * pow(0.85, touch)


func _process(delta: float) -> void:
	for ring: MeshInstance3D in _rings.duplicate():
		var age: float = ring.get_meta("age") + delta / RING_SECONDS
		ring.set_meta("age", age)
		ring.scale = Vector3.ONE * (0.1 + age * 0.5)
		(ring.material_override as StandardMaterial3D).albedo_color.a = 0.6 * (1.0 - age)
		if age >= 1.0:
			_rings.erase(ring)
			ring.queue_free()
	if _segment < _segments.size():
		var seg := _segments[_segment]
		_t += delta / float(seg.seconds)
		var t := minf(_t, 1.0)
		var from: Vector3 = seg.from
		var to: Vector3 = seg.to
		_stone.global_position = from.lerp(to, t) + Vector3(0, sin(t * PI) * float(seg.height), 0)
		_stone.rotation.y += delta * 18.0  # spinning
		if _t >= 1.0:
			_t = 0.0
			_segment += 1
			var splash: StringName = seg.splash
			if not splash.is_empty():
				_splash(to, splash)
			if splash == &"plunk":
				_sink_t = 0.0
			elif splash.is_empty():
				_sink_t = 0.0  # resting on the shore: fade out
	elif _sink_t >= 0.0:
		_sink_t += delta
		_stone.position.y -= delta * 0.3
		_stone.transparency = minf(_sink_t / 0.6, 1.0)
		if _sink_t >= 0.6:
			_stone.visible = false
	if _segment >= _segments.size() and _rings.is_empty() and (_sink_t < 0.0 or _sink_t >= 0.6):
		queue_free()


func _splash(at: Vector3, sound_name: StringName) -> void:
	if _wildlife != null:
		_wildlife.sound_at(sound_name, at, 0.9)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 16
	torus.ring_segments = 3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.85, 0.92, 0.95, 0.6)
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta("age", 0.0)
	add_child(ring)
	ring.global_position = at
	ring.scale = Vector3.ONE * 0.1
	_rings.append(ring)
