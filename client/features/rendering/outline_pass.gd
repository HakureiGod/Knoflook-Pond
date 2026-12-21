class_name OutlinePass
extends MeshInstance3D
## The 1-pixel outlines (assets/shaders/pixel_outline.gdshader): a screen-covering quad that rides
## on the camera. OutlinePass.attach(camera) adds one; `enabled` turns the outlines on and off.

const SHADER := preload("res://assets/shaders/pixel_outline.gdshader")

static var enabled := true:
	set(value):
		enabled = value
		for pass_node: OutlinePass in _passes:
			pass_node.visible = value

static var _passes: Array[OutlinePass] = []


static func attach(camera: Camera3D) -> OutlinePass:
	var outline := OutlinePass.new()
	outline.name = "OutlinePass"
	camera.add_child(outline)
	return outline


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	var material := ShaderMaterial.new()
	material.shader = SHADER
	# First among see-through things, so text labels, rain and glows are drawn after it (on top).
	material.render_priority = Material.RENDER_PRIORITY_MIN
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0  # never culled: it covers the screen wherever the camera looks
	position = Vector3(0.0, 0.0, -1.0)
	visible = enabled
	_passes.append(self)


func _exit_tree() -> void:
	_passes.erase(self)
