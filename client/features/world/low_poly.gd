class_name LowPoly
extends RefCounted
## Shared helpers for building the faceted low-poly look from code.
## Used by locations; keeps each location script about *what* to place, not *how*.


## Copies a mesh so every triangle has its own face normal (faceted instead of smooth).
static func flat_shaded(source: Mesh) -> ArrayMesh:
	var arrays: Array = source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0, indices.size(), 3):
		var a: Vector3 = vertices[indices[i]]
		var b: Vector3 = vertices[indices[i + 1]]
		var c: Vector3 = vertices[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		for point: Vector3 in [a, b, c]:
			st.set_normal(normal)
			st.add_vertex(point)
	return st.commit()


## Adds one upward-facing triangle with its own normal and colour (for terrain).
static func add_flat_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.y < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for point: Vector3 in [a, b, c]:
		st.set_color(color)
		st.set_normal(normal)
		st.add_vertex(point)


## A cone, e.g. for tree crowns and grass tufts. `segments` sets how faceted it looks.
static func cone(radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	return mesh


static func cylinder(top_radius: float, bottom_radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	return mesh


## Many copies of one mesh in a single draw call; each copy gets its own transform and colour.
static func multimesh(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_colors = true
	data.mesh = flat_shaded(mesh)
	data.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = data
	instance.material_override = vertex_color_material()
	return instance


## Material that takes its colour from mesh vertices or MultiMesh instance colours.
static func vertex_color_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	return toon(material)


static func solid_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return toon(material)


## How soft the edge between lit and shade is in toon lighting (0 = a hard line).
const TOON_SOFTNESS := 0.04


## The game's flat look: light in a few hard tones (lit, shade, shadow) instead of smooth
## shading, and no shine. Every lit material goes through here.
static func toon(material: StandardMaterial3D) -> StandardMaterial3D:
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.roughness = TOON_SOFTNESS  # in toon mode roughness is how soft the light/shade edge is
	return material


## Self-lit material for flames, lantern glass and other things that glow.
static func glow_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
