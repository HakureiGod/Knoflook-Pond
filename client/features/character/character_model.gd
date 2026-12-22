class_name CharacterModel
extends Node3D
## A player character: one per type in data/characters.json. The human is modelled in Blender and has a
## skeleton (CharacterBody); the others are still built from simple low-poly shapes, types
## (human, garlic folk, cat, frog, fox, dog, wolf, bird), in the player's body and accent colours.
## Faces -Z, stands on y = 0, about 1.5 m tall. Used for our own player and for others online,
## so the other types can get a modelled body in one place too.
## Clothes (data/cosmetics.json) are placed using anchor points each type sets: the top of the
## head, the eyes and the neck, so one hat fits every type.

const EYE_COLOR := Color("1f1f24")
const WHITE := Color("fffaf0")
const BEAK := Color("f0a030")

## Where clothes go, set by each type's builder: top of the head (y), head radius, eye height,
## how far in front the eyes are, half the distance between them, and the neck (height, radius).
var _top := 1.4
var _head_radius := 0.3
var _eye_y := 1.12
var _eye_front := 0.28
var _eye_apart := 0.1
var _neck_y := 0.8
var _neck_radius := 0.3
## How much bigger glasses are than on the round heads.
var _face_scale := 1.0
## The modelled body, or null for the types built from shapes.
var body: CharacterBody
## What hats and glasses, and scarves, are fixed to.
var _on_head: Node3D = self
var _on_torso: Node3D = self
## Hats that go round the head (the rest stand on top of it, hair and all).
const COVERING: Array[StringName] = [&"cap", &"beanie", &"wide_hat", &"bucket_hat", &"captain_hat", &"rain_hat"]


## A new model for `appearance` (an unknown type falls back to the first one in the data).
static func create(appearance: Appearance) -> CharacterModel:
	var model := CharacterModel.new()
	model.name = "Character"
	model.build(appearance)
	return model


func build(appearance: Appearance) -> void:
	for child: Node in get_children():
		child.queue_free()
	body = null
	_on_head = self
	_on_torso = self
	var options := ContentDB.character_options()
	var look := appearance if options.is_valid(appearance) else options.suggested(options.species[0].id)
	var main: Color = options.body_colors[look.body]
	var accent: Color = options.accent_colors[look.accent]
	match look.species:
		&"garlic": _garlic(main, accent)
		&"cat": _cat(main, accent)
		&"frog": _frog(main, accent)
		&"fox": _fox(main, accent)
		&"dog": _dog(main, accent)
		&"wolf": _wolf(main, accent)
		&"bird": _bird(main, accent)
		_: _human(look, main, accent)
	if look == appearance:
		for slot: StringName in ContentDB.cosmetic_options().slot_ids():
			_wear(ContentDB.cosmetic_options().item(appearance.worn(slot)))


# --- Types ----------------------------------------------------------------------------------

func _human(look: Appearance, skin: Color, hair: Color) -> void:
	var options := ContentDB.character_options()
	body = CharacterBody.create(skin, options.cloth_color(look.shirt), options.cloth_color(look.trousers))
	add_child(body)
	_on_head = body.on_head
	_on_torso = body.on_torso
	_anchors(1.375, 0.3, 0.565, 0.165)
	_eye_y = 0.895
	_eye_front = 0.37
	_eye_apart = 0.175
	_face_scale = 1.45
	var hat: StringName = ContentDB.cosmetic_options().item(look.hat).get("shape", &"")
	body.wear_hair(look.hair, hair, hat in COVERING)


func _garlic(bulb: Color, sprout: Color) -> void:
	_anchors(1.22, 0.24, 0.95, 0.25)  # hats sit on the pointed top, the sprout peeks through;
	# the "neck" is where the bulb narrows into its top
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
	_anchors(1.35, 0.3, 0.78, 0.3)
	_capsule(fur, 0.3, 1.35)
	_eyes(1.08, 0.28)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.1, 0.22, 3), fur, Vector3(side * 0.15, 1.42, 0))
		_mesh(LowPoly.cone(0.05, 0.12, 3), inner, Vector3(side * 0.15, 1.41, -0.04))
	_mesh(_box(Vector3(0.08, 0.06, 0.05)), inner, Vector3(0, 0.98, -0.3))  # nose
	_tail(fur, 0.06, 0.55, Vector3(0, 0.45, 0.28), -0.6)


