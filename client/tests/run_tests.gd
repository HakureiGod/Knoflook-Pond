extends SceneTree
## Runs every client/tests/test_*.gd and reports failures.
##
## From the client folder:
##     godot --headless --path . -s res://tests/run_tests.gd
## Exits with code 1 if any test fails (useful for automatic checks later).


func _initialize() -> void:
	await process_frame  # let the autoloads (ContentDB, GameSession) finish loading
	var total := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var test: TestCase = load("res://tests/" + file).new()
		for method: Dictionary in test.get_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			test.current_test = "%s %s" % [file, method_name]
			var failures_before := test.failures.size()
			test.call(method_name)
			total += 1
			if test.failures.size() > failures_before:
				failed += 1
		for failure: String in test.failures:
			printerr("FAIL ", failure)
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
