extends TestCase
## Tests for maps made in the editor: the land, the brushes, and what the game builds from it.

const Sculpt := preload("res://addons/pond_maps/sculpt.gd")


func test_new_land() -> void:
	var pond := PondMapData.create(40, PondMapData.Start.POND)
	check_equal(pond.heights.size(), 41 * 41, "a height per corner")
	check_near(pond.size(), 60.0, 0.001, "60 m")
	check(pond.height_at(0, 0) < -1.0, "a pond in the middle")
	check(pond.height_at(25, 25) > 0.3, "land round it")
	var flat := PondMapData.create(30, PondMapData.Start.FLAT)
	check_near(flat.height_at(3.3, -7.1), 0.5, 0.001, "flat")
	check_near(flat.height_at(999, 0), 0.5, 0.001, "past the edge: the edge")


func test_height_follows_the_triangles() -> void:
	var data := PondMapData.create(4, PondMapData.Start.FLAT)
	data.heights[2 * 5 + 2] = 2.0  # the middle corner, at 0, 0
	check_near(data.height_at(0, 0), 2.0, 0.001, "at the corner")
	check_near(data.height_at(0.75, 0), 1.25, 0.001, "halfway along an edge")
	check_near(data.height_at(0.75, 0.75), 1.25, 0.001, "halfway along the diagonal")
	data.water_level = 0.4
	check_near(data.height_at(0, 0), 1.6, 0.001, "higher water, lower land")


func test_ray_finds_the_ground() -> void:
	var data := PondMapData.create(40, PondMapData.Start.HILLS)
	var direction := Vector3(0.3, -1.0, -0.2).normalized()
	var hit := data.ray_hit(Vector3(1, 20, 5), direction)
	check(hit != Vector3.INF, "hits")
	check_near(hit.y, data.height_at(hit.x, hit.z), 0.01, "on the ground")
	check(data.ray_hit(Vector3(0, 20, 0), Vector3.UP) == Vector3.INF, "the sky")
	check(data.ray_hit(Vector3(100, 20, 0), Vector3.DOWN) == Vector3.INF, "next to the map")


func test_brushes() -> void:
	var data := PondMapData.create(40, PondMapData.Start.FLAT)
	var changed := Sculpt.stroke(data, Sculpt.Tool.RAISE, Vector2.ZERO, 6.0, 1.0, 0.5, 0.0, 0.1)
	check(data.height_at(0, 0) > 0.9, "raised")
	check_near(data.height_at(9, 0), 0.5, 0.001, "only under the brush")
	check(changed.has_point(Vector2i(20, 20)) and changed.size.x < 16, "says which squares")
	for i in 60:
		Sculpt.stroke(data, Sculpt.Tool.FLATTEN, Vector2.ZERO, 8.0, 1.0, 0.0, 0.5, 0.05)
	check_near(data.height_at(0, 0), 0.5, 0.01, "flat again")
	for i in 60:
		Sculpt.stroke(data, Sculpt.Tool.DIG, Vector2(-10, 0), 6.0, 1.0, 0.7, 0.0, 0.05)
	check_near(data.height_at(-10, 0), -Sculpt.POND_DEPTH, 0.1, "a pond")
	Sculpt.stroke(data, Sculpt.Tool.RAISE, Vector2(30, 30), 6.0, 1.0, 0.5, 0.0, 0.1)
	check(data.height_at(30, 30) > 0.5, "works at the edge of the map")


func test_the_game_gets_what_it_needs() -> void:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.POND)
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	spawn.position = Vector3(0, -5, 20)
	map.add_child(spawn)
	map.build()
	for part: String in ["Ground", "Water", "WaterSurface", "ShoreEdge", "DayNightCycle"]:
		check(map.has_node(part), "has %s" % part)
	check(spawn.position.y > map.height_at(0, 20), "the spawn is above the ground")
	check_equal(map.ground_paint.kind_at(0, 0), GroundPaint.Kind.BED, "a lake bed")
	map.free()


