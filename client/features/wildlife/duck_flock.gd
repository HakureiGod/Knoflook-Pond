class_name DuckFlock
extends Node3D
## Ducks paddling around the open water, bobbing and quacking now and then. When bread lands in
## the water, the ducks nearby race to it and the first one there eats it.

const SPEED := 0.45
const RACE_SPEED := 1.5
const TURN_RATE := 2.5
const HEAR_BREAD := 16.0

var wildlife: Wildlife
var _ducks: Array[Dictionary] = []  # {node, target: Vector2, speed, wait, quack_in, phase}
var _food: Array[Bread] = []


func setup(owner_wildlife: Wildlife, count: int) -> void:
	wildlife = owner_wildlife
	for i: int in count:
		var start := wildlife.water.random_open_water(wildlife.rng, 1.2)
		if start == Vector2.INF:
			return
		var node := _make_duck(i == 0)
		node.position = Vector3(start.x, WaterMap.WATER_Y, start.y)
		node.rotation.y = wildlife.rng.randf() * TAU
		add_child(node)
		_ducks.append({"node": node, "target": start, "speed": SPEED, "wait": wildlife.rng.randf_range(0.0, 3.0),
			"quack_in": wildlife.rng.randf_range(8.0, 25.0), "phase": wildlife.rng.randf() * TAU})


## Bread `bread` is floating; ducks that can hear it swim over.
func food_at(bread: Bread) -> void:
	_food.append(bread)
	for duck: Dictionary in _ducks:
		var node: Node3D = duck.node
		var at := Vector2(bread.global_position.x, bread.global_position.z)
		if Vector2(node.position.x, node.position.z).distance_to(at) < HEAR_BREAD:
			duck.target = at
			duck.speed = RACE_SPEED
			duck.wait = 0.0
	if not _ducks.is_empty():
		wildlife.sound_at(&"quack", bread.global_position)


func _process(delta: float) -> void:
	for i: int in range(_food.size() - 1, -1, -1):  # forget bread that was eaten or went soggy
		if not is_instance_valid(_food[i]):
			_food.remove_at(i)
	for duck: Dictionary in _ducks:
		_update(duck, delta)


func _update(duck: Dictionary, delta: float) -> void:
	var node: Node3D = duck.node
	duck.phase += delta
	node.position.y = WaterMap.WATER_Y + sin(duck.phase * 2.2) * 0.015  # bobbing
	var here := Vector2(node.position.x, node.position.z)
	duck.quack_in -= delta
	if duck.quack_in <= 0.0:
		duck.quack_in = wildlife.rng.randf_range(12.0, 30.0)
		wildlife.sound_at(&"quack", node.position, 0.7)
	# Eat bread when it's right here.
	for bread: Bread in _food:
		if is_instance_valid(bread) and Vector2(bread.global_position.x, bread.global_position.z).distance_to(here) < 0.35:
			bread.queue_free()
			wildlife.sound_at(&"quack", node.position)
			duck.speed = SPEED
			duck.wait = wildlife.rng.randf_range(1.0, 3.0)
	if duck.wait > 0.0:
		duck.wait -= delta
		return
	var target: Vector2 = duck.target
	var to_target := target - here
	if to_target.length() < 0.2:
		_pick_target(duck)
		return
	# Turn towards the target, then paddle forwards (ducks face -Z like the characters).
	var wanted_yaw := atan2(-to_target.x, -to_target.y)
	node.rotation.y = lerp_angle(node.rotation.y, wanted_yaw, clampf(TURN_RATE * delta, 0.0, 1.0))
	var forward := Vector2(-sin(node.rotation.y), -cos(node.rotation.y))
	var step := forward * float(duck.speed) * delta
	var next := here + step
	if wildlife.water.is_water(next.x, next.y):
		node.position.x = next.x
		node.position.z = next.y
	else:
		_pick_target(duck)


func _pick_target(duck: Dictionary) -> void:
	var node: Node3D = duck.node
	var here := Vector2(node.position.x, node.position.z)
	duck.speed = SPEED
	duck.wait = wildlife.rng.randf_range(1.0, 5.0)
	for i: int in 20:
		var angle := wildlife.rng.randf() * TAU
		var candidate := here + Vector2(cos(angle), sin(angle)) * wildlife.rng.randf_range(1.5, 6.0)
		if wildlife.water.is_open_water(candidate.x, candidate.y, 0.8) and wildlife.water.water_path(here, candidate):
			duck.target = candidate
			return
	duck.target = here


## A mallard from simple shapes: brown body, tail, a green (drake) or brown head, orange bill.
func _make_duck(drake: bool) -> Node3D:
	var duck := Node3D.new()
	duck.name = "Duck"
	duck.scale = Vector3.ONE * 1.3  # a little bigger than life, so they read at the low resolution
	var body_color := Color("8a6a4a") if not drake else Color("9a8c7c")
	var body := Wildlife.mesh(duck, Wildlife.sphere(0.16, 0.2, 7), body_color, Vector3(0, 0.07, 0.02))
	body.scale = Vector3(1.0, 1.0, 1.45)
	var tail := Wildlife.mesh(duck, LowPoly.cone(0.06, 0.12, 4), body_color.darkened(0.2), Vector3(0, 0.12, 0.25))
	tail.rotation.x = PI / 2.0 + 0.5
	var head_color := Color("2f6b45") if drake else Color("7a5a3c")
	Wildlife.mesh(duck, Wildlife.sphere(0.075, 0.15, 6), head_color, Vector3(0, 0.24, -0.17))
	var bill := Wildlife.mesh(duck, Wildlife.box(Vector3(0.05, 0.025, 0.08)), Color("f0a030"), Vector3(0, 0.22, -0.26))
	bill.rotation.x = 0.1
	if drake:
		Wildlife.mesh(duck, Wildlife.box(Vector3(0.11, 0.025, 0.04)), Color("f2ede0"), Vector3(0, 0.18, -0.14))  # neck ring
	return duck
