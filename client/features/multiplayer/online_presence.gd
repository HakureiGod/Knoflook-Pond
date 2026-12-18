class_name OnlinePresence
extends Node3D
## Online play inside a location: sends where the local player is (about 10 times a second while
## moving, once a second while still), and draws the other players: a capsule in their colour
## with their name above it. Others are drawn 0.1 s in the past, between the last two positions
## the server sent, so their movement looks smooth.
##
## GameWorld adds this only while online; offline the authority never sends other players.

const SEND_INTERVAL := 0.1
const IDLE_SEND_INTERVAL := 1.0
## How far behind the newest position others are drawn, in seconds.
const INTERPOLATION_DELAY := 0.1
## Snapshots kept per player.
const MAX_SNAPSHOTS := 8
## One colour per palette index sent by the server (COLOR_COUNT there).
const PALETTE: Array[Color] = [
	Color("e07a5f"), Color("81b29a"), Color("f2cc8f"), Color("6d9dc5"),
	Color("b388eb"), Color("f28fad"), Color("9bc53d"), Color("e9c46a"),
]

var _player: Player
var _send_timer := 0.0
var _last_sent_position := Vector3.INF
var _last_sent_yaw := 0.0
## id -> {"node": Node3D, "visual": Node3D, "snapshots": Array of [time, position, yaw]}
var _others: Dictionary[String, Dictionary] = {}


func setup(player: Player) -> void:
	_player = player
	var authority := GameSession.authority
	authority.other_player_added.connect(_on_added)
	authority.other_player_changed.connect(_on_changed)
	authority.other_player_removed.connect(_on_removed)
	authority.position_corrected.connect(_on_position_corrected)
	var already_here := authority.other_players()
	for id: String in already_here:
		_on_added(id, already_here[id])


func _process(delta: float) -> void:
	_send_position(delta)
	var render_time := _now() - INTERPOLATION_DELAY
	for id: String in _others:
		_place(_others[id], render_time)


func other_count() -> int:
	return _others.size()


func _send_position(delta: float) -> void:
	if _player == null:
		return
	_send_timer -= delta
	var position := _player.global_position
	var yaw := _player.visual_root().rotation.y
	var moved := position.distance_to(_last_sent_position) > 0.02 or absf(angle_difference(yaw, _last_sent_yaw)) > 0.05
	if _send_timer <= 0.0 and (moved or _send_timer <= SEND_INTERVAL - IDLE_SEND_INTERVAL):
		_send_timer = SEND_INTERVAL
		_last_sent_position = position
		_last_sent_yaw = yaw
		GameSession.authority.report_position(position, yaw)


func _on_added(id: String, data: Dictionary) -> void:
	if _others.has(id):
		return
	var node := Node3D.new()
	node.name = "Remote_%s" % id
	add_child(node)
	var visual := Node3D.new()
	node.add_child(visual)
	var color: Color = PALETTE[int(data.get("color", 0)) % PALETTE.size()]
	_add_mesh(visual, _capsule(), color, Vector3(0, 0.7, 0))
	var eye := BoxMesh.new()
	eye.size = Vector3(0.07, 0.1, 0.05)
	_add_mesh(visual, eye, Color("1f1f24"), Vector3(-0.1, 1.12, -0.28))
	_add_mesh(visual, eye, Color("1f1f24"), Vector3(0.1, 1.12, -0.28))
	_add_mesh(visual, LowPoly.cone(0.24, 0.3, 6), color.darkened(0.45), Vector3(0, 1.52, 0))
	var label := Label3D.new()
	label.text = str(data.get("name", "?"))
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.0045
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 1.95, 0)
	node.add_child(label)
	var entry := {"node": node, "visual": visual, "snapshots": []}
	_others[id] = entry
	_add_snapshot(entry, data)
	_place(entry, _now())


func _on_changed(id: String, data: Dictionary) -> void:
	if _others.has(id):
		_add_snapshot(_others[id], data)


func _on_removed(id: String) -> void:
	if _others.has(id):
		(_others[id].node as Node3D).queue_free()
		_others.erase(id)


func _on_position_corrected(position: Vector3) -> void:
	if _player != null:
		_player.global_position = position
		_player.velocity = Vector3.ZERO
		_last_sent_position = position


func _add_snapshot(entry: Dictionary, data: Dictionary) -> void:
	var position := Vector3(float(data.get("x", 0)), float(data.get("y", 0)), float(data.get("z", 0)))
	var snapshots: Array = entry.snapshots
	snapshots.append([_now(), position, float(data.get("yaw", 0))])
	while snapshots.size() > MAX_SNAPSHOTS:
		snapshots.pop_front()


## Puts a remote player where they were at `time`, between the two snapshots around it.
func _place(entry: Dictionary, time: float) -> void:
	var snapshots: Array = entry.snapshots
	if snapshots.is_empty():
		return
	var node: Node3D = entry.node
	var visual: Node3D = entry.visual
	var newest: Array = snapshots.back()
	if snapshots.size() == 1 or time >= newest[0]:
		node.position = newest[1]
		visual.rotation.y = newest[2]
		return
	for i: int in range(snapshots.size() - 1, 0, -1):
		var after: Array = snapshots[i]
		var before: Array = snapshots[i - 1]
		if time >= before[0]:
			var t := clampf((time - before[0]) / maxf(after[0] - before[0], 0.001), 0.0, 1.0)
			node.position = (before[1] as Vector3).lerp(after[1], t)
			visual.rotation.y = lerp_angle(before[2], after[2], t)
			return
	node.position = snapshots[0][1]
	visual.rotation.y = snapshots[0][2]


func _capsule() -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.4
	mesh.radial_segments = 8
	mesh.rings = 2
	return mesh


func _add_mesh(parent: Node3D, mesh: Mesh, color: Color, position: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.solid_material(color)
	instance.position = position
	parent.add_child(instance)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
