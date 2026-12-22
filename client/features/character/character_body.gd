class_name CharacterBody
extends Node3D
## A character modelled in Blender (assets/characters/, made from art/characters/ by
## tools/export_characters.py): it has a skeleton and plays its movements. Belongs to CharacterModel.
## Faces -Z and stands on y = 0, like the characters built from shapes.
##
## Things that go on it (hats, scarves...) are placed as if it stands still, in `on_head` and `on_torso`;
## they follow the skeleton from there.

const HUMAN := "res://assets/characters/human.glb"
const HAIR := "res://assets/characters/hair.glb"
const SHOES := Color("5a3b2c")
const EYES := Color("1f1f24")
## Movements that end by themselves; all others go round.
const ONCE: Array[StringName] = [&"jump", &"land"]
const BLEND := 0.12
const LAND_SECONDS := 0.3
## In the air for less than this doesn't count (bumps in the ground).
const AIR_SECONDS := 0.07
## From this speed on they run (m/s; walking is Player.WALK_SPEED).
const RUN_FROM := 4.6

## A mesh with its faces in slightly different shades (see _faceted), made once per mesh.
static var _meshes: Dictionary = {}

var on_head: Node3D
var on_torso: Node3D
var _hand: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _clip: StringName = &""
var _speed := 0.0
var _rising := false
var _airborne := false
var _fishing := false
var _air_time := 0.0
var _land_left := 0.0


static func create(skin: Color, shirt: Color, trousers: Color) -> CharacterBody:
	var body := CharacterBody.new()
	body.name = "Body"
	var scene := (load(HUMAN) as PackedScene).instantiate() as Node3D
	scene.rotation.y = PI  # Blender's front is +Z here
	body.add_child(scene)
	body._skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	body._player = scene.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: StringName in body._player.get_animation_list():
		body._player.get_animation(clip).loop_mode = Animation.LOOP_NONE if clip in ONCE else Animation.LOOP_LINEAR
	paint(scene, {"Skin": skin, "Shirt": shirt, "Trousers": trousers, "Shoes": SHOES, "Eyes": EYES})
	body.on_head = body._follow("Neck", Transform3D.IDENTITY)
	body.on_torso = body._follow("Chest", Transform3D.IDENTITY)
	body._hand = body._follow("Arm.R", Transform3D(Basis(), Vector3(0.21, 0.385, 0.0)))
	body._play(&"idle", 1.0)
	return body


## Puts on a hairstyle from hair.glb ("bald" or an unknown one: nothing). Under a hat only its sides
## and back are left.
func wear_hair(style: StringName, color: Color, under_hat: bool) -> void:
	var styles := (load(HAIR) as PackedScene).instantiate() as Node3D
	for part: String in [String(style), "%s_top" % style]:
		var hair := styles.find_child(part, true, false) as MeshInstance3D
		if hair == null or (under_hat and part.ends_with("_top")):
			continue
		var visual := MeshInstance3D.new()
		visual.name = "Hair_%s" % part
		visual.mesh = hair.mesh
		visual.rotation.y = PI
		on_head.add_child(visual)
		paint(visual, {"Hair": color})
	styles.free()


## Puts on a hat that was modelled for this head (hat_<shape> in hair.glb). False if there's none.
func wear_hat(shape: StringName, color: Color) -> bool:
	var models := (load(HAIR) as PackedScene).instantiate() as Node3D
	var hat := models.find_child("hat_%s" % shape, true, false) as MeshInstance3D
	if hat != null:
		var visual := MeshInstance3D.new()
		visual.name = "Hat"
		visual.mesh = hat.mesh
		visual.rotation.y = PI
		on_head.add_child(visual)
		paint(visual, {"Main": color, "Dark": color.darkened(0.16), "Light": color.lightened(0.35),
			"Band": Color("26365a"), "Visor": Color("1c1c22"), "Badge": Color("f2c230")})
	models.free()
	return hat != null


## What its feet are doing: speed along the ground and upwards (m/s), and whether it's off the ground.
func set_motion(speed: float, up_speed: float, airborne: bool, fishing: bool) -> void:
	_speed = speed
	_rising = up_speed > 0.0
	if _airborne and not airborne and _air_time > 0.2:
		_land_left = LAND_SECONDS
	if not airborne:
		_air_time = 0.0
	_airborne = airborne
	_fishing = fishing


## Where the right hand is (global), for the fishing rod.
func hand_position() -> Vector3:
	return _hand.global_position


func _process(delta: float) -> void:
	_land_left = maxf(_land_left - delta, 0.0)
	if _airborne:
		_air_time += delta


## Plays the movement that goes with a pose (Poses).
func show_pose(pose: StringName) -> void:
	if Poses.is_sitting(pose):
		_play(&"sit_fish" if _fishing else &"sit", 1.0)
	elif pose in [&"wave", &"cheer", &"dance", &"nap", &"play_guitar", &"play_ocarina", &"catch"]:
		_play(pose, 1.0)
	elif _airborne and _air_time > AIR_SECONDS:
		_play(&"jump" if _rising else &"fall", 1.0)
	elif pose == &"crouch":
		if _speed > 0.3:
			_play(&"crouch_walk", clampf(_speed / Player.CROUCH_SPEED, 0.5, 1.4))
		else:
			_play(&"crouch", 1.0)
	elif _speed > RUN_FROM:
		_play(&"run", clampf(_speed / Player.RUN_SPEED, 0.8, 1.5) * 1.15)
	elif _speed > 0.3:
		_play(&"walk", clampf(_speed / Player.WALK_SPEED, 0.4, 1.4) * 1.25)
	elif _land_left > 0.0:
		_play(&"land", 1.0)
	else:
		_play(&"fish" if _fishing else &"idle", 1.0)


func _play(clip: StringName, speed: float) -> void:
	_player.speed_scale = speed
	if clip != _clip:
		_clip = clip
		_player.play(clip, 0.04 if clip == &"land" else BLEND)


## The movement being played.
func clip() -> StringName:
	return _clip


## A node that follows a bone. Its children are placed as in the standing character, facing -Z.
func _follow(bone: String, at: Transform3D) -> Node3D:
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_name = bone
	var inside := Node3D.new()
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))
	inside.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * at
	holder.add_child(inside)
	return inside


## Gives every surface the colour that goes with its material's name in Blender.
static func paint(root: Node3D, colors: Dictionary) -> void:
	for node: Node in [root] + root.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		if visual == null or visual.mesh == null:
			continue
		if not _meshes.has(visual.mesh):
			_meshes[visual.mesh] = _faceted(visual.mesh)
		visual.mesh = _meshes[visual.mesh]
		for surface: int in visual.mesh.get_surface_count():
			var material := LowPoly.vertex_color_material()
			material.albedo_color = colors.get(visual.mesh.surface_get_name(surface), Color.MAGENTA)
			visual.set_surface_override_material(surface, material)


## The same mesh with each face a little lighter or darker, by where it looks. The game's flat light has
## only a light and a dark tone, which would hide most of the polygons.
static func _faceted(mesh: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var shades := PackedColorArray()
		for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			var shade := 1.0 - 0.20 * pow(absf(normal.x), 1.5) - 0.12 * maxf(-normal.y, 0.0) \
				+ 0.09 * maxf(normal.y, 0.0) - 0.07 * maxf(-normal.z, 0.0)
			shade = snappedf(shade, 0.04)
			shades.append(Color(shade, shade, shade))
		arrays[Mesh.ARRAY_COLOR] = shades
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := mesh.surface_get_material(surface)
		result.surface_set_name(surface, material.resource_name if material != null else "")
	return result