func test_plants() -> void:
	var data := PondMapData.create(40, PondMapData.Start.POND)
	check(data.suits_plant("pine", Vector2(25, 0)) and not data.suits_plant("pine", Vector2.ZERO), "trees on land")
	check(data.suits_plant("lily_pad", Vector2.ZERO) and not data.suits_plant("lily_pad", Vector2(25, 0)), "lilies on water")
	data.add_plant("pine", Vector2(25, 0), 1.0, 1.2)
	data.add_plant("grass", Vector2(24, 3), 2.0, 1.0)
	check_equal([data.plant_count(), data.plant_kind(1)], [2, "grass"], "both kept")
	check(not data.has_room("pine", Vector2(26, 0)) and data.has_room("pine", Vector2(25, 6)), "trees keep their distance")
	check(not data.remove_plants(Vector2(0, 0), 3.0), "nothing there")
	check(data.remove_plants(Vector2(25, 0), 1.0), "rubbed out")
	check_equal(data.plant_kind(0), "grass", "only that one")
	var way := data.water_direction(Vector2(20, 0))
	check(way.x < -0.9, "the water is that way")
	check(PondMapData.create(30, PondMapData.Start.FLAT).water_direction(Vector2.ZERO) == Vector2.ZERO, "no water")


func test_plants_are_drawn() -> void:
	var data := PondMapData.create(40, PondMapData.Start.FLAT)
	for i: int in 5:
		data.add_plant("pine", Vector2(i * 3.0, 4.0), 0.0, 1.0)
	data.add_plant("rock", Vector2(-5, 0), 0.0, 1.0)
	var layer := PlantLayer.new()
	layer.show_plants(data)
	var counts := layer.get_children().map(func(n: MultiMeshInstance3D) -> int: return n.multimesh.instance_count)
	check_equal(counts, [5, 5, 1], "five trunks, five crowns, a rock")
	layer.free()
	check_near(PlantLayer.standing(data, 3).origin.x, 9.0, 0.01, "where they were put")
	data.heights.fill(3.0)
	check_near(PlantLayer.standing(data, 3).origin.y, 3.0, 0.01, "and up with the ground")


func test_everything_can_be_built() -> void:
	for id: String in MapCatalog.PLANTS:
		var plant: Dictionary = MapCatalog.PLANTS[id]
		check(not MapCatalog.parts(id).is_empty(), "%s has a shape" % id)
		check(plant.group in MapCatalog.PLANT_GROUPS and plant.on in ["land", "shore", "water"], "%s is filed right" % id)
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.POND)
	for id: String in MapCatalog.OBJECTS:
		check(MapCatalog.OBJECTS[id].group in MapCatalog.OBJECT_GROUPS, "%s is filed right" % id)
		var object := MapObject.new()
		object.kind = StringName(id)
		object.position = Vector3(20, 50, 5)
		map.add_child(object)
		if id == "high_pond" or StringName(id) in MapParts.STAIRS:  # the map does this one; these need a cliff
			continue
		object.settle()
		object.build()
		check(object.get_node("Built").get_child_count() > 0, "%s builds something" % id)
		check(object.position.y < 3.0, "%s stands on the ground" % id)
	map.free()


func test_a_dock_opens_the_shore() -> void:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.POND)
	var dock := MapObject.new()
	dock.kind = &"dock"
	var z := 0.0
	while map.data.height_at(0, z) < 0.25:
		z += 0.1
	dock.position = Vector3(0, 0, z)
	map.add_child(dock)
	map.build()
	var gap := true
	var shore: Array = map._shore_line()
	for piece: Array in shore:
		var middle: Vector3 = (piece[0] + piece[1]) / 2.0
		if middle.z > 0.0 and absf(middle.x) < 0.6:
			gap = false
	check(gap and shore.size() > 100, "a gap just where the dock is")
	check(dock.rail_start() > -1.0, "the railings reach the land")
	var spots := map.get_children().filter(func(n: Node) -> bool: return n is FishingSpot)
	check(spots.size() > 8, "fishing along the shore")
	map.free()


## Flat land 4 m up with a pond in it, a hole down to the normal water 12 m further on.
func _high_land() -> PondMap:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.FLAT)
	for i: int in map.data.heights.size():
		map.data.heights[i] = 4.0 if i % 41 < 24 else -1.0
	map.build()
	var pond := MapObject.new()
	pond.kind = &"high_pond"
	pond.water_height = 3.7
	pond.position = Vector3(-6, 3.7, 0)
	map.add_child(pond)
	for i: int in 30:
		map.refresh_water()
		Sculpt.stroke(map.data, Sculpt.Tool.HIGH_POND, Vector2(-6, 0), 5.0, 0.5, 0.5, 3.7, 0.05)
	map.build()
	return map


