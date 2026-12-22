extends SceneTree
## Makes the pictures in icons/ of everything you can put in a map. Run it again after adding to
## MapCatalog or changing how something looks:
##     godot --path . -s res://addons/pond_maps/make_icons.gd

const SIZE := 96


func _initialize() -> void:
	_make.call_deferred()


func _make() -> void:
	DirAccess.make_dir_recursive_absolute("res://addons/pond_maps/icons")
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.5
	sun.rotation_degrees = Vector3(-45, 150, 0)
	view.add_child(sun)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c4d2dc")
	environment.ambient_light_energy = 0.8
	var sky := WorldEnvironment.new()
	sky.environment = environment
	view.add_child(sky)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)
	camera.make_current()
	for id: String in MapCatalog.PLANTS.keys() + MapCatalog.OBJECTS.keys():
		if id == "model" or (MapCatalog.OBJECTS.get(id, {}) as Dictionary).has("hidden"):
			continue
		var thing := Node3D.new()
		view.add_child(thing)
		if MapCatalog.PLANTS.has(id):
			for part: Dictionary in MapCatalog.parts(id):
				var visual := MeshInstance3D.new()
				visual.mesh = LowPoly.flat_shaded(part.mesh)
				visual.material_override = LowPoly.solid_material(part.colors[2 if id == "flowers" and part.colors.size() > 2 else 0])
				if part.detail != null:
					LowPoly.with_detail(visual.material_override, part.detail)
				visual.transform = part.at
				thing.add_child(visual)
		elif id == "signpost":
			SignpostVisual.build(thing, "Lake")
		elif id == "waterfall":
			var data := PondMapData.create(8, PondMapData.Start.FLAT)
			for i: int in data.heights.size():
				data.heights[i] = 3.0 if i / 9 < 4 else 0.0
			Waterfall.build(thing, data, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3, -1.5)), 2.0)
			thing.get_node("Spray").free()
		else:
			var object := MapObject.new()
			object.kind = StringName(id)
			object.length = 6.0 if object.kind in MapParts.CROSSINGS else 3.0
			thing.add_child(object)
			if id == "dock" or object.kind in MapParts.CROSSINGS or object.kind in MapParts.STAIRS:
				thing.rotation.y = 2.4 if id == "dock" else 0.9 if object.kind in MapParts.CROSSINGS else 0.4
		await process_frame
		var box := AABB()
		for node: Node in thing.find_children("*", "MeshInstance3D", true, false):
			var visual := node as MeshInstance3D
			var part_box := visual.global_transform * visual.get_aabb()
			box = part_box if box.size == Vector3.ZERO else box.merge(part_box)
		camera.position = box.get_center() + Vector3(0.45, 0.4, -1.0).normalized() * 20.0
		camera.look_at(box.get_center())
		camera.size = maxf(box.size.length() * 0.86, 0.2)
		await process_frame
		await process_frame
		view.get_texture().get_image().save_png("res://addons/pond_maps/icons/%s.png" % id)
		thing.queue_free()
		await process_frame
	print("Icons made.")
	quit()
