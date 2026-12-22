@tool
class_name PropVisuals
extends RefCounted
## How each prop looks: simple low-poly shapes (a model can replace any of them later, here in one
## place). Every prop faces -Z, standing on its origin. Props with a light (campfire, lantern) get
## an OmniLight3D named "Light" that PropLayer turns up at night.


static func build(prop_id: StringName) -> Node3D:
	var root := Node3D.new()
	match prop_id:
		&"cooler_box": _cooler(root)
		&"picnic_blanket": _blanket(root)
		&"lantern": _lantern(root)
		&"deck_chair": _deck_chair(root)
		&"beach_umbrella": _umbrella(root)
		&"campfire":
			_campfire(root)
			root.scale = Vector3.ONE * 1.3  # bigger than life so it reads at the low resolution
		&"golden_cup": _cup(root)
		_: _box(root, Vector3(0.4, 0.4, 0.4), Vector3(0, 0.2, 0), Color("b0b0b0"))  # unknown: a grey box
	return root


static func _cooler(root: Node3D) -> void:
	_box(root, Vector3(0.62, 0.38, 0.42), Vector3(0, 0.19, 0), Color("3f7fc4"))
	_box(root, Vector3(0.66, 0.08, 0.46), Vector3(0, 0.42, 0), Color("f2ede0"))
	_box(root, Vector3(0.3, 0.05, 0.06), Vector3(0, 0.5, 0), Color("2a2a30"))


static func _blanket(root: Node3D) -> void:
	var size := Vector2(1.7, 1.3)
	_box(root, Vector3(size.x, 0.02, size.y), Vector3(0, 0.01, 0), Color("c9413a"))
	for i: int in 4:  # white checks
		for j: int in 3:
			if (i + j) % 2 == 0:
				_box(root, Vector3(size.x / 4.0, 0.022, size.y / 3.0),
					Vector3(-size.x / 2.0 + size.x / 8.0 + i * size.x / 4.0, 0.012, -size.y / 2.0 + size.y / 6.0 + j * size.y / 3.0), Color("f2ede0"))
	_box(root, Vector3(0.42, 0.24, 0.3), Vector3(0.5, 0.14, -0.3), Color("a8743f"))  # the basket
	var handle := _box(root, Vector3(0.04, 0.2, 0.04), Vector3(0.5, 0.34, -0.3), Color("7a5236"))
	handle.rotation.z = 0.0


