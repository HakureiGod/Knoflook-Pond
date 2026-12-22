"""Makes art/characters/character_template.blend: the base model for all player characters.

This is how the file was first made. It never writes over an existing .blend, so changes made by hand
are safe: to make it anew, give another folder. Needs Blender's Python module:  pip install bpy
    python tools/make_character_template.py [folder to write to]

Metres, standing on z = 0, 1.5 m tall, looking along -Y (Blender's front view, numpad 1).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "art", "characters")

FILE = os.path.abspath(os.path.join(OUT, "character_template.blend"))
if os.path.exists(FILE):
    sys.exit("%s already exists; give another folder." % FILE)

COLORS = {
    "Skin": "efb68c", "Hair": "6b4428", "Shirt": "4f8fa8", "Trousers": "4a4f6b",
    "Shoes": "5a3b2c", "Eyes": "1f1f24",
}


def linear(hexa):
    channel = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(channel(int(hexa[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1.0,)


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
materials = {}
for name, color in COLORS.items():
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.diffuse_color = linear(color)
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = linear(color)
    shader.inputs["Roughness"].default_value = 1.0
    materials[name] = material


def collection(name):
    made = bpy.data.collections.new(name)
    scene.collection.children.link(made)
    return made


BASE = collection("Base (every character)")
HUMAN = collection("Human parts (hide for animals)")
SPOTS = collection("Spots for clothes and extras")


def cube_grid(xs, ys, zs):
    """A cube from -1 to 1 cut at these places, as (points, faces): only quads, so easy to edit."""
    nx, ny, nz = len(xs) - 1, len(ys) - 1, len(zs) - 1
    points, faces, index = [], [], {}

    def at(i, j, k):
        if (i, j, k) not in index:
            index[(i, j, k)] = len(points)
            points.append((xs[i], ys[j], zs[k]))
        return index[(i, j, k)]

    for i in range(nx):
        for j in range(ny):
            faces.append((at(i, j, 0), at(i, j + 1, 0), at(i + 1, j + 1, 0), at(i + 1, j, 0)))
            faces.append((at(i, j, nz), at(i + 1, j, nz), at(i + 1, j + 1, nz), at(i, j + 1, nz)))
    for i in range(nx):
        for k in range(nz):
            faces.append((at(i, 0, k), at(i + 1, 0, k), at(i + 1, 0, k + 1), at(i, 0, k + 1)))
            faces.append((at(i, ny, k), at(i, ny, k + 1), at(i + 1, ny, k + 1), at(i + 1, ny, k)))
    for j in range(ny):
        for k in range(nz):
            faces.append((at(0, j, k), at(0, j, k + 1), at(0, j + 1, k + 1), at(0, j + 1, k)))
            faces.append((at(nx, j, k), at(nx, j + 1, k), at(nx, j + 1, k + 1), at(nx, j, k + 1)))
    return points, faces


def rounded(p, power):
    """Rounds the cube off: 2 is a ball, higher is boxier."""
    length = sum(abs(c) ** power for c in p) ** (1.0 / power)
    return Vector(p) / length


def rounded_flat(u, v, power):
    size = max(abs(u), abs(v))
    if size == 0.0:
        return 0.0, 0.0
    length = (abs(u) ** power + abs(v) ** power) ** (1.0 / power)
    return u / length * size, v / length * size


def add(name, points, faces, origin, group, slots, pick=lambda middle: 0, parent=None):
    """An object whose own origin (what it turns around) is at `origin`."""
    origin = Vector(origin)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([Vector(p) - origin for p in points], [], faces)
    for slot in slots:
        mesh.materials.append(materials[slot])
    uv = mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        face.material_index = pick(face.center + origin)
        face.use_smooth = False  # every polygon shows
        # Laid out like the game's own detail textures: seen from the side the face looks to, in metres.
        side = max(range(3), key=lambda axis: abs(face.normal[axis]))
        for loop in face.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co + origin
            uv.data[loop].uv = [(p.y, p.z), (p.x, p.z), (p.x, p.y)][side]
    mesh.validate()
    mesh.update()
    made = bpy.data.objects.new(name, mesh)
    group.objects.link(made)
    place(made, origin, parent)
    return made


def place(made, origin, parent):
    made.location = Vector(origin) - (parent.matrix_world.translation if parent else Vector())
    made.parent = parent
    bpy.context.view_layer.update()


def spot(name, at, parent, size=0.12):
    made = bpy.data.objects.new(name, None)
    made.empty_display_type = "ARROWS"
    made.empty_display_size = size
    SPOTS.objects.link(made)
    place(made, at, parent)


def between(value, table):
    """A value from a table of (where, amount), with straight lines in between."""
    for (a, x), (b, y) in zip(table, table[1:]):
        if value <= b:
            return x + (y - x) * max(value - a, 0.0) / (b - a)
    return table[-1][1]


# --- Body: narrow at the neck, wide at the hem, thin from the side ------------------------------
WIDE = [(0.13, 0.325), (0.20, 0.335), (0.37, 0.325), (0.55, 0.265), (0.74, 0.20), (0.80, 0.19)]
DEEP = [(0.13, 0.125), (0.25, 0.165), (0.45, 0.19), (0.62, 0.185), (0.80, 0.15)]
EIGHT = (-1, 0, 1)  # cut once: eight-sided when rounded
BOX = (-1, 1)
points, faces = cube_grid(EIGHT, EIGHT, (0.13, 0.35, 0.58, 0.80))
body_points = []
for u, v, z in points:
    x, y = rounded_flat(u, v, 3.2)
    body_points.append((x * between(z, WIDE), y * between(z, DEEP), z))
body = add("Body", body_points, faces, (0, 0, 0.2), BASE, ["Shirt", "Trousers"], lambda m: 1 if m.z < 0.35 else 0)

# --- Head: a big rounded box, with fuller cheeks low on the face ---------------------------------
HEAD = Vector((0.0, 0.0, 1.112))
SIZE = Vector((0.487, 0.355, 0.388))


def head_point(p, grow=0.0):
    r = rounded(p, 3.7)
    low = max(-r.z, 0.0)
    x = r.x * (SIZE.x + grow) * (1.0 - 0.10 * low ** 2)
    y = r.y * (SIZE.y + grow) * (1.0 - 0.10 * low ** 2)
    z = HEAD.z + r.z * (SIZE.z + grow)
    if r.y < 0.0:  # the face
        cheek = math.exp(-((z - 0.90) / 0.10) ** 2) * (1.0 - 0.35 * r.x ** 2)
        brow = math.exp(-((z - 1.03) / 0.07) ** 2)
        y += r.y * (0.035 * cheek - 0.008 * brow)
    return Vector((x, y, z))


HEAD_CUTS = ((-1, -0.62, 0, 0.62, 1), (-1, -0.5, 0.5, 1), (-1, -0.62, -0.22, 0.55, 1))
points, faces = cube_grid(*HEAD_CUTS)
head = add("Head", [head_point(p) for p in points], faces, (0, 0, 0.74), BASE, ["Skin"], parent=body)

# --- Arms and legs: each one turns around its own shoulder or hip ---------------------------------
arm_grid = cube_grid(BOX, BOX, (-1, -0.2, 1))
leg_grid = cube_grid(BOX, BOX, (0.0, 0.07, 0.25))
for side, letter in ((1, "L"), (-1, "R")):
    shoulder = Vector((side * 0.185, 0.0, 0.69))
    lean = math.radians(27) * side
    arm_points = []
    for x, y, w in arm_grid[0]:
        t = (1 - w) / 2  # 0 at the shoulder, 1 at the hand
        wide = 0.045 + 0.025 * t
        down = 0.045 - t * 0.295
        p = Vector((x * wide, y * wide * 0.92, down))
        arm_points.append(shoulder + Vector((p.x * math.cos(lean) - p.z * math.sin(lean), p.y, p.x * math.sin(lean) + p.z * math.cos(lean))))
    add("Arm." + letter, arm_points, arm_grid[1], shoulder, BASE, ["Shirt", "Skin"],
        lambda m, s=shoulder: 1 if (m - s).length > 0.165 else 0, body)
    hip = Vector((side * 0.205, 0.0, 0.24))
    leg_points = []
    for x, y, z in leg_grid[0]:
        wide = between(z, [(0.0, 0.105), (0.07, 0.10), (0.25, 0.07)])  # narrower inside the body
        deep = between(z, [(0.0, 0.11), (0.07, 0.10), (0.25, 0.06)])
        toe = -0.03 if z < 0.1 else 0.0
        leg_points.append((hip.x + x * wide, y * deep + toe, z))
    add("Leg." + letter, leg_points, leg_grid[1], hip, BASE, ["Trousers", "Shoes"], lambda m: 1 if m.z < 0.06 else 0, body)

# --- Only for people: ears, hair and eyes ---------------------------------------------------------
points, faces = cube_grid(BOX, BOX, BOX)
for side, letter in ((1, "L"), (-1, "R")):
    ear = Vector((side * 0.52, 0.06, 0.925))
    ear_points = [ear + Vector((x * 0.075, y * 0.06, z * 0.065 * (1.0 if x * side > 0 else 0.7))) for x, y, z in points]
    add("Ear." + letter, ear_points, faces, (side * 0.45, 0.06, 0.925), HUMAN, ["Skin"], parent=head)
    eye = Vector((side * 0.175, head_point((side * 0.36, -1.0, -0.20)).y - 0.004, 1.02))
    eye_points = [eye + Vector((x * 0.034, y * 0.014, z * 0.056)) for x, y, z in points]
    add("Eye." + letter, eye_points, faces, eye, HUMAN, ["Eyes"], parent=head)

# Hair: a shell over the top and back of the head.
points, faces = cube_grid(*HEAD_CUTS)


def has_hair(face):
    middle = sum((Vector(points[i]) for i in face), Vector()) / 4
    if middle.z > 0.99:
        return True
    if middle.y < -0.99:  # the fringe
        return middle.z > 0.5
    if middle.z < -0.99:
        return False
    if middle.y > 0.99:
        return middle.z > -0.3
    return middle.z > (0.5 if middle.y < -0.5 else -0.3)  # free at the temples, then down to the ears


hairy = [face for face in faces if has_hair(face)]
used = sorted({i for face in hairy for i in face})
edges = {}
for face in hairy:
    for a, b in zip(face, face[1:] + face[:1]):
        edges[(a, b)] = True
outer = {i: n for n, i in enumerate(used)}
inner = {i: n + len(used) for n, i in enumerate(used)}
hair_points = [head_point(points[i], 0.032) for i in used] + [head_point(points[i], -0.01) for i in used]
hair_faces = [tuple(outer[i] for i in face) for face in hairy]
for a, b in edges:  # close the rim down to the head
    if (b, a) not in edges:
        hair_faces.append((outer[b], outer[a], inner[a], inner[b]))
add("Hair", hair_points, hair_faces, (0, 0, 0.74), HUMAN, ["Hair"], parent=head)

# --- Where clothes and extras go -------------------------------------------------------------------
spot("Spot_HeadTop", (0, 0, 1.5), head)
spot("Spot_Face", (0, -0.36, 1.02), head)
spot("Spot_Ear.L", (0.33, 0.02, 1.44), head)
spot("Spot_Ear.R", (-0.33, 0.02, 1.44), head)
spot("Spot_Snout", (0, -0.38, 0.90), head)
spot("Spot_Neck", (0, 0, 0.74), body)
spot("Spot_Back", (0, 0.19, 0.52), body)
spot("Spot_Tail", (0, 0.15, 0.26), body)
for side, letter in ((1, "L"), (-1, "R")):
    spot("Spot_Hand." + letter, (side * 0.297, 0, 0.47), bpy.data.objects["Arm." + letter], 0.08)

# Opens in solid view with these colours.
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces[0].shading.color_type = "MATERIAL"

os.makedirs(OUT, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=FILE)
print("triangles:", sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons))
if len(sys.argv) > 2:
    bpy.ops.export_scene.gltf(filepath=sys.argv[2], export_format="GLB")