func _frog(skin: Color, belly: Color) -> void:
	_anchors(1.2, 0.24, 0.66, 0.39)  # a small hat perched between the big eyes
	var body := _capsule(skin, 0.36, 1.1)
	body.scale = Vector3(1.15, 1.0, 1.0)
	_mesh(_sphere(0.26, 0.6), belly, Vector3(0, 0.5, -0.16))
	for side: float in [-1.0, 1.0]:  # big eyes on top
		_mesh(_sphere(0.12, 0.24), skin, Vector3(side * 0.17, 1.08, -0.08))
		_mesh(_sphere(0.07, 0.14), WHITE, Vector3(side * 0.17, 1.12, -0.17))
		_mesh(_box(Vector3(0.05, 0.07, 0.04)), EYE_COLOR, Vector3(side * 0.17, 1.12, -0.24))
	_eye_y = 1.12
	_eye_front = 0.25
	_eye_apart = 0.17
	_mesh(_box(Vector3(0.32, 0.03, 0.04)), EYE_COLOR, Vector3(0, 0.86, -0.34))  # wide smile


func _fox(fur: Color, tip: Color) -> void:
	_anchors(1.38, 0.3, 0.8, 0.3)
	_capsule(fur, 0.3, 1.38)
	_eyes(1.1, 0.28)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.11, 0.3, 3), fur, Vector3(side * 0.15, 1.46, 0))
	_snout(fur, 0.13, 0.22, 0.98)
	_mesh(_box(Vector3(0.26, 0.16, 0.1)), tip, Vector3(0, 0.86, -0.27))  # white chin
	var tail := _tail(fur, 0.14, 0.6, Vector3(0, 0.45, 0.32), -0.9)
	_mesh(LowPoly.cone(0.1, 0.18, 6), tip, Vector3(0, 0.36, 0), tail)


func _dog(fur: Color, ears: Color) -> void:
	_anchors(1.36, 0.31, 0.8, 0.31)
	_capsule(fur, 0.31, 1.36)
	_eyes(1.1, 0.29)
	for side: float in [-1.0, 1.0]:  # floppy ears hanging at the sides
		var ear := _mesh(_box(Vector3(0.08, 0.28, 0.16)), ears, Vector3(side * 0.3, 1.1, 0))
		ear.rotation.z = side * 0.25
	_mesh(_box(Vector3(0.2, 0.14, 0.14)), fur.lightened(0.15), Vector3(0, 0.98, -0.32))
	_mesh(_box(Vector3(0.08, 0.06, 0.05)), EYE_COLOR, Vector3(0, 1.03, -0.4))
	_tail(fur, 0.05, 0.3, Vector3(0, 0.6, 0.3), -1.1)


func _wolf(fur: Color, light: Color) -> void:
	_anchors(1.42, 0.32, 0.8, 0.32)
	_capsule(fur, 0.32, 1.42)
	_eyes(1.14, 0.3)
	for side: float in [-1.0, 1.0]:
		_mesh(LowPoly.cone(0.1, 0.28, 3), fur, Vector3(side * 0.16, 1.5, 0.02))
	_mesh(_box(Vector3(0.36, 0.3, 0.1)), light, Vector3(0, 0.82, -0.27))  # pale chest
	_snout(light, 0.12, 0.28, 1.0)
	_tail(fur, 0.12, 0.6, Vector3(0, 0.45, 0.32), -0.5)


func _bird(feathers: Color, crest: Color) -> void:
	_anchors(1.3, 0.32, 0.76, 0.33)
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


# --- Clothes --------------------------------------------------------------------------------

func _anchors(top: float, head_radius: float, neck_y: float, neck_radius: float) -> void:
	_top = top
	_head_radius = head_radius
	_neck_y = neck_y
	_neck_radius = neck_radius