func test_a_high_pond() -> void:
	var map := _high_land()
	var data := map.data
	check(data.is_wet(-6, 0) and data.height_at(-6, 0) < 2.5, "dug")
	check_near(data.water_at(-6, 0), 3.7, 0.01, "its own water")
	check(not data.is_wet(5, 0) and data.water_at(20, 0) == 0.0 and data.is_wet(20, 0), "the normal water stays")
	check(data.suits_plant("lily_pad", Vector2(-6, 0)) and not data.suits_plant("pine", Vector2(-6, 0)), "lilies, no trees")
	check_near(PlantLayer.standing(_with(data, "lily_pad", Vector2(-6, 0)), 0).origin.y, 3.7, 0.01, "lilies float on it")
	check(data.water_direction(Vector2(1, 0)).x < -0.9, "the nearest water")
	check_equal(map.ground_paint.kind_at(-6, 0), GroundPaint.Kind.BED, "a bed")
	var high := 0
	for piece: Array in map._shore_line():
		if piece[0].y > 3.0:
			high += 1
			check(absf(piece[0].y - 3.78) < 0.02 and Vector2(piece[0].x + 6.0, piece[0].z).length() < 8.0, "a wall along its shore")
	check(high > 15, "all round")
	# A bank that gets lower lets water out, until there's no pond.
	var pond := map.ponds()[0]
	pond.water_height = 9.0
	map.refresh_water()
	check(pond.position.y > 3.7 and pond.position.y < 4.1, "never over its bank")
	data.heights.fill(4.0)
	map.refresh_water()
	check(not data.is_wet(-6, 0) and data.pond_levels.is_empty(), "no hollow, no pond")
	map.free()


func test_a_high_pond_gets_a_bank_on_a_slope() -> void:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.FLAT)
	for i: int in map.data.heights.size():
		map.data.heights[i] = 1.0 + (i % 41) * 0.35
	var pond := MapObject.new()
	pond.kind = &"high_pond"
	map.add_child(pond)
	var level := map.data.height_at(0, 0) - 0.25
	pond.water_height = level
	for x: float in [0.0, -1.5, -3.0, -4.5, -6.0]:
		for i: int in 10:
			map.refresh_water()
			Sculpt.stroke(map.data, Sculpt.Tool.HIGH_POND, Vector2(x, 0), 4.0, 0.5, 0.5, level, 0.05)
	map.refresh_water()
	check_near(pond.position.y, level, 0.01, "holds its water")
	check(map.data.is_wet(0, 0) and map.data.is_wet(-6, 0), "one long pond")
	map.free()


func test_a_cliff() -> void:
	var data := PondMapData.create(40, PondMapData.Start.FLAT)
	Sculpt.stroke(data, Sculpt.Tool.CLIFF, Vector2.ZERO, 6.0, 1.0, 0.5, 4.5, 0.05)
	check_near(data.height_at(3, 3), 4.5, 0.01, "flat on top")
	check_near(data.height_at(8, 0), 0.5, 0.01, "at once down")
	Sculpt.stroke(data, Sculpt.Tool.CLIFF, Vector2.ZERO, 3.0, 0.0, 0.5, 1.0, 0.05)
	check_near(data.height_at(0, 0), 1.0, 0.01, "and cut out")


func test_a_waterfall() -> void:
	var map := _high_land()
	var begin := Waterfall.start(map.data, Vector2(0, 0))
	check(map.data.is_wet(begin[0].x, begin[0].y), "it starts in the pond")
	map.data.heights = Waterfall.with_gap(map.data, begin[0], Vector2.RIGHT, 2.0)
	map.refresh_water()
	check_near(map.data.water_at(-6, 0), 3.7, 0.05, "the gap doesn't empty it")
	var line := Waterfall.path(map.data, begin[0], Vector2.RIGHT)
	check(line[0].y > 3.5 and line[-1].y < 0.0, "from the pond down to the water")
	for i: int in range(6, line.size()):
		check(line[i].y <= line[i - 1].y + 0.001, "never uphill")
	check(Waterfall._steepest_drop(line).y > 3.0, "a real fall")
	var place := Node3D.new()
	Waterfall.build(place, map.data, Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(begin[0].x, 3.7, begin[0].y)), 2.0)
	check(place.has_node("Stream") and place.has_node("Spray"), "with spray")
	place.free()
	map.free()


