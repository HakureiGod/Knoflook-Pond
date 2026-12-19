class_name FloatingNote
extends Node3D
## One music note (a round head and a stem) drifting up and fading out, then gone.

const SECONDS := 1.6

var _age := 0.0
var _material: StandardMaterial3D
var _drift := 0.0


func setup(color: Color) -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.13
	sphere.radial_segments = 6
	sphere.rings = 3
	head.mesh = sphere
	head.material_override = _material
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)
	var stem := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.26, 0.025)
	stem.mesh = box
	stem.material_override = _material
	stem.position = Vector3(0.075, 0.13, 0.0)
	stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stem)
	_drift = randf_range(-0.5, 0.5)
	scale = Vector3.ONE * 1.4  # bigger than life so it reads at the low resolution


func _process(delta: float) -> void:
	_age += delta
	position += Vector3(_drift * 0.25, 0.9, 0.0) * delta
	rotation.z = sin(_age * 5.0) * 0.3
	_material.albedo_color.a = 1.0 - clampf(_age / SECONDS, 0.0, 1.0)
	if _age >= SECONDS:
		queue_free()