## Draws one cosmetic item ({} = nothing) at the anchors.
func _wear(item: Dictionary) -> void:
	if item.is_empty():
		return
	var color: Color = item.color
	match item.shape:
		&"cap", &"beanie", &"wide_hat", &"bucket_hat", &"top_hat", &"crown", \
				&"lily_hat", &"captain_hat", &"fish_hat", &"rain_hat":
			_hat(item.shape, color)
		&"glasses", &"sunglasses", &"star_glasses":
			_glasses(item.shape, color)
		&"bandana", &"scarf", &"bow_tie", &"garland", &"medal":
			_neckwear(item.shape, color)


## Hats are built for a head of radius 0.3 at the origin, then scaled and moved onto the head.
func _hat(shape: StringName, color: Color) -> void:
	if body != null and body.wear_hat(shape, color):
		return
	var hat := Node3D.new()
	hat.name = "Hat"
	hat.position = Vector3(0, _top, 0)
	hat.scale = Vector3.ONE * (_head_radius / 0.3)
	if body != null:  # a big square head instead of a small round one
		if shape in COVERING:
			hat.scale = Vector3(1.88, 1.35, 1.52)
		else:
			hat.scale = Vector3.ONE * 1.3
			hat.position.y = _top + 0.06
	_on_head.add_child(hat)
	match shape:
		&"cap":
			_mesh(_sphere(0.315, 0.3), color, Vector3(0, -0.07, 0), hat)
			_mesh(_box(Vector3(0.36, 0.035, 0.24)), color.darkened(0.15), Vector3(0, -0.08, -0.3), hat)
			_mesh(_box(Vector3(0.05, 0.04, 0.05)), color.lightened(0.3), Vector3(0, 0.08, 0), hat)
		&"beanie":
			_mesh(_sphere(0.325, 0.4), color, Vector3(0, -0.04, 0), hat)
			_mesh(LowPoly.cylinder(0.33, 0.33, 0.1, 8), color.darkened(0.18), Vector3(0, -0.13, 0), hat)
			_mesh(_sphere(0.07, 0.14), color.lightened(0.35), Vector3(0, 0.17, 0), hat)
		&"wide_hat":
			_mesh(LowPoly.cylinder(0.55, 0.55, 0.03, 10), color, Vector3(0, -0.06, 0), hat)
			_mesh(LowPoly.cylinder(0.22, 0.27, 0.22, 8), color, Vector3(0, 0.05, 0), hat)
			_mesh(LowPoly.cylinder(0.275, 0.275, 0.05, 8), Color("a0412f"), Vector3(0, -0.02, 0), hat)
		&"bucket_hat":
			_mesh(LowPoly.cylinder(0.27, 0.32, 0.24, 8), color, Vector3(0, 0.0, 0), hat)
			_mesh(LowPoly.cylinder(0.32, 0.42, 0.06, 8), color.darkened(0.1), Vector3(0, -0.13, 0), hat)
		&"top_hat":
			_mesh(LowPoly.cylinder(0.42, 0.42, 0.03, 10), color, Vector3(0, -0.04, 0), hat)
			_mesh(LowPoly.cylinder(0.23, 0.23, 0.44, 8), color, Vector3(0, 0.19, 0), hat)
			_mesh(LowPoly.cylinder(0.235, 0.235, 0.07, 8), Color("8a2a3a"), Vector3(0, 0.02, 0), hat)
		&"crown":
			_mesh(LowPoly.cylinder(0.23, 0.23, 0.12, 8), color, Vector3(0, 0.0, 0), hat)
			for i: int in 5:
				var angle := TAU * i / 5.0
				_mesh(LowPoly.cone(0.05, 0.12, 4), color, Vector3(sin(angle) * 0.2, 0.12, cos(angle) * 0.2), hat)
			_mesh(_box(Vector3(0.06, 0.06, 0.03)), Color("d0343a"), Vector3(0, 0.0, -0.235), hat)
		&"lily_hat":  # a lily pad with a pink flower on it
			_mesh(LowPoly.cylinder(0.46, 0.42, 0.04, 9), color, Vector3(0, -0.03, 0), hat)
			_mesh(LowPoly.cylinder(0.3, 0.3, 0.015, 9), color.lightened(0.18), Vector3(0, 0.0, 0), hat)
			for i: int in 6:
				var angle := TAU * i / 6.0
				var petal := _mesh(LowPoly.cone(0.06, 0.17, 4), Color("f0a0b8"), Vector3(sin(angle) * 0.09, 0.07, cos(angle) * 0.09), hat)
				petal.rotation = Vector3(cos(angle) * 0.75, 0.0, -sin(angle) * 0.75)
			_mesh(_sphere(0.055, 0.1), Color("ffd166"), Vector3(0, 0.08, 0), hat)
		&"captain_hat":  # white top, navy band, gold badge, black visor
			_mesh(LowPoly.cylinder(0.36, 0.28, 0.13, 9), color, Vector3(0, 0.1, 0), hat)
			_mesh(LowPoly.cylinder(0.285, 0.285, 0.09, 9), Color("26365a"), Vector3(0, 0.0, 0), hat)
			_mesh(_box(Vector3(0.38, 0.03, 0.2)), Color("1c1c22"), Vector3(0, -0.05, -0.3), hat)
			_mesh(_box(Vector3(0.09, 0.09, 0.03)), Color("f2c230"), Vector3(0, 0.02, -0.29), hat)
		&"fish_hat":  # a fat little golden fish lying on the head, looking ahead
			var body := _mesh(_sphere(0.2, 0.34), color, Vector3(0, 0.1, -0.05), hat)
			body.scale = Vector3(0.85, 1.0, 1.6)
			var tail := _mesh(LowPoly.cone(0.2, 0.26, 4), color.darkened(0.15), Vector3(0, 0.13, 0.36), hat)
			tail.rotation.x = -PI / 2.0
			tail.scale.x = 0.35
			var fin := _mesh(LowPoly.cone(0.1, 0.18, 4), color.darkened(0.15), Vector3(0, 0.31, 0.0), hat)
			fin.scale.x = 0.35
			for side: float in [-1.0, 1.0]:
				_mesh(_box(Vector3(0.03, 0.08, 0.08)), Color.WHITE, Vector3(side * 0.145, 0.14, -0.21), hat)
				_mesh(_box(Vector3(0.035, 0.045, 0.045)), EYE_COLOR, Vector3(side * 0.15, 0.14, -0.225), hat)
		&"rain_hat":  # a sou'wester: a round top, and a brim that hangs down at the back
			_mesh(_sphere(0.32, 0.42), color, Vector3(0, -0.04, 0), hat)
			_mesh(LowPoly.cylinder(0.31, 0.44, 0.07, 9), color.darkened(0.08), Vector3(0, -0.07, 0), hat)
			var flap := _mesh(_box(Vector3(0.46, 0.03, 0.26)), color.darkened(0.08), Vector3(0, -0.17, 0.42), hat)
			flap.rotation.x = 0.7


