@tool
class_name MapCatalog
extends RefCounted
## Everything you can put in a Pond Maps map. Two sorts:
##
## PLANTS (trees, rocks, grass...): painted with a brush, kept as numbers in PondMapData and drawn all
## at once per kind (PlantLayer), so there can be thousands.
## OBJECTS (stalls, seats, docks...): separate MapObject nodes you can click and move.

## `clear`: metres between two of them when scattering. `block`: [radius, height] of the invisible post
## the player bumps into ([] = walk through). `on`: land, shore (shallow water) or water.
## `sizes`: smallest and largest when scattering.
const PLANTS := {
	"pine": {"name": "Pine", "group": "Trees", "clear": 2.6, "block": [0.2, 3.8], "on": "land", "sizes": [0.8, 1.5]},
	"oak": {"name": "Oak", "group": "Trees", "clear": 3.2, "block": [0.25, 3.8], "on": "land", "sizes": [0.8, 1.4]},
	"autumn_oak": {"name": "Autumn oak", "group": "Trees", "clear": 3.2, "block": [0.25, 3.8], "on": "land", "sizes": [0.8, 1.4]},
	"birch": {"name": "Birch", "group": "Trees", "clear": 2.4, "block": [0.16, 4.0], "on": "land", "sizes": [0.8, 1.3]},
	"snowy_pine": {"name": "Snowy pine", "group": "Trees", "clear": 2.6, "block": [0.2, 3.8], "on": "land", "sizes": [0.8, 1.5]},
	"dead_tree": {"name": "Dead tree", "group": "Trees", "clear": 2.6, "block": [0.2, 3.0], "on": "land", "sizes": [0.8, 1.3]},
	"palm": {"name": "Palm", "group": "Trees", "clear": 2.8, "block": [0.2, 4.0], "on": "land", "sizes": [0.8, 1.3]},
	"willow": {"name": "Willow", "group": "Trees", "clear": 3.6, "block": [0.28, 3.4], "on": "land", "sizes": [0.8, 1.3]},
	"fallen_log": {"name": "Fallen log", "group": "Trees", "clear": 2.4, "block": [0.5, 0.5], "on": "land", "sizes": [0.8, 1.3]},
	"stump": {"name": "Stump", "group": "Trees", "clear": 2.0, "block": [0.32, 0.5], "on": "land", "sizes": [0.8, 1.3]},
	"bush": {"name": "Bush", "group": "Rocks and plants", "clear": 1.5, "block": [0.4, 0.8], "on": "land", "sizes": [0.7, 1.3]},
	"rock": {"name": "Rock", "group": "Rocks and plants", "clear": 1.6, "block": [0.4, 0.5], "on": "land", "sizes": [0.5, 1.5]},
	"boulder": {"name": "Boulder", "group": "Rocks and plants", "clear": 3.5, "block": [1.05, 1.6], "on": "land", "sizes": [0.8, 1.7]},
	"grass": {"name": "Grass", "group": "Rocks and plants", "clear": 0.6, "block": [], "on": "land", "sizes": [0.7, 1.4]},
	"flowers": {"name": "Flowers", "group": "Rocks and plants", "clear": 0.7, "block": [], "on": "land", "sizes": [0.8, 1.2]},
	"fern": {"name": "Fern", "group": "Rocks and plants", "clear": 0.8, "block": [], "on": "land", "sizes": [0.7, 1.3]},
	"mushroom": {"name": "Mushroom", "group": "Rocks and plants", "clear": 0.9, "block": [], "on": "land", "sizes": [0.7, 1.4]},
	"reeds": {"name": "Reeds", "group": "Water plants", "clear": 0.35, "block": [], "on": "shore", "sizes": [0.7, 1.2]},
	"lily_pad": {"name": "Lily pad", "group": "Water plants", "clear": 1.0, "block": [], "on": "water", "sizes": [0.6, 1.3]},
}

## `room`: metres round it that scattering leaves free (and clears when it's put down).
## `settings`: what can be changed on it: size, length, width, water_height, destination. `hidden`: not on the shelf.
## `span`: drag from one end to the other; the object stands at the start ("from") or in the "middle".
const OBJECTS := {
	"bridge": {"name": "Wooden bridge", "group": "Bridges and stairs", "room": 1.4, "span": "from", "settings": ["length", "width"], "help": "Click near the water and it goes to the other side by itself. Or press on one side and drag to the other: that works over a gap between cliffs too."},
	"stone_bridge": {"name": "Stone bridge", "group": "Bridges and stairs", "room": 1.6, "span": "from", "settings": ["length", "width"], "help": "Click near the water and it goes to the other side by itself. Or press on one side and drag to the other."},
	"stepping_stones": {"name": "Stepping stones", "group": "Bridges and stairs", "room": 1.0, "span": "from", "settings": ["length", "width"], "help": "Click near the water, or press on one side and drag to the other."},
	"stairs": {"name": "Wooden stairs", "group": "Bridges and stairs", "room": 1.4, "settings": ["width"], "help": "Click at the top or the foot of a cliff. They make themselves long enough."},
	"stone_steps": {"name": "Stone steps", "group": "Bridges and stairs", "room": 1.4, "settings": ["width"], "help": "Click at the top or the foot of a cliff. They make themselves long enough."},
	"cabin": {"name": "Cabin", "group": "Walls and buildings", "room": 3.2, "settings": ["size"], "help": "The door doesn't open."},
	"tent": {"name": "Tent", "group": "Walls and buildings", "room": 1.9, "settings": ["size"], "help": ""},
	"well": {"name": "Well", "group": "Walls and buildings", "room": 1.3, "settings": ["size"], "help": ""},
	"stone_arch": {"name": "Stone arch", "group": "Walls and buildings", "room": 2.2, "settings": ["size"], "help": "Players can walk through it."},
	"gate": {"name": "Gate", "group": "Walls and buildings", "room": 1.4, "settings": ["width"], "help": "Players can walk through it."},
	"stone_wall": {"name": "Stone wall", "group": "Walls and buildings", "room": 0.7, "span": "middle", "settings": ["length"], "help": "Press where it starts and drag to where it ends. It follows the ground."},
	"high_pond": {"name": "High pond", "group": "Water", "hidden": true, "room": 0.0, "settings": ["water_height"], "help": ""},
	"waterfall": {"name": "Waterfall", "group": "Water", "room": 1.0, "settings": ["width"], "help": "Click at the edge of a high pond, or on top of a cliff. The water finds its own way down to the next water."},
	"rowing_boat": {"name": "Rowing boat", "group": "Water", "room": 1.4, "settings": ["size"], "help": "Floats on the water, for show."},
	"dock": {"name": "Dock", "group": "Water", "room": 1.4, "settings": ["length"], "help": "Snaps to the shore and points out over the water. Has a fishing spot and two seats at the end."},
	"fish_stall": {"name": "Fish stall", "group": "Useful", "room": 2.6, "settings": [], "help": "Players sell their fish here."},
	"clothes_stall": {"name": "Clothes stall", "group": "Useful", "room": 2.6, "settings": [], "help": "Players buy clothes here."},
	"tackle_stall": {"name": "Tackle stall", "group": "Useful", "room": 2.6, "settings": [], "help": "Players buy fishing gear here."},
	"general_stall": {"name": "General store", "group": "Useful", "room": 2.6, "settings": [], "help": "Players buy props here."},
	"signpost": {"name": "Signpost", "group": "Useful", "room": 1.5, "settings": ["destination"], "help": "Takes players to another place. Pick which one below."},
	"notice_board": {"name": "Notice board", "group": "Useful", "room": 1.8, "settings": [], "help": "Records and today's requests."},
	"stone_pile": {"name": "Skipping stones", "group": "Useful", "room": 1.4, "settings": [], "help": "Players skip stones from here. Point it at the water."},
	"bench": {"name": "Bench", "group": "Seats and extras", "room": 1.4, "settings": [], "help": "A place to sit."},
	"log": {"name": "Log seat", "group": "Seats and extras", "room": 1.2, "settings": [], "help": "A place to sit, nice round a campfire."},
	"campfire": {"name": "Campfire", "group": "Seats and extras", "room": 1.6, "settings": [], "help": "Gives light."},
	"lantern": {"name": "Lantern", "group": "Seats and extras", "room": 0.5, "settings": ["size"], "help": "Gives light."},
	"fence": {"name": "Fence", "group": "Walls and buildings", "room": 0.6, "span": "middle", "settings": ["length"], "help": "Press where it starts and drag to where it ends. It follows the ground."},
	"picnic_blanket": {"name": "Picnic", "group": "Seats and extras", "room": 1.2, "settings": ["size"], "help": ""},
	"cooler_box": {"name": "Cooler", "group": "Seats and extras", "room": 0.6, "settings": ["size"], "help": ""},
	"deck_chair": {"name": "Deck chair", "group": "Seats and extras", "room": 1.0, "settings": [], "help": "A place to sit."},
	"beach_umbrella": {"name": "Umbrella", "group": "Seats and extras", "room": 1.2, "settings": ["size"], "help": ""},
	"crate": {"name": "Crate", "group": "Seats and extras", "room": 0.8, "settings": ["size"], "help": ""},
	"barrel": {"name": "Barrel", "group": "Seats and extras", "room": 0.7, "settings": ["size"], "help": ""},
	"wood_pile": {"name": "Wood pile", "group": "Seats and extras", "room": 1.1, "settings": ["size"], "help": ""},
	"model": {"name": "Model", "group": "Your models", "room": 1.0, "settings": ["size"], "help": "One of your own models."},
}

