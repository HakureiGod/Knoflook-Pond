class_name Wildlife
extends Node3D
## The animals of a location: ducks on the water, birds hopping on the grass, butterflies by day,
## fireflies at night and fish that jump now and then. Each player sees their own animals (the
## server isn't involved). GameWorld adds one per location and calls throw_bread().
##
## Everything is simple shapes with a fixed budget, so it stays cheap on phones.

const DUCKS := 4
const BIRD_GROUPS := 2
const BUTTERFLIES := 6
const FIREFLIES := 24

var water: WaterMap
var player: Node3D
var rng := RandomNumberGenerator.new()
var _ducks: DuckFlock
var _birds: Array[BirdGroup] = []
var _butterflies: Array[Butterfly] = []
var _fireflies: Array[Firefly] = []
var _jumping: JumpingFish


## Fills the location with animals; `location` is used to find the ground (physics rays).
func setup(location_id: StringName, the_player: Node3D) -> void:
	rng.randomize()
	player = the_player
	water = WaterMap.load_for(location_id)
	if water == null:
		return  # no layout: no animals (nothing breaks)
	_ducks = DuckFlock.new()
	add_child(_ducks)
	_ducks.setup(self, DUCKS)
	for i: int in BIRD_GROUPS:
		var group := BirdGroup.new()
		add_child(group)
		group.setup(self)
		_birds.append(group)
	for i: int in BUTTERFLIES:
		var butterfly := Butterfly.new()
		add_child(butterfly)
		butterfly.setup(self)
		_butterflies.append(butterfly)
	for i: int in FIREFLIES:
		var firefly := Firefly.new()
		add_child(firefly)
		firefly.setup(self)
		_fireflies.append(firefly)
	_jumping = JumpingFish.new()
	add_child(_jumping)
	_jumping.setup(self)


func _process(_delta: float) -> void:
	if water == null:
		return
	var hour := GameSession.authority.clock.time_of_day
	var raining := WeatherRules.is_raining(GameSession.authority.weather)
	var day := hour >= 6.0 and hour < 19.5
	for group: BirdGroup in _birds:
		group.allowed = day and not raining
	for butterfly: Butterfly in _butterflies:
		butterfly.allowed = day and hour >= 8.0 and hour < 18.5 and not raining
	var night := hour < 5.0 or hour >= 20.5
	for firefly: Firefly in _fireflies:
		firefly.allowed = night and not raining


## Throws bread from `from` towards `towards` (flat direction); ducks come if it lands in water.
func throw_bread(from: Vector3, towards: Vector3) -> void:
	var direction := Vector3(towards.x, 0.0, towards.z).normalized()
	var landing := from + direction * 4.5
	var in_water := water != null and water.is_water(landing.x, landing.z)
	landing.y = WaterMap.WATER_Y if in_water else ground_height(landing.x, landing.z, from.y)
	var bread := Bread.new()
	add_child(bread)
	bread.throw(from + Vector3(0, 1.1, 0), landing, in_water)
	if in_water and _ducks != null:
		bread.landed.connect(func() -> void: _ducks.food_at(bread), CONNECT_ONE_SHOT)


## The ground's height at (x, z) by a ray from above; `fallback` if nothing is hit.
func ground_height(x: float, z: float, fallback := 0.0) -> float:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -10.0, z), 1)
	var hit := space.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else fallback


## A random dry spot on open ground near the shore (not on a pier, stall or rock), or Vector3.INF.
func random_shore_spot(min_from_player := 6.0) -> Vector3:
	var space := get_world_3d().direct_space_state
	for i: int in 40:
		var x := rng.randf_range(water.bounds.position.x, water.bounds.end.x)
		var z := rng.randf_range(water.bounds.position.y, water.bounds.end.y)
		if water.is_water(x, z) or not water.near_water(x, z, 7.0) or water.near_water(x, z, 1.5):
			continue
		if player != null and Vector2(x, z).distance_to(Vector2(player.global_position.x, player.global_position.z)) < min_from_player:
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -10.0, z), 1))
		if hit.is_empty() or (hit.collider as Node).name != "Ground":
			continue
		return hit.position
	return Vector3.INF


## Plays a sound from `at`, quieter the further it is from the player (silent past 25 m).
func sound_at(sound_name: StringName, at: Vector3, volume := 1.0) -> void:
	if player == null:
		return
	var distance := at.distance_to(player.global_position)
	if distance < 25.0:
		Sound.play(sound_name, volume * clampf(1.0 - distance / 25.0, 0.0, 1.0))


## A low-poly mesh helper shared by the animals.
static func mesh(parent: Node3D, shape: Mesh, color: Color, at: Vector3, glow := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = shape
	instance.material_override = LowPoly.glow_material(color) if glow else LowPoly.solid_material(color)
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func sphere(radius: float, height: float, segments := 6) -> SphereMesh:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = height
	shape.radial_segments = segments
	shape.rings = 3
	return shape


static func box(size: Vector3) -> BoxMesh:
	var shape := BoxMesh.new()
	shape.size = size
	return shape