func _glasses(shape: StringName, color: Color) -> void:
	var front := -_eye_front - 0.035
	var big := _face_scale
	for side: float in [-1.0, 1.0]:
		var x := side * _eye_apart
		if shape == &"star_glasses":
			var star := _mesh(_star_mesh(0.115 * big, 0.03), color, Vector3(x, _eye_y, front), _on_head)
			star.rotation.z = 0.0
		elif shape == &"sunglasses":
			_mesh(_box(Vector3(0.15 * big, 0.1 * big, 0.025)), color, Vector3(x, _eye_y, front), _on_head)
		else:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.055 * big
			ring.outer_radius = 0.075 * big
			ring.rings = 8
			ring.ring_segments = 4
			var lens := _mesh(ring, color, Vector3(x, _eye_y, front), _on_head)
			lens.rotation.x = PI / 2.0
		# The arm going back over the ear
		if body == null:
			_mesh(_box(Vector3(0.02, 0.02, _eye_front)), color, Vector3(side * (_eye_apart + 0.075), _eye_y + 0.02, front + _eye_front / 2.0))
		else:  # round the corner of the head to the ear
			_mesh(_box(Vector3(0.12, 0.03, 0.025)), color, Vector3(side * 0.335, _eye_y + 0.02, front), _on_head)
			var bend := _mesh(_box(Vector3(0.025, 0.03, 0.2)), color, Vector3(side * 0.445, _eye_y + 0.02, front + 0.08), _on_head)
			bend.rotation.y = side * 0.56
			_mesh(_box(Vector3(0.025, 0.03, 0.3)), color, Vector3(side * 0.5, _eye_y + 0.02, front + 0.31), _on_head)
	_mesh(_box(Vector3(_eye_apart * 2.0 - 0.12 * big, 0.02 * big, 0.02)), color, Vector3(0, _eye_y + 0.02, front), _on_head)


