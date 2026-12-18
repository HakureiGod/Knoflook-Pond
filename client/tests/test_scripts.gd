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


func _collect(folder: String, into: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			into.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		_collect(folder.path_join(sub), into)
