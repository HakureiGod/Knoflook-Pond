class_name CharacterPreview
extends SubViewportContainer
## A little stage of its own (separate 3D world) showing one character that sways gently around
## the front, so the face is mostly in view. Used by the character creator and the clothes shop.

var _root: Node3D
var _model: CharacterModel
var _sway_time := 0.0


func _init(size := Vector2i(300, 380)) -> void:
	custom_minimum_size = size
	stretch = true
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.size = size
	add_child(viewport)
	_root = Node3D.new()
	viewport.add_child(_root)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.7
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 0.4
	_root.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.08, 3.0)  # room above the head for tall hats
	camera.rotation_degrees.x = -7
	camera.fov = 45
	camera.current = true
	_root.add_child(camera)


func _process(delta: float) -> void:
	if is_visible_in_tree() and _model != null:
		_sway_time += delta
		_model.rotation.y = _sway()


## Shows this character (rebuilt from scratch, so any change shows).
func show_appearance(appearance: Appearance) -> void:
	if _model != null:
		_model.queue_free()
	_model = CharacterModel.create(appearance)
	_model.rotation.y = _sway()
	_root.add_child(_model)


func _sway() -> float:
	return PI + sin(_sway_time * 0.9) * 0.75
