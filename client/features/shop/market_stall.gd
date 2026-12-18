class_name MarketStall
extends StaticBody3D
## A small wooden market stall where fish are sold. Built from simple meshes (a model can replace
## them later). The counter faces -Z; stand in front of it and press E to open the sell screen.
## GameWorld finds stalls through the "market_stalls" group and connects `interaction.interacted`.

const GROUP := &"market_stalls"
const WIDTH := 2.4
const DEPTH := 1.1
const COUNTER_HEIGHT := 0.95
const ROOF_HEIGHT := 2.3

const WOOD := Color("8a5a3b")
const WOOD_DARK := Color("5e3d29")
const AWNING_A := Color("d8433a")
const AWNING_B := Color("f2ede0")
const SIGN := Color("e8d6a8")

var interaction: Interactable


func _ready() -> void:
	add_to_group(GROUP)
	_build_visuals()
	_build_collision()
	interaction = Interactable.new()
	interaction.name = "Interaction"
	interaction.prompt = "Press E to sell fish"
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH + 1.0, 2.0, 2.2)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, -DEPTH / 2.0 - 1.0)  # in front of the counter
	interaction.add_child(collision)
	add_child(interaction)


func _build_visuals() -> void:
	var wood := LowPoly.solid_material(WOOD)
	var wood_dark := LowPoly.solid_material(WOOD_DARK)
	# Counter
	_box(Vector3(WIDTH, COUNTER_HEIGHT, DEPTH), Vector3(0.0, COUNTER_HEIGHT / 2.0, 0.0), wood)
	_box(Vector3(WIDTH + 0.12, 0.08, DEPTH + 0.12), Vector3(0.0, COUNTER_HEIGHT + 0.04, 0.0), wood_dark)
	# Posts
	for x: float in [-WIDTH / 2.0 + 0.06, WIDTH / 2.0 - 0.06]:
		for z: float in [-DEPTH / 2.0 + 0.06, DEPTH / 2.0 - 0.06]:
			_box(Vector3(0.1, ROOF_HEIGHT, 0.1), Vector3(x, ROOF_HEIGHT / 2.0, z), wood_dark)
	# Striped awning, sloping down towards the front
	var stripes := 6
	for i: int in stripes:
		var stripe_width := (WIDTH + 0.3) / stripes
		var x := -(WIDTH + 0.3) / 2.0 + stripe_width * (i + 0.5)
		var stripe := _box(Vector3(stripe_width, 0.06, DEPTH + 0.5), Vector3(x, ROOF_HEIGHT, -0.1),
			LowPoly.solid_material(AWNING_A if i % 2 == 0 else AWNING_B))
		stripe.rotation_degrees.x = -12.0
	# Sign above the counter
	var sign_board := _box(Vector3(1.3, 0.34, 0.06), Vector3(0.0, ROOF_HEIGHT - 0.45, -DEPTH / 2.0 - 0.02),
		LowPoly.solid_material(SIGN))
	var label := Label3D.new()
	label.text = "FISH"
	label.font_size = 64
	label.pixel_size = 0.0045
	label.modulate = Color("5e3d29")
	label.outline_size = 0
	label.position = Vector3(0.0, 0.0, -0.035)
	label.rotation_degrees.y = 180.0  # readable from the front (-Z)
	sign_board.add_child(label)
	# A crate of fish and a scale on the counter
	_box(Vector3(0.6, 0.22, 0.4), Vector3(-0.6, COUNTER_HEIGHT + 0.19, 0.05), wood_dark)
	for i: int in 3:
		var fish := _box(Vector3(0.14, 0.06, 0.32), Vector3(-0.78 + i * 0.18, COUNTER_HEIGHT + 0.32, 0.05),
			LowPoly.solid_material([Color("3f7a5c"), Color("8aa0a8"), Color("c4a050")][i]))
		fish.rotation_degrees.y = 10.0 * (i - 1)
	_box(Vector3(0.3, 0.05, 0.3), Vector3(0.6, COUNTER_HEIGHT + 0.1, 0.05), LowPoly.solid_material(Color("9aa3a8")))
	_box(Vector3(0.06, 0.3, 0.06), Vector3(0.6, COUNTER_HEIGHT + 0.25, 0.2), LowPoly.solid_material(Color("6d767b")))


func _build_collision() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, ROOF_HEIGHT, DEPTH)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, ROOF_HEIGHT / 2.0, 0.0)
	add_child(collision)


func _box(size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = position
	add_child(visual)
	return visual
