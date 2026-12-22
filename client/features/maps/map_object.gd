@tool
class_name MapObject
extends Node3D
## One thing in a Pond Maps map (MapCatalog.OBJECTS): a stall, a seat, a dock... It builds itself from
## `kind`, so the scene only stores what it is and where. It stands on the ground by itself (a dock
## lies level over the water), also when you move it in the editor. Its front is -Z.

const BLOCKER_LAYER := 8
const DOCK_WIDTH := 1.6
const DOCK_TOP := 0.4
const DOCK_RAMP := 2.2
const FENCE_STEP := 1.5
## These are built again when the ground under them changes.
const FOLLOW_THE_GROUND: Array[StringName] = [&"dock", &"fence", &"waterfall", &"bridge", &"stone_bridge", &"stepping_stones", &"stairs",
	&"stone_steps", &"stone_wall"]

@export var kind: StringName = &"bench"
## For lanterns, umbrellas, your own models...
@export_range(0.25, 5.0, 0.05) var size := 1.0:
	set(value):
		size = value
		_changed()
## For docks, bridges, fences and walls, in metres.
@export_range(1.5, 40.0, 0.5) var length := 6.0:
	set(value):
		length = value
		_changed()
## For waterfalls, bridges, stairs and gates, in metres.
@export_range(0.5, 12.0, 0.25) var width := 2.0:
	set(value):
		width = value
		_changed()
## For high ponds: how high the water stands, as drawn (like PondMapData.heights). It never rises over
## the pond's lowest bank.
@export var water_height := 3.0:
	set(value):
		water_height = value
		if is_node_ready():
			_tell_the_map()
## For signposts: a location's id (data/locations.json).
@export var destination := "forest_pond":
	set(value):
		destination = value
		_changed()
## For your own models: the file.
@export var model_path := ""

var _built: Node3D
var _settled := Transform3D(Basis(), Vector3.INF)
var _rebuild_wanted := false


func _ready() -> void:
	# While a map opens it does this for its things itself, once the water is in. (And it draws ponds.)
	if kind != &"high_pond" and not (get_parent() is PondMap and not get_parent().is_node_ready()):
		settle()
		build()
	if Engine.is_editor_hint():
		set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready() and not transform.is_equal_approx(_settled):
		if kind == &"high_pond":
			if map() != null and _settled.origin != Vector3.INF and absf(position.y - _settled.origin.y) > 0.01:
				water_height = position.y + map().data.water_level  # pulled up or down
			_settled = transform
			_tell_the_map()
			return
		settle()
		if kind in FOLLOW_THE_GROUND:
			_changed()
	elif what in [NOTIFICATION_ENTER_TREE, NOTIFICATION_EXIT_TREE] and kind == &"high_pond":
		_tell_the_map()


func _tell_the_map() -> void:
	var land := map()
	if Engine.is_editor_hint() and land != null and land.is_node_ready() and not has_meta(&"preview"):
		land.water_changed.call_deferred()


## The map this is in (null while it isn't in one).
func map() -> PondMap:
	var node := get_parent()
	while node != null and not node is PondMap:
		node = node.get_parent()
	return node as PondMap


func info() -> Dictionary:
	return MapCatalog.OBJECTS.get(String(kind), {})


## Stands it on the ground, upright.
func settle() -> void:
	var land := map()
	if land == null or land.data == null or kind == &"high_pond":
		return
	var y := land.height_at(position.x, position.z) - 0.02
	if kind == &"dock":
		y = _dock_water(land.data)
	elif kind in [&"waterfall", &"rowing_boat"] or kind in MapParts.CROSSINGS:
		y = maxf(y, land.data.water_at(position.x, position.z))
	_settled = Transform3D(Basis(Vector3.UP, rotation.y), Vector3(position.x, y, position.z))
	transform = _settled


## The level of the water a dock lies over: the first it reaches.
func _dock_water(data: PondMapData) -> float:
	for i: int in int(length * 2.0) + 1:
		var spot := transform * Vector3(0.0, 0.0, -i * 0.5)
		if data.is_wet(spot.x, spot.z):
			return data.water_at(spot.x, spot.z)
	return 0.0


