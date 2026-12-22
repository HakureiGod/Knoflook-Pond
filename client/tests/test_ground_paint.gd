extends TestCase
## Tests for GroundPaint: the ground map, paths, clearings and the tile atlas.


func _paint() -> GroundPaint:
	var paint := GroundPaint.new(20.0)
	paint.fill(func(_x: float, z: float) -> int: return GroundPaint.Kind.BED if z < -6.0 else GroundPaint.Kind.GRASS)
	return paint


func test_fill_and_lookup() -> void:
	var paint := _paint()
	check_equal(paint.cells, 40, "0.5 m squares")
	check_equal(paint.kind_at(0.0, 0.0), GroundPaint.Kind.GRASS, "grass in the middle")
	check_equal(paint.kind_at(0.0, -8.0), GroundPaint.Kind.BED, "lake bed at the north")
	check_equal(paint.kind_at(50.0, 0.0), GroundPaint.Kind.GRASS, "outside the map counts as grass")


func test_paths_stay_out_of_the_water() -> void:
	var paint := _paint()
	paint.add_path([Vector2(0.0, 8.0), Vector2(0.0, -9.0)], 1.4)
	check(paint.on_path(Vector2(0.0, 2.0)), "the path runs through the grass")
	check_equal(paint.kind_at(0.0, -8.0), GroundPaint.Kind.BED, "but not into the water")
	check(not paint.on_path(Vector2(4.0, 2.0)), "well beside it is grass")
	check(paint.on_path(Vector2(1.4, 2.0), 1.0), "near it counts with a margin")


func test_paths_can_keep_off_sand() -> void:
	var paint := GroundPaint.new(10.0)
	paint.fill(func(_x: float, _z: float) -> int: return GroundPaint.Kind.SAND)
	paint.add_path([Vector2(0.0, 4.0), Vector2(0.0, -4.0)], 1.4, [GroundPaint.Kind.SAND])
	check(not paint.on_path(Vector2.ZERO), "a path runs out on the beach")


func test_clearings_are_short_grass_on_grass_only() -> void:
	var paint := _paint()
	paint.add_clearing(Vector2(0.0, -6.0), 2.0)
	check_equal(paint.kind_at(0.0, -5.0), GroundPaint.Kind.SHORT, "trampled grass")
	check_equal(paint.kind_at(0.0, -7.0), GroundPaint.Kind.BED, "the lake bed stays")


func test_smooth_curve_passes_its_points() -> void:
	var curve := GroundPaint.smooth([Vector2(0, 0), Vector2(3, 1), Vector2(6, 0)])
	check(curve.size() > 20, "a point every 0.2 m or so")
	check(curve[0].is_equal_approx(Vector2(0, 0)), "starts at the first point")
	check(curve[curve.size() - 1].is_equal_approx(Vector2(6, 0)), "ends at the last point")


func test_atlas_has_every_block() -> void:
	var image := GroundPaint.ATLAS.get_image()
	check_equal(image.get_width(), 68 * 8, "8 blocks")
	check_equal(image.get_height(), 68, "one row")
	check_equal(image.get_pixel(0, 0).to_html(false), "328464", "Knoflook Idle's thick grass")
	check_equal(image.get_pixel(68 * 2 + 20, 20).to_html(false), "bb7547", "the dirt patch's middle")


func test_detail_materials_keep_their_colour() -> void:
	var planks := LowPoly.planks_material(Color("8a6240"))
	check_equal(planks.albedo_color, Color("8a6240"), "the colour stays (the texture only tints it)")
	check(planks.albedo_texture == LowPoly.PLANKS, "boards")
	check(planks.uv1_triplanar, "wrapped round the shape")
	check_equal(planks.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON, "still toon lit")
	var rocks := LowPoly.multimesh(BoxMesh.new(), 2, LowPoly.STONE)
	var material := rocks.material_override as StandardMaterial3D
	check(material.vertex_color_use_as_albedo and material.albedo_texture == LowPoly.STONE, "copies keep their own colours, with stone")
	rocks.free()


func test_edge_fields() -> void:
	var paint := _paint()
	paint.add_path([Vector2(0.0, 8.0), Vector2(0.0, 0.0)], 1.6)
	var fields := paint.field_textures()
	var a := fields[0].get_image()
	var b := fields[1].get_image()
	var middle := paint.cell_of(0.1, 4.0)
	var beside := paint.cell_of(3.0, 4.0)
	var water := paint.cell_of(0.0, -8.0)
	check(a.get_pixelv(middle).r > 0.55, "inside the path")
	check(a.get_pixelv(beside).r < 0.05, "far from the path")
	check(b.get_pixelv(water).r > 0.95, "deep in the lake bed")
	check(a.get_pixelv(water).b > 0.95, "the lake bed counts as sand too")
	check(b.get_pixelv(middle).r < 0.05, "no lake bed on the grass")
	# The edge itself lies between the squares, where the field passes 0.5.
	var left := b.get_pixelv(paint.cell_of(5.0, -6.2)).r
	var right := b.get_pixelv(paint.cell_of(5.0, -5.8)).r
	check(left > 0.5 and right < 0.5, "the lake bed's edge is at z = -6")
