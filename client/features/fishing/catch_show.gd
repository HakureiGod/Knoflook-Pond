class_name CatchShow
extends Node3D
## The caught fish held up high above someone's head, with turning rays and a burst of sparkles in
## the colour of its rarity. Goes with the "catch" pose (Poses): the player hops and spins for
## SPIN_SECONDS, then the fish pops up. For our own player and for others online.
##
##     CatchShow.put_on(visual, fish_id, weight_kg)   # when the pose starts
##     CatchShow.take_off(visual)                     # when it ends

const SPIN_SECONDS := 0.6
## How long the show goes on by itself, and how much longer per step of rarity.
const SECONDS := 2.4
const EXTRA_SECONDS_PER_RARITY := 0.5
const HEIGHT := 2.05
## Size of one pixel of the fish's sprite, in metres.
const PIXEL := 0.017
const POP_SECONDS := 0.22
const RAYS := 10
const SPARKLES := 12

var _fish: FishDef
var _weight := 1.0
var _time := 0.0
var _sprite: Sprite3D
var _rays: MeshInstance3D
var _sparkles: Array[MeshInstance3D] = []


static func put_on(visual: Node3D, fish_id: StringName, weight_kg: float) -> CatchShow:
	take_off(visual)
	var fish_def := ContentDB.fish(fish_id)
	if fish_def == null:
		return null
	var show := CatchShow.new()
	show.name = "CatchShow"
	show._fish = fish_def
	show._weight = weight_kg
	visual.add_child(show)
	return show


static func take_off(visual: Node3D) -> void:
	var old := visual.get_node_or_null("CatchShow")
	if old != null:
		old.name = "CatchShowOld"
		old.queue_free()


static func seconds_for(fish_def: FishDef) -> float:
	return SECONDS + EXTRA_SECONDS_PER_RARITY * int(fish_def.rarity)


## 1 for a fish of middling size for its kind; from 0.85 (the smallest) to 1.25 (the biggest).
static func size_of(fish_def: FishDef, weight_kg: float) -> float:
	var span := fish_def.weight_kg_max - fish_def.weight_kg_min
	var share := 0.5 if span <= 0.0 else clampf((weight_kg - fish_def.weight_kg_min) / span, 0.0, 1.0)
	return lerpf(0.85, 1.25, share)


func _ready() -> void:
	var color: Color = CatchCard.RARITY_COLORS[_fish.rarity]
	position.y = HEIGHT
	_sprite = Sprite3D.new()
	_sprite.texture = ContentDB.fish_sprite(_fish)
	_sprite.modulate = Color.WHITE if _fish.has_sprite() else _fish.placeholder_color
	_sprite.pixel_size = PIXEL
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD  # solid pixels, so it gets the 1-pixel outline
	add_child(_sprite)
	_rays = MeshInstance3D.new()
	_rays.mesh = _ray_mesh(0.62 + 0.12 * int(_fish.rarity))
	_rays.material_override = _flat(color.lightened(0.35))
	_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rays.position.z = -0.45  # behind the fish, as the camera sees it
	add_child(_rays)
	var diamond := SphereMesh.new()
	diamond.radius = 0.5
	diamond.height = 1.4
	diamond.radial_segments = 4
	diamond.rings = 1
	for i: int in SPARKLES:
		var sparkle := MeshInstance3D.new()
		sparkle.mesh = diamond
		sparkle.material_override = _flat(Color.WHITE if i % 2 == 0 else color.lightened(0.2))
		sparkle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sparkle)
		_sparkles.append(sparkle)
	_show()


func _process(delta: float) -> void:
	_time += delta
	_show()


func _show() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		global_basis = camera.global_basis  # flat towards whoever is watching
	var since := _time - SPIN_SECONDS + POP_SECONDS * 0.5  # it's already rising on the last turn
	visible = since > 0.0
	if not visible:
		return
	var pop := minf(since / POP_SECONDS, 1.0)
	var bounce := 1.0 + sin(pop * PI) * 0.35
	_sprite.scale = Vector3.ONE * maxf(pop * bounce * size_of(_fish, _weight), 0.01)
	_sprite.rotation.z = sin(_time * 5.0) * 0.12  # wriggling
	position.y = HEIGHT - 0.5 * (1.0 - pop) + 0.03 * sin(_time * 3.0)
	_rays.rotation.z = _time * 0.8
	_rays.scale = Vector3.ONE * maxf(pop * (1.0 + 0.06 * sin(_time * 6.0)), 0.01)
	# Sparkles shoot out once, then twinkle where they are.
	var out := 1.0 - pow(1.0 - minf(since / 0.5, 1.0), 3.0)
	for i: int in _sparkles.size():
		var angle := TAU * i / _sparkles.size() + 0.4 * (i % 3)
		var reach := (0.55 + 0.16 * (i % 4)) * out
		_sparkles[i].position = Vector3(cos(angle) * reach * 1.25, sin(angle) * reach, 0.05)
		var twinkle := 0.5 + 0.5 * sin(_time * 9.0 + i * 1.9)
		_sparkles[i].scale = Vector3.ONE * maxf(0.075 * twinkle, 0.001)


## Thin triangles round the middle, flat in the XY plane.
static func _ray_mesh(radius: float) -> ArrayMesh:
	var points := PackedVector3Array()
	for i: int in RAYS:
		var angle := TAU * i / RAYS
		var reach := radius * (1.0 if i % 2 == 0 else 0.72)
		points.append(Vector3.ZERO)
		points.append(Vector3(cos(angle - 0.14), sin(angle - 0.14), 0.0) * reach)
		points.append(Vector3(cos(angle + 0.14), sin(angle + 0.14), 0.0) * reach)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One flat colour, not outlined (drawn with the see-through things, after the outlines).
static func _flat(color: Color) -> StandardMaterial3D:
	var material := LowPoly.glow_material(color)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
