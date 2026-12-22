@tool
class_name MarketStall
extends StaticBody3D
## A small wooden market stall: a fish stall (sell fish), a clothes stall (buy cosmetics), a
## tackle stall (buy fishing gear) or the General Store (buy props), set with `goods` before it enters the tree. Built from simple meshes (a model can replace them
## later). The counter faces -Z; stand in front of it and press E to open its screen.
## GameWorld finds stalls through the "market_stalls" group and connects `interaction.interacted`
## to the screen for its goods. The server knows the areas as "stall", "clothes_stall" and
## "tackle_stall" and "general_stall".

enum Goods { FISH, CLOTHES, TACKLE, GENERAL }

const GROUP := &"market_stalls"
const WIDTH := 2.4
const DEPTH := 1.1
const COUNTER_HEIGHT := 0.95
const ROOF_HEIGHT := 2.3

const WOOD := Color("8a5a3b")
const WOOD_DARK := Color("5e3d29")
const AWNING_A := Color("d8433a")
const AWNING_B := Color("f2ede0")
const CLOTHES_AWNING_A := Color("3f7fc4")
const TACKLE_AWNING_A := Color("4f9a4a")
const GENERAL_AWNING_A := Color("e0a23c")
const SIGN := Color("e8d6a8")

var goods := Goods.FISH
var interaction: Interactable


## The layout area kind the server checks for this stall.
func area_kind() -> String:
	match goods:
		Goods.CLOTHES: return "clothes_stall"
		Goods.TACKLE: return "tackle_stall"
		Goods.GENERAL: return "general_stall"
	return "stall"


func _ready() -> void:
	add_to_group(GROUP)
	_build_visuals()
	_build_collision()
	interaction = Interactable.new()
	interaction.name = "Interaction"
	interaction.prompt = ["Press E to sell fish", "Press E to look at clothes", "Press E to look at fishing gear",
		"Press E to look at props"][goods]
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH + 1.0, 2.0, 2.2)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, -DEPTH / 2.0 - 1.0)  # in front of the counter
	interaction.add_child(collision)
	add_child(interaction)


func _build_visuals() -> void:
	var wood := LowPoly.planks_material(WOOD)
	var wood_dark := LowPoly.wood_material(WOOD_DARK)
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
			LowPoly.solid_material([AWNING_A, CLOTHES_AWNING_A, TACKLE_AWNING_A, GENERAL_AWNING_A][goods] if i % 2 == 0 else AWNING_B))
		stripe.rotation_degrees.x = -12.0
	# Sign above the counter
	var sign_width := 1.3 if goods == Goods.FISH else 1.7
	var sign_board := _box(Vector3(sign_width, 0.34, 0.06), Vector3(0.0, ROOF_HEIGHT - 0.45, -DEPTH / 2.0 - 0.02),
		LowPoly.solid_material(SIGN))
	var label := Label3D.new()
	label.text = ["FISH", "CLOTHES", "TACKLE", "GENERAL"][goods]
	label.font_size = 64
	label.pixel_size = 0.0045
	label.modulate = Color("5e3d29")
	label.outline_size = 0
	label.position = Vector3(0.0, 0.0, -0.035)
	label.rotation_degrees.y = 180.0  # readable from the front (-Z)
	sign_board.add_child(label)
	if goods == Goods.CLOTHES:
		_build_clothes_display(wood_dark)
		return
	if goods == Goods.TACKLE:
		_build_tackle_display(wood_dark)
		return
	if goods == Goods.GENERAL:
		_build_general_display(wood_dark)
		return
	# A crate of fish and a scale on the counter
	_box(Vector3(0.6, 0.22, 0.4), Vector3(-0.6, COUNTER_HEIGHT + 0.19, 0.05), wood_dark)
	for i: int in 3:
		var fish := _box(Vector3(0.14, 0.06, 0.32), Vector3(-0.78 + i * 0.18, COUNTER_HEIGHT + 0.32, 0.05),
			LowPoly.solid_material([Color("3f7a5c"), Color("8aa0a8"), Color("c4a050")][i]))
		fish.rotation_degrees.y = 10.0 * (i - 1)
	_box(Vector3(0.3, 0.05, 0.3), Vector3(0.6, COUNTER_HEIGHT + 0.1, 0.05), LowPoly.solid_material(Color("9aa3a8")))
	_box(Vector3(0.06, 0.3, 0.06), Vector3(0.6, COUNTER_HEIGHT + 0.25, 0.2), LowPoly.solid_material(Color("6d767b")))


