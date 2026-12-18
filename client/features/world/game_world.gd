extends Control
## The play screen: loads a location into the low-resolution viewport, places the player at the
## location's SpawnPoint and sets up the camera. UI (HUD, menus) sits on top at full resolution.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const PLAYER_SCENE: PackedScene = preload("res://features/player/player.tscn")
const CAMERA_SCENE: PackedScene = preload("res://features/camera/follow_camera.tscn")

## Which location to load (an id from data/locations.json).
@export var location_id: StringName = &"forest_pond"

@onready var _pixels: PixelViewport = %PixelViewport
@onready var _location_label: Label = %LocationLabel
@onready var _back_button: Button = %BackButton

var player: Player
var camera: FollowCamera


func _ready() -> void:
	_back_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(BOOT_SCENE))
	load_location(location_id)


func load_location(id: StringName) -> void:
	var location_def := ContentDB.location(id)
	if location_def == null or not location_def.is_built():
		push_error("GameWorld: location '%s' is unknown or has no scene." % id)
		return
	var location: Node3D = (load(location_def.scene_path) as PackedScene).instantiate()
	_pixels.add_world(location)
	_location_label.text = location_def.display_name

	var spawn := location.get_node_or_null("SpawnPoint") as Node3D
	player = PLAYER_SCENE.instantiate()
	player.position = spawn.global_position if spawn != null else Vector3.ZERO
	location.add_child(player)

	camera = CAMERA_SCENE.instantiate()
	camera.target = player
	if spawn != null:
		camera.face(-spawn.global_basis.z)
	location.add_child(camera)
