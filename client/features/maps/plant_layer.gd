@tool
class_name PlantLayer
extends Node3D
## Draws a map's plants and rocks (PondMapData.plants): one MultiMesh per part of each kind. They
## stand on the ground, also when it changes under them.

var _data: PondMapData
## Kind id -> {"plants": Array of int (which ones), "layers": Array[MultiMeshInstance3D]}.
var _kinds: Dictionary = {}


## Draws everything anew (after plants were added or taken away).
func show_plants(data: PondMapData) -> void:
	_data = data
	var lists := {}
	for i: int in data.plant_count():
		var kind := data.plant_kind(i)
		if not lists.has(kind):
			lists[kind] = []  # a plain Array: a packed one would be copied when read from here
		lists[kind].append(i)
	for kind: String in _kinds.keys():
		if not lists.has(kind):
			for layer: Node in _kinds[kind].layers:
				layer.queue_free()
			_kinds.erase(kind)
	for kind: String in lists:
		if not MapCatalog.PLANTS.has(kind):
			continue
		if not _kinds.has(kind):
			_kinds[kind] = {"plants": [], "layers": []}
			for part: Dictionary in MapCatalog.parts(kind):
				var layer := LowPoly.multimesh(part.mesh, 0, part.detail)
				layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(layer)
				_kinds[kind].layers.append(layer)
		_kinds[kind].plants = lists[kind]
		for layer: MultiMeshInstance3D in _kinds[kind].layers:
			layer.multimesh.instance_count = lists[kind].size()
		_place(kind, Rect2(), true)


## Puts the plants in this area (x, z) back on the ground.
func ground_changed(area: Rect2) -> void:
	for kind: String in _kinds:
		_place(kind, area, false)


func _place(kind: String, area: Rect2, everything: bool) -> void:
	var parts := MapCatalog.parts(kind)
	var plants: Array = _kinds[kind].plants
	for n: int in plants.size():
		var spot := _data.plant_spot(plants[n])
		if not everything and not area.has_point(spot):
			continue
		var stand := standing(_data, plants[n])
		# The same plant always gets the same colour, whatever is planted round it.
		var pick := absi(hash(Vector2i(roundi(spot.x * 50.0), roundi(spot.y * 50.0))))
		for p: int in parts.size():
			var multimesh := (_kinds[kind].layers[p] as MultiMeshInstance3D).multimesh
			multimesh.set_instance_transform(n, stand * (parts[p].at as Transform3D))
			if everything:
				var colors: Array = parts[p].colors
				multimesh.set_instance_color(n, colors[pick % colors.size()])


## Where and how a plant stands.
static func standing(data: PondMapData, i: int) -> Transform3D:
	var spot := data.plant_spot(i)
	var y := data.height_at(spot.x, spot.y)
	match str((MapCatalog.PLANTS.get(data.plant_kind(i), {}) as Dictionary).get("on", "land")):
		"water": y = data.water_at(spot.x, spot.y)
		"shore": y = maxf(y, data.water_at(spot.x, spot.y) - 0.35)
	return Transform3D(Basis(Vector3.UP, data.plant_turn(i)).scaled(Vector3.ONE * data.plant_size(i)), Vector3(spot.x, y, spot.y))


## The posts players bump into, for the plants that have them (in the game only).
func add_collision(data: PondMapData) -> void:
	var bodies := StaticBody3D.new()
	bodies.name = "PlantCollision"
	add_child(bodies)
	for i: int in data.plant_count():
		var block: Array = (MapCatalog.PLANTS.get(data.plant_kind(i), {}) as Dictionary).get("block", [])
		if block.is_empty():
			continue
		var size := data.plant_size(i)
		var shape := CylinderShape3D.new()
		shape.radius = float(block[0]) * size
		shape.height = float(block[1]) * size
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = standing(data, i).origin + Vector3.UP * shape.height / 2.0
		bodies.add_child(collision)
