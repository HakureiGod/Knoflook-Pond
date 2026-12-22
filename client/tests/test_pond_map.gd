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