const PLANT_GROUPS: Array[String] = ["Trees", "Rocks and plants", "Water plants"]
const OBJECT_GROUPS: Array[String] = ["Bridges and stairs", "Water", "Walls and buildings", "Useful", "Seats and extras", "Your models"]
## Put .glb, .gltf, .blend or .tscn files here to place your own models.
const MODELS_DIR := "res://assets/models"

static var _parts: Dictionary = {}


static func model_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	if DirAccess.dir_exists_absolute(MODELS_DIR):
		for file: String in DirAccess.get_files_at(MODELS_DIR):
			if file.get_extension().to_lower() in ["glb", "gltf", "blend", "tscn"]:
				paths.append(MODELS_DIR.path_join(file))
	return paths


## What a plant is made of: [{mesh, at: Transform3D, colors: Array[Color], detail: Texture2D or null,
## shadow: bool}]. The origin is where it stands. Each plant gets one of the colours.
static func parts(plant: String) -> Array:
	if not _parts.has(plant):
		_parts[plant] = _make_parts(plant)
	return _parts[plant]


static func _make_parts(plant: String) -> Array:
	var bark := [Color("8e5252")]
	var greens := [Color("328464"), Color("2d7a5d"), Color("2a6f55"), Color("3a8f6c")]
	var oranges := [Color("c8743a"), Color("d28a3c"), Color("b85a34")]
	match plant:
		"pine":
			return [_part(LowPoly.cylinder(0.12, 0.18, 1.2, 5), Vector3(0, 0.6, 0), bark, LowPoly.BARK),
				_part(LowPoly.cone(1.1, 2.6, 6), Vector3(0, 2.5, 0), greens, LowPoly.LEAVES)]
		"snowy_pine":
			return [_part(LowPoly.cylinder(0.12, 0.18, 1.2, 5), Vector3(0, 0.6, 0), bark, LowPoly.BARK),
				_part(LowPoly.cone(1.1, 2.6, 6), Vector3(0, 2.5, 0), [Color("3b7f78"), Color("35736e")], LowPoly.LEAVES),
				_part(LowPoly.cone(0.62, 1.42, 6), Vector3(0, 3.14, 0), [Color("eef4f8")])]
		"oak", "autumn_oak":
			var leaves: Array = greens if plant == "oak" else oranges
			return [_part(LowPoly.cylinder(0.15, 0.24, 1.7, 5), Vector3(0, 0.85, 0), bark, LowPoly.BARK),
				_part(_ball(1.25, 1.9, 7, 3), Vector3(0, 2.4, 0), leaves, LowPoly.LEAVES),
				_part(_ball(0.85, 1.3, 6, 3), Vector3(0.45, 3.2, 0.25), leaves, LowPoly.LEAVES)]
		"birch":
			return [_part(LowPoly.cylinder(0.09, 0.14, 2.4, 5), Vector3(0, 1.2, 0), [Color("e4e0d4")], LowPoly.BARK),
				_part(_ball(0.8, 2.3, 6, 4), Vector3(0, 3.0, 0), [Color("7fae52"), Color("8dba5c"), Color("71a04a")], LowPoly.LEAVES)]
		"dead_tree":
			var grey := [Color("7b6a62"), Color("6e5f58")]
			return [_part(LowPoly.cylinder(0.08, 0.2, 2.6, 5), Vector3(0, 1.3, 0), grey, LowPoly.BARK),
				_part(LowPoly.cylinder(0.03, 0.08, 1.3, 4), Vector3(0.42, 2.1, 0), grey, LowPoly.BARK, Vector3(0, 0, -0.9)),
				_part(LowPoly.cylinder(0.03, 0.07, 1.0, 4), Vector3(-0.32, 1.7, 0.1), grey, LowPoly.BARK, Vector3(0.2, 0, 0.9))]
		"palm":
			var result := [_part(LowPoly.cylinder(0.11, 0.2, 3.4, 6), Vector3(0.1, 1.7, 0), [Color("a87c52")], LowPoly.BARK, Vector3(0, 0, -0.06))]
			for i: int in 6:
				var turn := TAU * i / 6.0
				var leaf := BoxMesh.new()
				leaf.size = Vector3(0.42, 0.05, 1.7)
				var at := Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.45), Vector3(0.2, 3.25, 0) + Vector3(sin(turn), 0, cos(turn)) * 0.75)
				result.append({"mesh": leaf, "at": at, "colors": [Color("4f9a55"), Color("458c4c")], "detail": LowPoly.LEAVES, "shadow": true})
			return result
		"willow":
			var hanging := [Color("7da04c"), Color("88ab54"), Color("729545")]
			var tree := [_part(LowPoly.cylinder(0.18, 0.3, 2.2, 6), Vector3(0, 1.1, 0), bark, LowPoly.BARK),
				_part(_ball(1.45, 1.7, 7, 3), Vector3(0, 2.7, 0), hanging, LowPoly.LEAVES)]
			for i: int in 7:
				var turn := TAU * i / 7.0
				var long := 1.9 + 0.35 * ((i * 3) % 4) / 3.0
				tree.append(_part(LowPoly.cone(0.42, long, 4), Vector3(sin(turn) * 1.25, 2.6 - long / 2.0, cos(turn) * 1.25), hanging, LowPoly.LEAVES, Vector3(PI, turn, 0)))
			return tree
		"fallen_log":
			return [_part(LowPoly.cylinder(0.24, 0.3, 2.4, 7), Vector3(0, 0.24, 0), bark, LowPoly.BARK, Vector3(0, 0, PI / 2.0)),
				_part(LowPoly.cylinder(0.2, 0.2, 2.42, 7), Vector3(0, 0.24, 0), [Color("d9b98a")], null, Vector3(0, 0, PI / 2.0)),
				_part(LowPoly.cylinder(0.05, 0.09, 0.6, 4), Vector3(0.4, 0.62, 0.05), bark, LowPoly.BARK, Vector3(0.2, 0, -0.4))]
		"fern":
			var leaves := [Color("3f8a4c"), Color("4c9a55"), Color("357a44")]
			var fern := []
			for i: int in 6:
				var turn := TAU * i / 6.0
				fern.append(_part(LowPoly.cone(0.1, 0.65, 3), Vector3(sin(turn) * 0.24, 0.2, cos(turn) * 0.24), leaves, null, Vector3(0, turn, 0), false))
				(fern[-1] as Dictionary).at = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 1.0), Vector3(sin(turn) * 0.26, 0.2, cos(turn) * 0.26))
			return fern
		"stump":
			return [_part(LowPoly.cylinder(0.27, 0.34, 0.42, 7), Vector3(0, 0.21, 0), bark, LowPoly.BARK),
				_part(LowPoly.cylinder(0.24, 0.24, 0.03, 7), Vector3(0, 0.43, 0), [Color("d9b98a")])]
		"bush":
			return [_part(_ball(0.55, 0.85, 6, 3), Vector3(0, 0.32, 0), greens, LowPoly.LEAVES),
				_part(_ball(0.4, 0.6, 6, 3), Vector3(0.42, 0.24, 0.15), greens, LowPoly.LEAVES)]
		"rock":
			return [_part(_ball(0.5, 0.56, 6, 3), Vector3.ZERO, [Color("74747a"), Color("85858c"), Color("94949b")], LowPoly.STONE)]
		"boulder":
			var stone := [Color("74747a"), Color("80808a")]
			return [_part(_ball(1.2, 2.1, 7, 3), Vector3(0, 0.45, 0), stone, LowPoly.STONE),
				_part(_ball(0.7, 1.0, 6, 3), Vector3(0.95, 0.2, 0.35), stone, LowPoly.STONE)]
		"grass":
			return [_part(LowPoly.cone(0.09, 0.4, 3), Vector3(0, 0.2, 0), [Color("2c7656"), Color("38845f"), Color("4f9c76")], null, Vector3.ZERO, false)]
		"flowers":
			var petals := [Color("f2ede0"), Color("ffd166"), Color("e87a9a"), Color("8fa8f0")]
			var green := [Color("38845f")]
			var bunch := []
			for spot: Vector3 in [Vector3(0, 0.3, 0), Vector3(0.18, 0.24, 0.1), Vector3(-0.12, 0.22, 0.16)]:
				bunch.append(_part(LowPoly.cylinder(0.012, 0.018, spot.y, 3), Vector3(spot.x, spot.y / 2.0, spot.z), green, null, Vector3.ZERO, false))
				bunch.append(_part(_ball(0.075, 0.1, 5, 2), spot, petals, null, Vector3.ZERO, false))
			return bunch
		"mushroom":
			return [_part(LowPoly.cylinder(0.05, 0.07, 0.2, 5), Vector3(0, 0.1, 0), [Color("f2ede0")], null, Vector3.ZERO, false),
				_part(LowPoly.cone(0.19, 0.18, 7), Vector3(0, 0.27, 0), [Color("c9413a"), Color("b8703a")], null, Vector3.ZERO, false)]
		"reeds":
			var stalks := [Color("7d8f3e"), Color("93954a"), Color("a89a55")]
			var clump := []
			for i: int in 5:
				var turn := TAU * i / 5.0 + 0.4
				var tall := 1.1 + 0.3 * ((i * 3) % 5) / 4.0
				clump.append(_part(LowPoly.cylinder(0.012, 0.03, tall, 3), Vector3(sin(turn) * 0.2, tall / 2.0 - 0.1, cos(turn) * 0.2), stalks, null, Vector3(cos(turn) * 0.1, 0, -sin(turn) * 0.1), false))
			clump.append(_part(LowPoly.cylinder(0.035, 0.035, 0.24, 5), Vector3(0.05, 1.18, 0.16), [Color("6b4428")], null, Vector3.ZERO, false))
			return clump
		"lily_pad":
			return [_part(LowPoly.cylinder(0.35, 0.35, 0.02, 7), Vector3(0, 0.07, 0), [Color("4f8a3c"), Color("639a41"), Color("78a845")], null, Vector3.ZERO, false),
				_part(LowPoly.cone(0.09, 0.14, 5), Vector3(0.1, 0.14, 0.05), [Color("f0a0b8"), Color("f2ede0")], null, Vector3(PI, 0, 0), false)]
	return []


static func _part(mesh: Mesh, at: Vector3, colors: Array, detail: Texture2D = null, turn := Vector3.ZERO, shadow := true) -> Dictionary:
	return {"mesh": mesh, "at": Transform3D(Basis.from_euler(turn), at), "colors": colors, "detail": detail, "shadow": shadow}


static func _ball(radius: float, height: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh
