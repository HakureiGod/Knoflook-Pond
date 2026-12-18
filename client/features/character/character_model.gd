class_name CharacterModel
extends Node3D
## A player character built from simple low-poly shapes: one per type in data/characters.json
## (human, garlic folk, cat, frog, fox, dog, wolf, bird), in the player's body and accent colours.
## Faces -Z, stands on y = 0, about 1.5 m tall. Used for our own player and for others online,
## so a modelled character (a .glb from Blender) can later replace this in one place.

const EYE_COLOR := Color("1f1f24")
const WHITE := Color("fffaf0")
const BEAK := Color("f0a030")


## A new model for `appearance` (an unknown type falls back to the first one in the data).
static func create(appearance: Appearance) -> CharacterModel:
	var model := CharacterModel.new()
	model.name = "Character"
	model.build(appearance)
	return model


func build(appearance: Appearance) -> void:
	for child: Node in get_children():
		child.queue_free()
	var options := ContentDB.character_options()
	var look := appearance if options.is_valid(appearance) else options.suggested(options.species[0].id)
	var body: Color = options.body_colors[look.body]
	var accent: Color = options.accent_colors[look.accent]
	match look.species:
		&"garlic": _garlic(body, accent)
		&"cat": _cat(body, accent)
		&"frog": _frog(body, accent)
		&"fox": _fox(body, accent)
		&"dog": _dog(body, accent)
		&"wolf": _wolf(body, accent)
		&"bird": _bird(body, accent)
		_: _human(body, accent)


# --- Types ----------------------------------------------------------------------------------

func _human(skin: Color, hair: Color) -> void:
	_capsule(skin, 0.3, 1.4)
	_eyes(1.12, 0.28)
	# Hair: a cap over the top of the head and a fringe at the front
	_mesh(_sphere(0.31, 0.3), hair, Vector3(0, 1.3, 0.02))
	_mesh(_box(Vector3(0.5, 0.08, 0.12)), hair, Vector3(0, 1.3, -0.24))
	_mesh(_box(Vector3(0.12, 0.08, 0.06)), skin.darkened(0.1), Vector3(0, 1.02, -0.3))  # nose


func _garlic(bulb: Color, sprout: Color) -> void:
	# A plump bulb with faint cloves, a pointed top and a green sprout
	var bulb_mesh := _sphere(0.42, 1.0)
	bulb_mesh.radial_segments = 8
	_mesh(bulb_mesh, bulb, Vector3(0, 0.55, 0))
	for i: int in 6:
		var angle := TAU * i / 6.0
		var clove := _mesh(_box(Vector3(0.03, 0.62, 0.03)), bulb.darkened(0.12), Vector3(sin(angle) * 0.385, 0.55, cos(angle) * 0.385))
		clove.rotation.y = angle
	_mesh(LowPoly.cone(0.2, 0.35, 8), bulb, Vector3(0, 1.18, 0))
	_mesh(LowPoly.cylinder(0.03, 0.04, 0.35, 5), sprout, Vector3(0, 1.5, 0))
	for side: float in [-1.0, 1.0]:
		var leaf := _mesh(_box(Vector3(0.22, 0.03, 0.08)), sprout, Vector3(side * 0.1, 1.62, 0))
		leaf.rotation.z = side * 0.5
	for x: float in [-0.13, 0.13]:  # roots peeking out underneath
		var root := _mesh(LowPoly.cone(0.03, 0.12, 4), Color("c9b99a"), Vector3(x, 0.03, 0))
		root.rotation.x = PI
	_eyes(0.75, 0.4)


func _cat(fur: Color, inner: Color) -> void:
	_capsule(fur, 0.3, 1.35)
	_eyes(1.08, 0.28)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.1, 0.22, 3), fur, Vector3(side * 0.15, 1.42, 0))
		_mesh(LowPoly.cone(0.05, 0.12, 3), inner, Vector3(side * 0.15, 1.41, -0.04))
	_mesh(_box(Vector3(0.08, 0.06, 0.05)), inner, Vector3(0, 0.98, -0.3))  # nose
	_tail(fur, 0.06, 0.55, Vector3(0, 0.45, 0.28), -0.6)


func _frog(skin: Color, belly: Color) -> void:
	var body := _capsule(skin, 0.36, 1.1)
	body.scale = Vector3(1.15, 1.0, 1.0)
	_mesh(_sphere(0.26, 0.6), belly, Vector3(0, 0.5, -0.16))
	for side: float in [-1.0, 1.0]:  # big eyes on top
		_mesh(_sphere(0.12, 0.24), skin, Vector3(side * 0.17, 1.08, -0.08))
		_mesh(_sphere(0.07, 0.14), WHITE, Vector3(side * 0.17, 1.12, -0.17))
		_mesh(_box(Vector3(0.05, 0.07, 0.04)), EYE_COLOR, Vector3(side * 0.17, 1.12, -0.24))
	_mesh(_box(Vector3(0.32, 0.03, 0.04)), EYE_COLOR, Vector3(0, 0.86, -0.34))  # wide smile


func _fox(fur: Color, tip: Color) -> void:
	_capsule(fur, 0.3, 1.38)
	_eyes(1.1, 0.28)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.11, 0.3, 3), fur, Vector3(side * 0.15, 1.46, 0))
	_snout(fur, 0.13, 0.22, 0.98)
	_mesh(_box(Vector3(0.26, 0.16, 0.1)), tip, Vector3(0, 0.86, -0.27))  # white chin
	var tail := _tail(fur, 0.14, 0.6, Vector3(0, 0.45, 0.32), -0.9)
	_mesh(LowPoly.cone(0.1, 0.18, 6), tip, Vector3(0, 0.36, 0), tail)


func _dog(fur: Color, ears: Color) -> void:
	_capsule(fur, 0.31, 1.36)
	_eyes(1.1, 0.29)
	for side: float in [-1.0, 1.0]:  # floppy ears hanging at the sides
		var ear := _mesh(_box(Vector3(0.08, 0.28, 0.16)), ears, Vector3(side * 0.3, 1.1, 0))
		ear.rotation.z = side * 0.25
	_mesh(_box(Vector3(0.2, 0.14, 0.14)), fur.lightened(0.15), Vector3(0, 0.98, -0.32))
	_mesh(_box(Vector3(0.08, 0.06, 0.05)), EYE_COLOR, Vector3(0, 1.03, -0.4))
	_tail(fur, 0.05, 0.3, Vector3(0, 0.6, 0.3), -1.1)


func _wolf(fur: Color, light: Color) -> void:
	_capsule(fur, 0.32, 1.42)
	_eyes(1.14, 0.3)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.1, 0.28, 3), fur, Vector3(side * 0.16, 1.5, 0.02))
	_mesh(_box(Vector3(0.36, 0.3, 0.1)), light, Vector3(0, 0.82, -0.27))  # pale chest
	_snout(light, 0.12, 0.28, 1.0)
	_tail(fur, 0.12, 0.6, Vector3(0, 0.45, 0.32), -0.5)


func _bird(feathers: Color, crest: Color) -> void:
	var body := _capsule(feathers, 0.32, 1.3)
	body.scale = Vector3(1.0, 1.0, 1.1)
	_eyes(1.06, 0.29)
	var beak := _mesh(LowPoly.cone(0.08, 0.2, 4), BEAK, Vector3(0, 0.96, -0.36))
	beak.rotation.x = -PI / 2.0
	for side: float in [-1.0, 1.0]:  # wings
		var wing := _mesh(_box(Vector3(0.06, 0.45, 0.3)), feathers.darkened(0.15), Vector3(side * 0.33, 0.7, 0.04))
		wing.rotation.z = side * 0.15
	for i: int in 3:  # crest
		var feather := _mesh(_box(Vector3(0.04, 0.22, 0.06)), crest, Vector3(0, 1.38, -0.05 + i * 0.08))
		feather.rotation.x = -0.4 + i * 0.4
	var tail := _mesh(_box(Vector3(0.3, 0.05, 0.2)), crest, Vector3(0, 0.3, 0.32))  # tail feathers
	tail.rotation.x = -0.4


# --- Parts ----------------------------------------------------------------------------------

func _capsule(color: Color, radius: float, height: float) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 2
	return _mesh(mesh, color, Vector3(0, height / 2.0, 0))


func _eyes(height: float, forward: float) -> void:
	for side: float in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.07, 0.1, 0.05)), EYE_COLOR, Vector3(side * 0.1, height, -forward))


func _snout(color: Color, radius: float, length: float, height: float) -> void:
	var snout := _mesh(LowPoly.cone(radius, length, 4), color, Vector3(0, height, -0.28 - length / 2.0))
	snout.rotation.x = -PI / 2.0
	_mesh(_box(Vector3(0.06, 0.05, 0.05)), EYE_COLOR, Vector3(0, height, -0.28 - length))


## A tail sticking out behind, tilted up by `tilt` radians; returns it so a tip can be added.
func _tail(color: Color, radius: float, length: float, base: Vector3, tilt: float) -> MeshInstance3D:
	var pivot := Node3D.new()
	pivot.position = base
	pivot.rotation.x = tilt - PI / 2.0
	add_child(pivot)
	var tail := _mesh(LowPoly.cylinder(radius * 0.7, radius, length, 6), color, Vector3(0, length / 2.0, 0), pivot)
	return tail


func _mesh(mesh: Mesh, color: Color, position: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.solid_material(color)
	instance.position = position
	parent.add_child(instance)
	return instance


static func _sphere(radius: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 7
	mesh.rings = 3
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh
