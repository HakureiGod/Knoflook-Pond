class_name PropLayer
extends Node3D
## Shows the props that are out in this place (GameSession.authority.placed_props): builds each
## one's look, lets anyone sit in a deck chair, lets the owner pick their own props up with E, and
## turns prop lights up at night and makes campfires flicker. GameWorld adds one per location and
## calls `connect_seat` so sitting works like any other seat.

## GameWorld connects seats (sit on E) through this.
signal seat_added(seat: Seat)

var _nodes: Dictionary = {}  # key -> Node3D
var _time := 0.0
var _player: Player


func setup(player: Player) -> void:
	_player = player
	GameSession.authority.props_changed.connect(_sync)
	_sync()


## Where a prop goes when the player puts it down: a little in front of them, turned their way.
static func spot_in_front(player: Player) -> Vector3:
	var forward := player.facing()
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	return player.global_position + forward * 1.6


func _sync() -> void:
	var authority := GameSession.authority
	var wanted: Dictionary = {}
	for entry: Dictionary in authority.placed_props:
		wanted[entry.key] = entry
		if not _nodes.has(entry.key):
			_add(entry, authority.is_mine(entry))
	for key: String in _nodes.keys():
		if not wanted.has(key):
			_remove(key)


func _add(entry: Dictionary, mine: bool) -> void:
	var prop_id := StringName(str(entry.prop))
	var node := PropVisuals.build(prop_id)
	node.name = "Prop_%s" % entry.key
	add_child(node)
	var spot := Vector3(float(entry.x), 0.0, float(entry.z))
	node.global_position = Vector3(spot.x, _ground_height(spot), spot.z)
	node.rotation.y = float(entry.yaw)
	node.set_meta("prop", prop_id)
	_nodes[entry.key] = node
	var item := ContentDB.prop_catalog().item(prop_id)
	if not item.is_empty() and item.seat:
		var seat := Seat.new()
		seat.name = "Seat"
		seat.kind = Seat.Kind.BENCH
		seat.show_visual = false
		seat.position = Vector3(0.0, 0.0, -0.45)  # stand just in front, sit back into the chair
		node.add_child(seat)
		seat_added.emit(seat)
	elif mine:
		var interaction := Interactable.new()
		interaction.name = "PickUp"
		interaction.prompt = "Press E to pick up the %s" % String(item.get("name", "prop")).to_lower()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.6, 2.0, 1.6)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = Vector3(0.0, 1.0, 0.0)
		interaction.add_child(collision)
		node.add_child(interaction)
		var key: String = entry.key
		interaction.interacted.connect(func() -> void: GameSession.authority.request_pickup_prop(key))


func _remove(key: String) -> void:
	var node: Node3D = _nodes[key]
	_nodes.erase(key)
	# Someone sitting in a chair that's picked up stands up.
	if _player != null and Poses.is_sitting(_player.pose) and node.find_child("Seat", false, false) != null \
			and _player.global_position.distance_to(node.global_position) < 1.5:
		_player.set_pose(&"")
	node.queue_free()


func _ground_height(spot: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 30, 0), spot + Vector3(0, -10, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


func _process(delta: float) -> void:
	_time += delta
	var hour: float = GameSession.authority.clock.time_of_day if GameSession.authority != null else 12.0
	var night: float = 1.0 - smoothstep(6.0, 8.0, hour) + smoothstep(18.5, 20.5, hour)
	for node: Node3D in _nodes.values():
		var light := node.get_node_or_null("Light") as OmniLight3D
		if light != null:
			light.light_energy = lerpf(0.15, 1.6, clampf(night, 0.0, 1.0))
		var flames := node.get_node_or_null("Flames") as Node3D
		if flames != null:
			for i: int in flames.get_child_count():
				var flame := flames.get_child(i) as Node3D
				flame.scale = Vector3(1.0, 0.85 + 0.25 * sin(_time * (7.0 + i * 2.3) + i), 1.0)
			if light != null:
				light.light_energy *= 0.85 + 0.15 * sin(_time * 11.0)
