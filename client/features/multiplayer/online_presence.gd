class_name OnlinePresence
extends Node3D
## Online play inside a location: sends where the local player is (about 10 times a second while
## moving, once a second while still), and draws the other players: their character
## (CharacterModel) with their name above it. Others are drawn 0.1 s in the past, between the last two positions
## the server sent, so their movement looks smooth.
##
## Others' fishing shows too: their bobber on the water with a line to their hands, a "!" while a
## fish bites, the name of what they land floating above them, and a message for rare catches.
##
## GameWorld adds this only while online; offline the authority never sends other players.

const SEND_INTERVAL := 0.1
const IDLE_SEND_INTERVAL := 1.0
## How far behind the newest position others are drawn, in seconds.
const INTERPOLATION_DELAY := 0.1
## Snapshots kept per player.
const MAX_SNAPSHOTS := 8
## One colour per palette index sent by the server (COLOR_COUNT there).
## PlayerSchema.fishing values (server/src/systems/fishing.ts FishingState).
const FISHING_NONE := 0
const FISHING_BITING := 2
## Rare and legendary catches by others get a message for everyone.
const ANNOUNCE_FROM_RARITY := FishDef.Rarity.RARE
## Height of the water surface.
const WATER_Y := 0.04
const CATCH_LABEL_SECONDS := 2.5
## Someone falling at least this fast (m/s) who then stops falling has landed a jump.
const LANDING_SPEED := 3.5
## Speech bubbles: how long they stay, and how wide (in label pixels) before wrapping.
const BUBBLE_SECONDS := 6.0
const BUBBLE_WIDTH := 420.0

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
	authority.other_player_caught.connect(_on_caught)
	authority.chat_received.connect(_on_chat)
	var already_here := authority.other_players()
	for id: String in already_here:
		_on_added(id, already_here[id])


func _process(delta: float) -> void:
	_send_position(delta)
	var render_time := _now() - INTERPOLATION_DELAY
	for id: String in _others:
		var entry: Dictionary = _others[id]
		_place(entry, render_time)
		_watch_landing(entry, delta)
		entry.pose_time += delta
		var model := (entry.visual as Node3D).get_node_or_null("Character") as Node3D
		if model != null:
			_move_body(entry, model as CharacterModel, delta)
			Poses.apply(model, entry.pose, entry.pose_time)
		Poses.show_bubble(entry.bubble, entry.pose, entry.pose_time)


## How fast they go and whether they're in the air, from where they're drawn.
func _move_body(entry: Dictionary, model: CharacterModel, delta: float) -> void:
	var at := (entry.node as Node3D).position
	var step := at - (entry.last_drawn as Vector3)
	entry.last_drawn = at
	if model.body == null or step.length() > 2.0:  # a teleport
		return
	var share := 1.0 - exp(-delta * 14.0)  # smoothed: the steps between messages differ a little
	entry.velocity = (entry.velocity as Vector3).lerp(step / maxf(delta, 0.001), share)
	var speed := Vector2(entry.velocity.x, entry.velocity.z).length()
	var up: float = entry.velocity.y
	# Walking up or down a slope isn't jumping; at the top of a jump they hang still for a moment.
	if absf(up) > maxf(1.2, speed * 0.9):
		entry.air_left = 0.3
		entry.falling = up < 0.0
	elif entry.falling and up > -0.6:  # stopped falling: landed
		entry.air_left = 0.0
		entry.falling = false
	entry.air_left = maxf(entry.air_left - delta, 0.0)
	model.body.set_motion(speed, up, entry.air_left > 0.0, entry.fishing != FISHING_NONE)


## A cloud where another player lands: their position is all we get, so this looks at how fast they
## come down.
func _watch_landing(entry: Dictionary, delta: float) -> void:
	var at := (entry.node as Node3D).position
	var fall := (float(entry.last_y) - at.y) / maxf(delta, 0.001)
	entry.last_y = at.y
	if fall >= LANDING_SPEED and fall < 40.0:  # faster than that is a teleport
		entry.fall_speed = maxf(entry.fall_speed, fall)
	elif fall < 1.0 and entry.fall_speed > 0.0:
		DustPuff.spawn(self, at, Vector3.ZERO, clampf(float(entry.fall_speed) / 8.0, 0.4, 1.0))
		entry.fall_speed = 0.0


