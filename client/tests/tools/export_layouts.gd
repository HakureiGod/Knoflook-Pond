extends SceneTree
## Rebuilds data/layouts/<location>.json for every built location (see tests/layout_export.gd).
## From the client folder:
##     godot --headless --path . -s res://tests/tools/export_layouts.gd

var _exporter: GDScript


func _initialize() -> void:
	await process_frame  # let the autoloads load the data
	_exporter = load("res://tests/layout_export.gd")
	DirAccess.make_dir_recursive_absolute("res://data/layouts")
	var content_db: Node = root.get_node("ContentDB")
	for location_def: Object in content_db.call("all_locations"):
		if not location_def.call("is_built"):
			continue
		var location: Node3D = (load(location_def.get("scene_path")) as PackedScene).instantiate()
		root.add_child(location)
		await physics_frame
		await physics_frame
		var layout: Dictionary = _exporter.call("build", location_def, location)
		var path: String = _exporter.call("layout_path", location_def.get("id"))
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(_exporter.call("to_text", layout))
		file.close()
		var water_cells := 0
		for row: String in layout.water.rows:
			water_cells += row.count("1")
		print("Wrote %s: %d areas, %d water cells." % [path, layout.areas.size(), water_cells])
		location.queue_free()
		await process_frame
	quit()