static func _lantern(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * 1.4  # bigger than life so it reads at the low resolution
	root.add_child(holder)
	_mesh(holder, LowPoly.cylinder(0.13, 0.15, 0.06, 6), Vector3(0, 0.03, 0), Color("2a2a30"))
	var glass := _mesh(holder, LowPoly.cylinder(0.1, 0.1, 0.24, 6), Vector3(0, 0.18, 0), Color("ffe08a"))
	_glow(glass, Color("ffcf5a"), 1.6)
	_mesh(holder, LowPoly.cone(0.15, 0.12, 6), Vector3(0, 0.36, 0), Color("2a2a30"))
	_mesh(holder, LowPoly.cylinder(0.03, 0.03, 0.08, 5), Vector3(0, 0.45, 0), Color("2a2a30"))
	_light(root, Vector3(0, 0.4, 0), Color("ffcf7a"), 5.0)


static func _deck_chair(root: Node3D) -> void:
	var wood := Color("9a6c48")
	for x: float in [-0.3, 0.3]:
		var back_leg := _box(root, Vector3(0.05, 0.05, 1.05), Vector3(x, 0.45, 0.25), wood)
		back_leg.rotation.x = 0.75
		var front_leg := _box(root, Vector3(0.05, 0.05, 0.7), Vector3(x, 0.25, -0.12), wood)
		front_leg.rotation.x = -0.8
	# Striped fabric: a seat and a sloping back.
	for i: int in 4:
		var color := Color("3f7fc4") if i % 2 == 0 else Color("f2ede0")
		var x := -0.24 + i * 0.16
		_box(root, Vector3(0.16, 0.03, 0.42), Vector3(x, 0.4, 0.0), color)
		var back := _box(root, Vector3(0.16, 0.03, 0.6), Vector3(x, 0.66, 0.36), color)
		back.rotation.x = 1.05


static func _umbrella(root: Node3D) -> void:
	_mesh(root, LowPoly.cylinder(0.03, 0.03, 2.3, 5), Vector3(0, 1.15, 0), Color("f2ede0"))
	var segments := 8
	for i: int in segments:
		var angle := TAU * i / segments
		var panel := Node3D.new()
		panel.position = Vector3(0, 2.25, 0)
		panel.rotation.y = angle
		root.add_child(panel)
		var slab := _box(panel, Vector3(0.62, 0.03, 1.15), Vector3(0, -0.25, -0.55), Color("d8433a") if i % 2 == 0 else Color("f2ede0"))
		slab.rotation.x = -0.42
	_mesh(root, LowPoly.cone(0.06, 0.12, 5), Vector3(0, 2.35, 0), Color("d8433a"))


static func _campfire(root: Node3D) -> void:
	for i: int in 8:  # a ring of stones
		var angle := TAU * i / 8.0
		var stone := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.13
		sphere.height = 0.18
		sphere.radial_segments = 5
		sphere.rings = 2
		stone.mesh = sphere
		stone.material_override = LowPoly.stone_material(Color("7c8189") if i % 2 == 0 else Color("8f949b"))
		stone.position = Vector3(sin(angle) * 0.5, 0.07, cos(angle) * 0.5)
		root.add_child(stone)
	for i: int in 3:  # logs in a little tent
		var wood_log := _mesh(root, LowPoly.cylinder(0.06, 0.06, 0.7, 5), Vector3(0, 0.18, 0), Color("6b4428"))
		wood_log.material_override = LowPoly.bark_material(Color("6b4428"))
		wood_log.rotation = Vector3(0.0, TAU * i / 3.0, 1.1)
	var flames := Node3D.new()
	flames.name = "Flames"
	root.add_child(flames)
	var colors: Array[Color] = [Color("ff8a2a"), Color("ffc23a"), Color("ff6a2a")]
	for i: int in 3:
		var flame := _mesh(flames, LowPoly.cone(0.16 - i * 0.03, 0.55 - i * 0.1, 5),
			Vector3((i - 1) * 0.08, 0.3, (i % 2) * 0.06), colors[i])
		_glow(flame, colors[i], 2.0)
	_light(root, Vector3(0, 0.6, 0), Color("ffa04a"), 7.0)


## A gold cup with two handles on a wooden foot.
static func _cup(root: Node3D) -> void:
	var gold := Color("f2c230")
	_box(root, Vector3(0.36, 0.14, 0.36), Vector3(0, 0.07, 0), Color("6b4428"))
	_box(root, Vector3(0.2, 0.07, 0.02), Vector3(0, 0.07, -0.185), Color("f2ede0"))
	_mesh(root, LowPoly.cylinder(0.05, 0.13, 0.12, 8), Vector3(0, 0.2, 0), gold)
	_mesh(root, LowPoly.cylinder(0.05, 0.05, 0.08, 8), Vector3(0, 0.3, 0), gold)
	_mesh(root, LowPoly.cylinder(0.23, 0.08, 0.32, 8), Vector3(0, 0.5, 0), gold)
	_mesh(root, LowPoly.cylinder(0.25, 0.25, 0.04, 8), Vector3(0, 0.67, 0), gold.lightened(0.25))
	for side: float in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.07
		ring.outer_radius = 0.11
		ring.rings = 8
		ring.ring_segments = 4
		var handle := _mesh(root, ring, Vector3(side * 0.24, 0.52, 0), gold)
		handle.rotation.x = PI / 2.0


static func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, at, color)


static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LowPoly.solid_material(color)
	instance.position = at
	parent.add_child(instance)
	return instance


static func _glow(instance: MeshInstance3D, color: Color, energy: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _light(root: Node3D, at: Vector3, color: Color, reach: float) -> void:
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = color
	light.omni_range = reach
	light.light_energy = 0.2
	light.position = at
	root.add_child(light)