func other_count() -> int:
	return _others.size()


## Where another player is drawn now (their feet), or Vector3.INF if they aren't here.
func position_of(id: String) -> Vector3:
	if not _others.has(id):
		return Vector3.INF
	return (_others[id].node as Node3D).global_position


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
	visual.add_child(CharacterModel.create(_appearance_of(data)))
	var label := Label3D.new()
	label.name = "NameTag"
	label.text = str(data.get("name", "?"))
	label.font_size = 40
	label.outline_size = 10
	_keep_readable(label)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 1.95, 0)
	node.add_child(label)
	var title_tag := Label3D.new()
	title_tag.name = "TitleTag"
	title_tag.font_size = 28
	title_tag.outline_size = 8
	title_tag.modulate = Color("ffd166")
	_keep_readable(title_tag)
	title_tag.position = label.position
	node.add_child(title_tag)
	_show_title(node, data)
	var bobber := Node3D.new()
	bobber.name = "Bobber"
	add_child(bobber)
	var sphere := SphereMesh.new()
	sphere.radius = 0.13
	sphere.height = 0.26
	sphere.radial_segments = 8
	sphere.rings = 4
	_add_mesh(bobber, sphere, _bobber_color(data), Vector3.ZERO)
	var alert := Label3D.new()
	alert.text = "!"
	alert.font_size = 64
	alert.outline_size = 12
	alert.modulate = Color("ffd166")
	_keep_readable(alert)
	alert.position = Vector3(0, 0.6, 0)
	bobber.add_child(alert)
	var line := MeshInstance3D.new()
	var line_mesh := CylinderMesh.new()
	line_mesh.top_radius = 0.006
	line_mesh.bottom_radius = 0.006
	line_mesh.height = 1.0
	line_mesh.radial_segments = 3
	line_mesh.rings = 1
	line.mesh = line_mesh
	line.material_override = LowPoly.solid_material(Color("f2ede0"))
	add_child(line)
	var rod := RodVisual.new()
	rod.visible = false
	visual.add_child(rod)
	var bubble := Poses.make_bubble()
	node.add_child(bubble)
	var entry := {"node": node, "visual": visual, "snapshots": [], "bobber": bobber, "alert": alert,
		"line": line, "fishing": FISHING_NONE, "bobber_position": Vector3.ZERO, "time": 0.0,
		"appearance": _appearance_of(data), "pose": StringName(str(data.get("pose", ""))), "pose_time": 0.0,
		"bubble": bubble, "caught_fish": &"", "caught_weight": 1.0, "last_y": float(data.get("y", 0)), "fall_speed": 0.0,
		"last_drawn": Vector3(float(data.get("x", 0)), float(data.get("y", 0)), float(data.get("z", 0))), "velocity": Vector3.ZERO, "air_left": 0.0, "falling": false,
		"rod": rod}
	_others[id] = entry
	_add_snapshot(entry, data)
	_place(entry, _now())