func _changed() -> void:
	if is_node_ready() and not _rebuild_wanted:
		_rebuild_wanted = true
		build.call_deferred()


func build() -> void:
	_rebuild_wanted = false
	if _built != null:
		remove_child(_built)
		_built.queue_free()
	_built = Node3D.new()
	_built.name = "Built"
	match kind:
		&"dock": _build_dock()
		&"fence": _build_fence()
		&"fish_stall": _build_stall("MarketStall", MarketStall.Goods.FISH)
		&"clothes_stall": _build_stall("ClothesStall", MarketStall.Goods.CLOTHES)
		&"tackle_stall": _build_stall("TackleStall", MarketStall.Goods.TACKLE)
		&"general_stall": _build_stall("GeneralStall", MarketStall.Goods.GENERAL)
		&"signpost": _build_signpost()
		&"notice_board": _built.add_child(RecordBoard.new())
		&"stone_pile": _built.add_child(StonePile.new())
		&"bench": _add_seat(Seat.Kind.BENCH, Vector3.ZERO)
		&"log": _add_seat(Seat.Kind.LOG, Vector3.ZERO)
		&"deck_chair":
			_built.add_child(PropVisuals.build(kind))
			_add_seat(Seat.Kind.BENCH, Vector3(0.0, 0.0, -0.45), false)
		&"waterfall":
			if map() != null and map().data != null:
				Waterfall.build(_built, map().data, transform, width)
		&"campfire", &"lantern", &"picnic_blanket", &"cooler_box", &"beach_umbrella": _build_prop()
		&"model": _build_model()
		_: MapParts.build(self, _built)
	add_child(_built)


# --- Stalls, signs and seats ------------------------------------------------------------------

func _build_stall(stall_name: String, goods: MarketStall.Goods) -> void:
	var stall := MarketStall.new()
	stall.name = stall_name
	stall.goods = goods
	_built.add_child(stall)


func _build_signpost() -> void:
	if Engine.is_editor_hint():  # the real one needs the running game
		SignpostVisual.build(_built, place_name(destination))
		return
	var post := Signpost.new()
	post.name = "Signpost_%s" % destination
	post.destination_id = StringName(destination)
	_built.add_child(post)


func _add_seat(seat_kind: Seat.Kind, at: Vector3, show_visual := true) -> void:
	var seat := Seat.new()
	seat.kind = seat_kind
	seat.show_visual = show_visual
	seat.position = at
	_built.add_child(seat)


