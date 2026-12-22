extends TestCase
## Every game script compiles. A typing mistake in a script the other tests don't touch would
## otherwise only show up when the game reaches it.

const FOLDERS: Array[String] = ["res://core", "res://features", "res://locations", "res://autoloads"]


func test_every_script_compiles() -> void:
	var paths: Array[String] = []
	for folder: String in FOLDERS:
		_collect(folder, paths)
	check(paths.size() > 50, "found the scripts (%d)" % paths.size())
	for path: String in paths:
		var script := load(path) as GDScript
		check(script != null and script.can_instantiate(), "%s compiles" % path)


## Exports leave tests/ and the map editor out, so the game itself may not use anything from there.
func test_the_game_doesnt_need_the_tests() -> void:
	var names: Array[String] = []
	for folder: String in ["res://tests", "res://addons/pond_maps"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				var found := RegEx.create_from_string("(?m)^class_name (\\w+)").search(FileAccess.get_file_as_string(folder.path_join(file)))
				if found != null:
					names.append(found.get_string(1))
	check("LayoutExport" in names, "found the names")
	var paths: Array[String] = []
	for folder: String in FOLDERS:
		_collect(folder, paths)
	for path: String in paths:
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			var code := line.get_slice("#", 0)
			for used: String in names:
				check(RegEx.create_from_string("\\b%s\\b" % used).search(code) == null, "%s uses %s" % [path, used])
			check(not code.contains("res://tests/") and not code.contains("res://addons/pond_maps"), "%s loads from a folder that isn't exported" % path)


func _collect(folder: String, into: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			into.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		_collect(folder.path_join(sub), into)