func _on_changed(id: String, data: Dictionary) -> void:
	if not _others.has(id):
		return
	var entry: Dictionary = _others[id]
	_add_snapshot(entry, data)
	var appearance := _appearance_of(data)
	var new_pose := StringName(str(data.get("pose", "")))
	if new_pose != entry.pose:  # they sat down, stood up or started an emote
		entry.pose = new_pose
		entry.pose_time = 0.0
		if new_pose == &"dash":
			var forward := -(entry.visual as Node3D).global_basis.z
			DustPuff.spawn(self, (entry.node as Node3D).position, forward)
		if new_pose == &"catch" and not String(entry.caught_fish).is_empty():
			CatchShow.put_on(entry.visual, entry.caught_fish, entry.caught_weight)
		else:
			CatchShow.take_off(entry.visual)
		for tag: String in ["NameTag", "TitleTag"]:
			((entry.node as Node3D).get_node(tag) as Label3D).visible = new_pose != &"catch"  # it would cover the fish
	_show_title(entry.node, data)
	var bobber_mesh := (entry.bobber as Node3D).get_child(0) as MeshInstance3D
	var color := _bobber_color(data)
	if (bobber_mesh.material_override as StandardMaterial3D).albedo_color != color:  # they use another bobber
		bobber_mesh.material_override = LowPoly.solid_material(color)
	if not appearance.equals(entry.appearance):  # they changed their character
		entry.appearance = appearance
		var model := (entry.visual as Node3D).get_node_or_null("Character")
		if model != null:
			model.name = "CharacterOld"
			model.queue_free()
		(entry.visual as Node3D).add_child(CharacterModel.create(appearance))


## Their achievement title under their name; the name moves up to make room. (Offsets are in the
## labels' own pixels, so they keep their distance however far away the player is.)
static func _show_title(node: Node3D, data: Dictionary) -> void:
	var title := ContentDB.achievements().title_of(str(data.get("title", "")))
	(node.get_node("TitleTag") as Label3D).text = title
	(node.get_node("NameTag") as Label3D).offset.y = 0.0 if title.is_empty() else 38.0


## The colour of the bobber they use (data/gear.json), red if unknown.
static func _bobber_color(data: Dictionary) -> Color:
	var item := ContentDB.gear_options().item(StringName(str(data.get("bobberStyle", ""))))
	return item.get("color", Color("e8473c")) if item.get("kind", &"") == &"bobber" else Color("e8473c")


static func _appearance_of(data: Dictionary) -> Appearance:
	var appearance := Appearance.new()
	appearance.species = StringName(str(data.get("species", "human")))
	appearance.body = int(data.get("body", 0))
	appearance.accent = int(data.get("accent", 0))
	appearance.hat = StringName(str(data.get("hat", "")))
	appearance.face = StringName(str(data.get("face", "")))
	appearance.neck = StringName(str(data.get("neck", "")))
	appearance.hair = StringName(str(data.get("hair", "short")))
	appearance.shirt = int(data.get("shirt", 0))
	appearance.trousers = int(data.get("trousers", 1))
	return appearance


func _on_removed(id: String) -> void:
	if _others.has(id):
		var entry: Dictionary = _others[id]
		for key: String in ["node", "bobber", "line"]:
			(entry[key] as Node3D).queue_free()
		_others.erase(id)


## A chat message shows as a speech bubble above whoever said it (us included) for a while.
func _on_chat(id: String, _player_name: String, text: String, is_self: bool) -> void:
	var holder: Node3D = _player if is_self else (_others[id].node as Node3D if _others.has(id) else null)
	if holder == null:
		return
	var old := holder.get_node_or_null("SpeechBubble")
	if old != null:
		old.name = "SpeechBubbleOld"
		old.queue_free()
	var bubble := Label3D.new()
	bubble.name = "SpeechBubble"
	bubble.text = text
	bubble.font_size = 32
	bubble.outline_size = 10
	bubble.modulate = Color("fffaf0")
	bubble.outline_modulate = Color(0.1, 0.08, 0.06, 0.95)
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.width = BUBBLE_WIDTH
	bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_keep_readable(bubble)
	bubble.position = Vector3(0, 2.25, 0)
	holder.add_child(bubble)
	var tween := bubble.create_tween()
	tween.tween_interval(BUBBLE_SECONDS)
	tween.tween_property(bubble, "modulate:a", 0.0, 0.6)
	tween.tween_callback(bubble.queue_free)


