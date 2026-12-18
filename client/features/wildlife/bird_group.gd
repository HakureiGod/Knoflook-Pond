class_name BirdGroup
extends Node3D
## A few small birds hopping and pecking on the grass near the shore. Come within a few metres and
## they flutter up and away; later they land somewhere else. Only out while `allowed` (by day, dry).

const FLEE_DISTANCE := 3.5
const FLY_SECONDS := 2.5

var wildlife: Wildlife
var allowed := true
var _birds: Array[Dictionary] = []  # {node, hop_in, hop_t, from, to, velocity}
var _state := "away"  # away, ground, flying
var _timer := 0.0


func setup(owner_wildlife: Wildlife) -> void:
	wildlife = owner_wildlife
	for i: int in wildlife.rng.randi_range(3, 5):
		var node := _make_bird()
		node.visible = false
		add_child(node)
		_birds.append({"node": node, "hop_in": 0.0, "hop_t": 1.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "velocity": Vector3.ZERO})
	_timer = wildlife.rng.randf_range(0.5, 4.0)


func _process(delta: float) -> void:
	match _state:
		"away":
			_timer -= delta
			if _timer <= 0.0 and allowed:
				_land()
		"ground":
			if not allowed:
				_fly_off(false)
				return
			for bird: Dictionary in _birds:
				_hop(bird, delta)
				if wildlife.player != null and (bird.node as Node3D).global_position.distance_to(wildlife.player.global_position) < FLEE_DISTANCE:
					_fly_off(true)
					return
		"flying":
			_timer -= delta
			for bird: Dictionary in _birds:
				var node: Node3D = bird.node
				node.global_position += bird.velocity * delta
				bird.velocity.y += 1.5 * delta
				_flap(node, 30.0)
			if _timer <= 0.0:
				for bird: Dictionary in _birds:
					(bird.node as Node3D).visible = false
				_state = "away"
				_timer = wildlife.rng.randf_range(15.0, 35.0)


func _land() -> void:
	var spot := wildlife.random_shore_spot()
	if spot == Vector3.INF:
		_timer = 5.0
		return
	for bird: Dictionary in _birds:
		var node: Node3D = bird.node
		var offset := Vector3(wildlife.rng.randf_range(-0.8, 0.8), 0.0, wildlife.rng.randf_range(-0.8, 0.8))
		var p := spot + offset
		p.y = wildlife.ground_height(p.x, p.z, spot.y)
		node.global_position = p
		node.rotation = Vector3(0, wildlife.rng.randf() * TAU, 0)
		node.visible = true
		bird.hop_in = wildlife.rng.randf_range(0.3, 1.5)
		bird.hop_t = 1.0
		_flap(node, 0.0)
	_state = "ground"


func _hop(bird: Dictionary, delta: float) -> void:
	var node: Node3D = bird.node
	if bird.hop_t < 1.0:
		bird.hop_t = minf(bird.hop_t + delta / 0.18, 1.0)
		var p: Vector3 = (bird.from as Vector3).lerp(bird.to, bird.hop_t)
		p.y += sin(bird.hop_t * PI) * 0.08
		node.global_position = p
		return
	bird.hop_in -= delta
	node.get_child(0).rotation.x = -0.6 if fmod(bird.hop_in, 0.8) < 0.15 else 0.0  # pecking
	if bird.hop_in <= 0.0:
		bird.hop_in = wildlife.rng.randf_range(0.4, 1.6)
		var angle := wildlife.rng.randf() * TAU
		var to := node.global_position + Vector3(cos(angle), 0.0, sin(angle)) * wildlife.rng.randf_range(0.1, 0.3)
		to.y = wildlife.ground_height(to.x, to.z, node.global_position.y)
		bird.from = node.global_position
		bird.to = to
		bird.hop_t = 0.0
		node.rotation.y = atan2(-(to.x - node.global_position.x), -(to.z - node.global_position.z))


func _fly_off(startled: bool) -> void:
	_state = "flying"
	_timer = FLY_SECONDS
	var away := Vector3(wildlife.rng.randf_range(-1, 1), 0, wildlife.rng.randf_range(-1, 1))
	if wildlife.player != null and startled:
		away = (_birds[0].node as Node3D).global_position - wildlife.player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	for bird: Dictionary in _birds:
		bird.velocity = (away * wildlife.rng.randf_range(3.0, 5.0)) + Vector3(wildlife.rng.randf_range(-1, 1), 2.0, wildlife.rng.randf_range(-1, 1))
		(bird.node as Node3D).rotation.y = atan2(-away.x, -away.z)
	wildlife.sound_at(&"bird_flap", (_birds[0].node as Node3D).global_position)


func _flap(node: Node3D, speed: float) -> void:
	var angle := sin(Time.get_ticks_msec() / 1000.0 * speed) * 0.9 if speed > 0.0 else 0.0
	node.get_child(1).rotation.z = angle
	node.get_child(2).rotation.z = -angle


## A sparrow: round body with a head (child 0, tilts to peck), two wings (children 1 and 2).
func _make_bird() -> Node3D:
	var bird := Node3D.new()
	bird.name = "Bird"
	bird.scale = Vector3.ONE * 1.6  # a little bigger than life, so they read at the game's low resolution
	var color: Color = [Color("8a6a4a"), Color("7a7a82"), Color("a0703c")][wildlife.rng.randi() % 3]
	var head := Node3D.new()
	head.position = Vector3(0, 0.1, -0.05)
	bird.add_child(head)
	Wildlife.mesh(head, Wildlife.sphere(0.035, 0.07, 5), color.darkened(0.15), Vector3.ZERO)
	var beak := Wildlife.mesh(head, LowPoly.cone(0.012, 0.03, 4), Color("e0b040"), Vector3(0, 0, -0.04))
	beak.rotation.x = -PI / 2.0
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.03, 0.07, 0.01)
		bird.add_child(wing)
		Wildlife.mesh(wing, Wildlife.box(Vector3(0.07, 0.01, 0.05)), color.darkened(0.25), Vector3(side * 0.035, 0, 0))
	var body := Wildlife.mesh(bird, Wildlife.sphere(0.05, 0.08, 6), color, Vector3(0, 0.05, 0.01))
	body.scale = Vector3(1.0, 1.0, 1.3)
	return bird
