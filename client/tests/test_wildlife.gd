extends TestCase
## Tests for the water map the animals use.


func test_water_maps_load_for_built_locations() -> void:
	for location_id: StringName in [&"forest_pond", &"quiet_lake", &"mountain_lake", &"coast_pier"]:
		var map := WaterMap.load_for(location_id)
		check(map != null, "%s has a water map" % location_id)
		if map == null:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var spot := map.random_open_water(rng, 1.2)
		check(spot != Vector2.INF and map.is_open_water(spot.x, spot.y, 1.2), "%s has open water" % location_id)


func test_forest_pond_water_and_land() -> void:
	var map := WaterMap.load_for(&"forest_pond")
	check(map.is_water(0.0, 0.0), "the middle of the pond is water")
	check(not map.is_water(0.0, 20.0), "the spawn area is land")
	check(not map.water_path(Vector2(0, 0), Vector2(0, 20)), "a straight swim to the spawn would cross land")
	check(map.near_water(0.0, 10.5, 2.0), "the shore by the pier is near water")