## Someone landed a fish: its name floats above them; rare ones are announced.
func _on_caught(id: String, player_name: String, fish_id: StringName, weight_kg: float, rarity: int) -> void:
	var fish_def := ContentDB.fish(fish_id)
	var fish_name := fish_def.display_name if fish_def != null else String(fish_id)
	if _others.has(id):
		_others[id].caught_fish = fish_id  # they hold it up in a moment (the "catch" pose)
		_others[id].caught_weight = weight_kg
		var label := Label3D.new()
		label.text = "+%s" % fish_name
		label.font_size = 36
		label.outline_size = 10
		_keep_readable(label)
		label.modulate = CatchCard.RARITY_COLORS[clampi(rarity, 0, CatchCard.RARITY_COLORS.size() - 1)]
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(0, 2.75, 0)
		(_others[id].node as Node3D).add_child(label)
		var tween := label.create_tween()
		tween.tween_property(label, "position:y", 3.35, CATCH_LABEL_SECONDS)
		tween.parallel().tween_property(label, "modulate:a", 0.0, CATCH_LABEL_SECONDS).set_ease(Tween.EASE_IN)
		tween.tween_callback(label.queue_free)
		if rarity >= ANNOUNCE_FROM_RARITY:
			EventBus.toast_requested.emit("%s caught a %s (%.2f kg)!" % [player_name, fish_name, weight_kg])


func _on_position_corrected(position: Vector3) -> void:
	if _player != null:
		_player.global_position = position
		_player.velocity = Vector3.ZERO
		_last_sent_position = position


func _add_snapshot(entry: Dictionary, data: Dictionary) -> void:
	entry.fishing = int(data.get("fishing", FISHING_NONE))
	var bobber := Vector3(float(data.get("bobberX", 0)), WATER_Y, float(data.get("bobberZ", 0)))
	if entry.fishing != FISHING_NONE and _player != null:  # not all water lies at the same height
		bobber.y = HighWater.surface_at(_player.get_world_3d(), bobber.x, bobber.z, WATER_Y)
	entry.bobber_position = bobber
	var position := Vector3(float(data.get("x", 0)), float(data.get("y", 0)), float(data.get("z", 0)))
	var snapshots: Array = entry.snapshots
	snapshots.append([_now(), position, float(data.get("yaw", 0))])
	while snapshots.size() > MAX_SNAPSHOTS:
		snapshots.pop_front()


## Puts a remote player where they were at `time`, between the two snapshots around it.
func _place(entry: Dictionary, time: float) -> void:
	_place_body(entry, time)
	_place_fishing(entry)


## The bobber bobs (and jerks while a fish bites), and the line runs from their hands to it.
func _place_fishing(entry: Dictionary) -> void:
	var bobber: Node3D = entry.bobber
	var line: MeshInstance3D = entry.line
	var fishing: int = entry.fishing
	bobber.visible = fishing != FISHING_NONE
	line.visible = bobber.visible
	(entry.rod as RodVisual).visible = bobber.visible
	if not bobber.visible:
		return
	entry.time = float(entry.time) + get_process_delta_time()
	var t: float = entry.time
	var biting := fishing == FISHING_BITING
	(entry.alert as Label3D).visible = biting
	var bob := sin(t * 2.5) * 0.02 if not biting else -0.06 + sin(t * 18.0) * 0.04
	bobber.position = (entry.bobber_position as Vector3) + Vector3(0, bob, 0)
	var visual: Node3D = entry.visual
	(entry.rod as RodVisual).follow_hand(visual)
	var hand := to_local((entry.rod as RodVisual).tip.global_position)
	var span := bobber.position - hand
	line.position = hand + span / 2.0
	line.scale = Vector3(1, maxf(span.length(), 0.01), 1)
	line.basis = Basis(Quaternion(Vector3.UP, span.normalized())).scaled(line.scale) if span.length() > 0.01 else Basis()


func _place_body(entry: Dictionary, time: float) -> void:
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


## Same size on screen at any distance (the world renders at low resolution, where small text
## far away would vanish), always facing the camera and drawn over the scenery.
func _keep_readable(label: Label3D) -> void:
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true




func _add_mesh(parent: Node3D, mesh: Mesh, color: Color, position: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.solid_material(color)
	instance.position = position
	parent.add_child(instance)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