## Hats on stands and a folded scarf on the counter.
func _build_clothes_display(wood_dark: Material) -> void:
	var hats: Array[Color] = [Color("c9413a"), Color("e3c77a"), Color("2a2a30")]
	for i: int in 3:
		var x := -0.75 + i * 0.5
		_box(Vector3(0.05, 0.22, 0.05), Vector3(x, COUNTER_HEIGHT + 0.11, 0.05), wood_dark)
		var hat := MeshInstance3D.new()
		hat.mesh = LowPoly.cylinder(0.11 if i == 2 else 0.13, 0.14, 0.16 if i == 2 else 0.1, 7)
		hat.material_override = LowPoly.solid_material(hats[i])
		hat.position = Vector3(x, COUNTER_HEIGHT + 0.27, 0.05)
		add_child(hat)
		if i == 1:  # the straw hat's wide brim
			var brim := MeshInstance3D.new()
			brim.mesh = LowPoly.cylinder(0.24, 0.24, 0.02, 9)
			brim.material_override = hat.material_override
			brim.position = Vector3(x, COUNTER_HEIGHT + 0.22, 0.05)
			add_child(brim)
	_box(Vector3(0.36, 0.08, 0.24), Vector3(0.75, COUNTER_HEIGHT + 0.04, 0.0), LowPoly.solid_material(Color("f0c040")))
	_box(Vector3(0.36, 0.06, 0.24), Vector3(0.75, COUNTER_HEIGHT + 0.11, 0.0), LowPoly.solid_material(Color("4a78c0")))


## A little lantern, a folded checked blanket and a cooler on the counter.
func _build_general_display(wood_dark: Material) -> void:
	_box(Vector3(0.42, 0.1, 0.3), Vector3(-0.7, COUNTER_HEIGHT + 0.05, 0.05), LowPoly.solid_material(Color("c9413a")))
	_box(Vector3(0.42, 0.04, 0.3), Vector3(-0.7, COUNTER_HEIGHT + 0.12, 0.05), LowPoly.solid_material(Color("f2ede0")))
	_box(Vector3(0.36, 0.26, 0.26), Vector3(0.0, COUNTER_HEIGHT + 0.13, 0.05), LowPoly.solid_material(Color("3f7fc4")))
	_box(Vector3(0.38, 0.05, 0.28), Vector3(0.0, COUNTER_HEIGHT + 0.28, 0.05), LowPoly.solid_material(Color("f2ede0")))
	var lantern := MeshInstance3D.new()
	lantern.mesh = LowPoly.cylinder(0.09, 0.09, 0.22, 6)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffe08a")
	glow.emission_enabled = true
	glow.emission = Color("ffcf5a")
	lantern.material_override = glow
	lantern.position = Vector3(0.7, COUNTER_HEIGHT + 0.11, 0.05)
	add_child(lantern)
	_box(Vector3(0.2, 0.04, 0.2), Vector3(0.7, COUNTER_HEIGHT + 0.24, 0.05), wood_dark)


## Rods leaning against the counter, a bait tin and a few bobbers.
func _build_tackle_display(wood_dark: Material) -> void:
	for i: int in 3:
		var rod := _box(Vector3(0.04, 1.8, 0.04), Vector3(-0.9 + i * 0.18, 0.9, -DEPTH / 2.0 - 0.12), wood_dark if i != 1 else LowPoly.solid_material(Color("2a2a30")))
		rod.rotation.z = 0.12
	var tin := MeshInstance3D.new()
	tin.mesh = LowPoly.cylinder(0.14, 0.14, 0.14, 8)
	tin.material_override = LowPoly.solid_material(Color("9aa3a8"))
	tin.position = Vector3(0.1, COUNTER_HEIGHT + 0.07, 0.05)
	add_child(tin)
	var bobber_colors: Array[Color] = [Color("e8473c"), Color("f2c230"), Color("5fe0e8")]
	for i: int in 3:
		var bobber := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		sphere.radial_segments = 6
		sphere.rings = 3
		bobber.mesh = sphere
		bobber.material_override = LowPoly.solid_material(bobber_colors[i])
		bobber.position = Vector3(0.5 + i * 0.17, COUNTER_HEIGHT + 0.07, 0.0)
		add_child(bobber)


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