## Every place a signpost can lead to: {id: name}.
static func places() -> Dictionary:
	var result := {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/locations.json"))
	if data is Dictionary:
		for entry: Variant in data.get("locations", []):
			if entry is Dictionary:
				result[str(entry.get("id", ""))] = str(entry.get("name", ""))
	return result


static func place_name(id: String) -> String:
	return str(places().get(id, id))


# --- High ponds -------------------------------------------------------------------------------

## Draws the pond (HighWater.fill; {}: there's no hollow here to hold it), and in the game: the surface
## bobbers land on.
func show_water(data: PondMapData, filled: Dictionary) -> void:
	if _built != null:
		remove_child(_built)
		_built.queue_free()
	_built = Node3D.new()
	_built.name = "Built"
	add_child(_built)
	if filled.is_empty():
		if Engine.is_editor_hint():
			_built.add_child(note("No hollow here to hold the water"))
		return
	_settled = Transform3D(Basis(), Vector3(position.x, filled.level, position.z))
	transform = _settled
	var points := HighWater.surface(data, filled.corners, filled.level, position)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var material := ShaderMaterial.new()
	material.shader = PondMap.WATER_SHADER
	var visual := _add_mesh(_built, PondMap._mesh(points, normals), Vector3.ZERO, material)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if Engine.is_editor_hint():
		return
	var area := Area3D.new()
	area.name = "WaterSurface"
	area.collision_layer = PondMap.WATER_LAYER_BIT
	area.collision_mask = 0
	area.monitoring = false
	_built.add_child(area)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(points)
	_add_shape(area, shape, Vector3(0.0, 0.04, 0.0))


## A floating text, for the editor.
static func note(text: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	label.position.y = 1.0
	return label


# --- Props and models -------------------------------------------------------------------------

func _build_prop() -> void:
	var prop := PropVisuals.build(kind)
	prop.scale *= size
	_built.add_child(prop)
	var light := prop.get_node_or_null("Light") as OmniLight3D
	if light != null:
		light.light_energy = 1.4 if kind == &"campfire" else 0.9
	if kind == &"campfire":
		var body := StaticBody3D.new()
		_built.add_child(body)
		_add_shape(body, _box_shape(Vector3(1.1, 0.6, 1.1)), Vector3(0, 0.3, 0))


## One of your own models, with the game's flat light and crisp pixels, and solid to walk into.
func _build_model() -> void:
	var scene := load(model_path) as PackedScene if ResourceLoader.exists(model_path) else null
	if scene == null:
		var box := MeshInstance3D.new()  # the file is gone: a pink box, so you notice
		box.mesh = BoxMesh.new()
		box.material_override = LowPoly.glow_material(Color("ff4fd8"))
		box.position.y = 0.5
		_built.add_child(box)
		return
	var model := scene.instantiate() as Node3D
	if model == null:
		return
	model.scale *= size
	_built.add_child(model)
	var faces := PackedVector3Array()
	for node: Node in [model] + model.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		if visual == null or visual.mesh == null:
			continue
		for surface: int in visual.mesh.get_surface_count():
			var material := visual.get_active_material(surface) as StandardMaterial3D
			if material != null:
				material = LowPoly.toon(material.duplicate())
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				visual.set_surface_override_material(surface, material)
		if not Engine.is_editor_hint():
			var placed := Transform3D.IDENTITY
			var part: Node = visual
			while part != _built and part is Node3D:
				placed = (part as Node3D).transform * placed
				part = part.get_parent()
			for point: Vector3 in visual.mesh.get_faces():
				faces.append(placed * point)
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		_built.add_child(body)
		_add_shape(body, shape, Vector3.ZERO)


# --- Docks and fences -------------------------------------------------------------------------

## A dock from the shore (the origin) out over the water (-Z), with a ramp up from the land, invisible
## railings, a fishing spot and two seats at the end.
func _build_dock() -> void:
	var land := map()
	var wood := LowPoly.planks_material(Color("8a6240"))
	var body := StaticBody3D.new()
	body.name = "Dock"
	body.add_to_group(&"wood")  # footsteps sound like wood
	_built.add_child(body)
	_add_box(body, Vector3(DOCK_WIDTH, 0.12, length), Vector3(0.0, DOCK_TOP - 0.06, -length / 2.0), wood)
	var pairs := maxi(ceili(length / 2.5), 1)
	for i: int in pairs:
		var z := -length + 0.3 + (length - 0.8) * i / pairs
		for x: float in [-DOCK_WIDTH / 2.0 + 0.1, DOCK_WIDTH / 2.0 - 0.1]:
			_add_mesh(body, LowPoly.cylinder(0.08, 0.08, 3.4, 5), Vector3(x, DOCK_TOP - 1.68, z), wood)
	var low_y := 0.1
	if land != null and land.data != null:
		var foot := transform * Vector3(0.0, 0.0, DOCK_RAMP)
		low_y = land.height_at(foot.x, foot.z) - 0.02 - position.y
	var low := Vector3(0.0, low_y, DOCK_RAMP)
	var high := Vector3(0.0, DOCK_TOP, 0.0)
	var slope := high - low
	var ramp := _add_box(body, Vector3(DOCK_WIDTH, 0.1, slope.length() + 0.05), (low + high) / 2.0 + Vector3(0, -0.05, 0), wood)
	var tilt := atan2(slope.y, -slope.z)
	ramp.rotation.x = tilt
	(body.get_child(-1) as Node3D).rotation.x = tilt  # its shape
	if Engine.is_editor_hint():
		return
	for x: float in [-0.42, 0.42]:
		_add_seat(Seat.Kind.EDGE, Vector3(x, DOCK_TOP, -length + 0.35))
	var spot := FishingSpot.new()
	spot.spot_id = StringName("dock_%d_%d" % [roundi(position.x), roundi(position.z)])
	spot.name = "FishingSpot_%s" % spot.spot_id
	spot.position = Vector3(0.0, DOCK_TOP + 1.0, -length / 2.0)
	_built.add_child(spot)
	var area := CollisionShape3D.new()
	area.shape = _box_shape(Vector3(DOCK_WIDTH + 0.4, 2.0, length))
	spot.add_child(area)
	# Railings, from the end back to where the land begins on both sides.
	var rails := StaticBody3D.new()
	rails.collision_layer = BLOCKER_LAYER
	rails.collision_mask = 0
	_built.add_child(rails)
	var from := rail_start()
	var rail_length := from + length
	for side: float in [-1.0, 1.0]:
		_add_shape(rails, _box_shape(Vector3(0.2, 3.0, rail_length)), Vector3(side * (DOCK_WIDTH / 2.0 + 0.1), DOCK_TOP + 1.5, from - rail_length / 2.0))
	_add_shape(rails, _box_shape(Vector3(DOCK_WIDTH + 0.4, 3.0, 0.2)), Vector3(0.0, DOCK_TOP + 1.5, -length - 0.1))


## How far back (local z) the railings must go: just past the last wet ground beside the dock.
func rail_start() -> float:
	var land := map()
	if land == null or land.data == null:
		return 0.0
	var z := DOCK_RAMP
	while z > -length:
		for side: float in [-1.0, 1.0]:
			var spot := transform * Vector3(side * (DOCK_WIDTH / 2.0 + 0.1), 0.0, z)
			if land.height_at(spot.x, spot.z) - position.y < PondMap.WALL_AT + 0.02:
				return z + 0.35
		z -= 0.1
	return -length


## True where the shore's invisible wall must stay open to get onto this dock.
func opens_shore(x: float, z: float) -> bool:
	if kind != &"dock":
		return false
	var spot := transform.affine_inverse() * Vector3(x, 0.0, z)
	return absf(spot.x) < DOCK_WIDTH / 2.0 + 0.05 and spot.z > -length and spot.z < DOCK_RAMP + 0.3


## A fence along X, centred on the origin, that follows the ground.
func _build_fence() -> void:
	var wood := LowPoly.wood_material(Color("9a6c48"))
	var body := StaticBody3D.new()
	body.name = "Fence"
	_built.add_child(body)
	var steps := maxi(roundi(length / FENCE_STEP), 1)
	var before := Vector3.ZERO
	for i: int in steps + 1:
		var foot := Vector3(-length / 2.0 + length * i / steps, 0.0, 0.0)
		foot.y = _ground_below(foot)
		_add_mesh(body, LowPoly.cylinder(0.06, 0.07, 1.15, 5), foot + Vector3(0, 0.5, 0), wood)
		if i > 0:
			var along := foot - before
			for height: float in [0.45, 0.85]:
				var rail := BoxMesh.new()
				rail.size = Vector3(along.length(), 0.09, 0.05)
				var visual := _add_mesh(body, rail, (before + foot) / 2.0 + Vector3(0, height, 0), wood)
				visual.rotation.z = atan2(along.y, along.x)
			_add_shape(body, _box_shape(Vector3(absf(along.x), 1.4 + absf(along.y), 0.14)), (before + foot) / 2.0 + Vector3(0, 0.6, 0))
		before = foot


## The ground at a local point, as a local height.
func _ground_below(at: Vector3) -> float:
	var land := map()
	if land == null or land.data == null:
		return 0.0
	var spot := transform * at
	return land.height_at(spot.x, spot.z) - position.y


# --- Pieces -----------------------------------------------------------------------------------

func _add_mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	parent.add_child(visual)
	return visual


## A solid box: what you see and what you bump into. Returns what you see (the shape comes after it).
func _add_box(body: StaticBody3D, box_size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var visual := _add_mesh(body, mesh, at, material)
	_add_shape(body, _box_shape(box_size), at)
	return visual


func _add_shape(body: CollisionObject3D, shape: Shape3D, at: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	body.add_child(collision)


static func _box_shape(box_size: Vector3) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = box_size
	return shape
