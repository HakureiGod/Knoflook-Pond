extends SceneTree
## Rebuilds tests/vectors/rule_vectors.json from the game's current rules and data.
## From the client folder:
##     godot --headless --path . -s res://tests/tools/export_rule_vectors.gd


## Same as RuleVectors.PATH (this runner can't name that class before the autoloads exist).
const VECTORS_PATH := "res://tests/vectors/rule_vectors.json"


func _initialize() -> void:
	await process_frame  # let the autoloads load the data
	var builder: GDScript = load("res://tests/rule_vectors.gd")
	var text: String = builder.call("build_text")
	var file := FileAccess.open(VECTORS_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("Wrote %s (%d bytes)." % [VECTORS_PATH, text.length()])
	quit()
