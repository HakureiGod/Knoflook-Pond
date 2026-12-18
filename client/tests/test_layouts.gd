extends TestCase
## Checks that data/layouts/ (read by the server) matches the locations as they are built now.


func test_every_built_location_has_a_current_layout() -> void:
	for location_def: LocationDef in ContentDB.all_locations():
		if not location_def.is_built():
			continue
		var path := LayoutExport.layout_path(location_def.id)
		if not FileAccess.file_exists(path):
			check(false, "%s has no layout (run tests/tools/export_layouts.gd)" % location_def.id)
			continue
		var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(layout is Dictionary, "%s layout is valid JSON" % location_def.id)
		if not layout is Dictionary:
			continue
		check_equal(layout.get("source_hash"), LayoutExport.source_hash(location_def),
			"%s layout is up to date (rebuild with tests/tools/export_layouts.gd)" % location_def.id)


func test_layouts_contain_the_expected_areas() -> void:
	var pond: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LayoutExport.layout_path(&"forest_pond")))
	var kinds := {}
	for area: Dictionary in pond.areas:
		kinds[area.kind + ":" + area.id] = true
	for expected: String in ["fishing_spot:pier_end", "fishing_spot:east_shore", "stall:MarketStall", "signpost:quiet_lake"]:
		check(kinds.has(expected), "the pond layout has %s" % expected)