func _neckwear(shape: StringName, color: Color) -> void:
	var front := -_neck_radius - 0.02
	match shape:
		&"bandana":
			_neck_ring(color, 0.035)
			var flap := _mesh(LowPoly.cone(0.13, 0.22, 3), color, Vector3(0, _neck_y - 0.1, front + 0.01), _on_torso)
			flap.rotation.x = PI  # pointing down
		&"scarf":
			_neck_ring(color, 0.06)
			var end := _mesh(_box(Vector3(0.1, 0.32, 0.05)), color.darkened(0.08), Vector3(0.12, _neck_y - 0.17, front - 0.02), _on_torso)
			end.rotation.z = 0.12
		&"medal":  # a gold medal on a red and white ribbon
			_neck_ring(Color("c9413a"), 0.03)
			for side: float in [-1.0, 1.0]:
				var ribbon := _mesh(_box(Vector3(0.05, 0.22, 0.02)), Color("c9413a") if side < 0.0 else Color("f2ede0"), Vector3(side * 0.045, _neck_y - 0.1, front - 0.02), _on_torso)
				ribbon.rotation.z = side * -0.35
			var disc := _mesh(LowPoly.cylinder(0.1, 0.1, 0.035, 9), color, Vector3(0, _neck_y - 0.26, front - 0.035), _on_torso)
			disc.rotation.x = PI / 2.0
			_mesh(_star_mesh(0.06, 0.02), color.lightened(0.45), Vector3(0, _neck_y - 0.26, front - 0.062), _on_torso)
		&"garland":  # leaves all the way round, with flowers in turns of colour
			_neck_ring(Color("4f8a4a"), 0.035)
			var flowers := [color, Color("ffd166"), Color("f2ede0")]
			for i: int in 9:
				var angle := TAU * i / 9.0
				var at := Vector3(sin(angle), 0, cos(angle)) * (_neck_radius + 0.03) + Vector3(0, _neck_y, 0)
				_mesh(_sphere(0.065, 0.11), flowers[i % 3], at, _on_torso)
		&"bow_tie":
			for side: float in [-1.0, 1.0]:
				var wing := _mesh(LowPoly.cone(0.06, 0.12, 4), color, Vector3(side * 0.06, _neck_y, front), _on_torso)
				wing.rotation.z = side * PI / 2.0
			_mesh(_box(Vector3(0.05, 0.06, 0.05)), color.darkened(0.2), Vector3(0, _neck_y, front), _on_torso)


## A flat five-pointed star facing forward, `depth` thick.
static func _star_mesh(radius: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for i: int in 10:
		var angle := TAU * i / 10.0
		rim.append(Vector3(sin(angle), cos(angle), 0.0) * radius * (1.0 if i % 2 == 0 else 0.45))
	var half := Vector3(0, 0, depth / 2.0)
	for i: int in 10:
		var a := rim[i]
		var b := rim[(i + 1) % 10]
		for triangle: Array in [[-half, a - half, b - half], [half, b + half, a + half],
				[a - half, a + half, b + half], [a - half, b + half, b - half]]:
			LowPoly.add_flat_triangle(st, triangle[0], triangle[1], triangle[2], Color.WHITE)
	return st.commit()


func _neck_ring(color: Color, thickness: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = _neck_radius - 0.01
	ring.outer_radius = _neck_radius + thickness
	ring.rings = 10
	ring.ring_segments = 4
	var band := _mesh(ring, color, Vector3(0, _neck_y, 0), _on_torso)
	if body != null:
		band.scale = Vector3(1.1, 1.0, 0.95)


# --- Parts ----------------------------------------------------------------------------------

func _capsule(color: Color, radius: float, height: float) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 2
	return _mesh(mesh, color, Vector3(0, height / 2.0, 0))


func _eyes(height: float, forward: float) -> void:
	_eye_y = height
	_eye_front = forward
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