func test_a_dock_in_a_high_pond() -> void:
	var map := _high_land()
	var dock := MapObject.new()
	dock.kind = &"dock"
	dock.position = Vector3(0, 0, 0)
	dock.rotation.y = PI / 2.0
	map.add_child(dock)
	dock.settle()
	check_near(dock.position.y, 3.7, 0.01, "level with that water")
	check(dock.rail_start() > -2.0, "its railings reach the land")
	map.free()


func _with(data: PondMapData, kind: String, spot: Vector2) -> PondMapData:
	data.add_plant(kind, spot, 0.0, 1.0)
	return data


func test_a_bridge_crosses_the_pond() -> void:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.POND)
	var ends := MapParts.crossing(map.data, Vector2(0, 14))
	check(ends.size() == 2, "it finds the other side")
	check(map.data.above_water(ends[0].x, ends[0].y) > 0.2 and map.data.above_water(ends[1].x, ends[1].y) > 0.2, "from bank to bank")
	check(MapParts.crossing(map.data, Vector2(1, 1)).size() == 2, "also from the middle of the water")
	check(MapParts.crossing(PondMapData.create(30, PondMapData.Start.FLAT), Vector2.ZERO).is_empty(), "nothing to cross")
	for kind: StringName in MapParts.CROSSINGS:
		var bridge := MapObject.new()
		bridge.kind = kind
		var way: Vector2 = ends[1] - ends[0]
		bridge.length = way.length()
		bridge.width = 2.0
		bridge.position = Vector3(ends[0].x, 0, ends[0].y)
		bridge.rotation.y = atan2(-way.x, -way.y)
		map.add_child(bridge)
		map.build()
		var line := MapParts.walkway(bridge, map.data)
		for i: int in line.size():
			var spot := bridge.transform * Vector3(0, 0, -line[i].x)
			check(line[i].y >= map.data.height_at(spot.x, spot.z) - 0.01, "%s over the ground" % kind)
			check(line[i].y > 0.1, "%s over the water" % kind)
			if i > 0:
				check(absf(line[i].y - line[i - 1].y) / (line[i].x - line[i - 1].x) < 0.9, "%s can be walked" % kind)
		for piece: Array in map._shore_line():
			var middle: Vector3 = bridge.transform.affine_inverse() * ((piece[0] + piece[1]) / 2.0)
			check(absf(middle.x) > 1.0 or middle.z > 0.0 or middle.z < -bridge.length, "%s opens the shore" % kind)
		check(bridge.find_child("Rails", true, false) != null, "%s has rails" % kind)
		map.remove_child(bridge)
		bridge.free()
	map.free()


func test_stairs_up_a_cliff() -> void:
	var map := PondMap.new()
	map.data = PondMapData.create(40, PondMapData.Start.FLAT)
	for i: int in map.data.heights.size():
		map.data.heights[i] = 4.5 if i % 41 < 20 else 0.5
	for spot: Vector2 in [Vector2(-3.0, 0.0), Vector2(2.0, 0.0)]:  # from the top, from the foot
		var begin := MapParts.stairs_start(map.data, spot)
		check(begin[1].x > 0.95, "down the cliff")
		check(map.data.height_at(begin[0].x, begin[0].y) > 4.2, "from its top")
		var stairs := MapObject.new()
		stairs.kind = &"stairs"
		stairs.position = Vector3(begin[0].x, 0, begin[0].y)
		stairs.rotation.y = atan2(-begin[1].x, -begin[1].y)
		map.add_child(stairs)
		stairs.settle()
		stairs.build()
		var line := MapParts.stair_line(stairs, map.data)
		check(line.size() == 3 and absf(line[2].y - 0.5) < 0.15, "all the way down")
		check(stairs.get_node("Built").get_child_count() > 1, "built")
		map.remove_child(stairs)
		stairs.free()
	map.free()
