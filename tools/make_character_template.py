"""Makes art/characters/character_template.blend: the base model for all player characters.

This is how the file was first made. It never writes over an existing .blend, so changes made by hand
are safe: to make it anew, give another folder. Needs Blender's Python module:  pip install bpy
    python tools/make_character_template.py [folder to write to]

Metres, standing on z = 0, 1.38 m tall, looking along -Y (Blender's front view, numpad 1).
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
    "Skin": "efb68c", "Shirt": "4f8fa8", "Trousers": "4a4f6b",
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


def cut_corners(p):
    """The cube with one wide, flat cut along every edge and corner (for cuts at CUT)."""
    outside = sum(abs(c) == 1 for c in p)
    pull = [1.0, 1.0, (1 + CUT) / 2, (1 + 2 * CUT) / 3][outside]
    return Vector([c * pull if abs(c) == 1 else c for c in p])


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


CUT = 0.64  # where the head's cuts begin: lower cuts more off
BOX = (-1, 1)

# --- Body: narrow at the neck, wider at the hem, thin from the side -----------------------------
WIDE = [(0.107, 0.235), (0.287, 0.235), (0.656, 0.135)]
DEEP = [(0.107, 0.10), (0.287, 0.145), (0.656, 0.12)]
points, faces = cube_grid(BOX, BOX, (0.107, 0.287, 0.656))
body_points = [(x * between(z, WIDE), y * between(z, DEEP), z) for x, y, z in points]
body = add("Body", body_points, faces, (0, 0, 0.17), BASE, ["Shirt", "Trousers"], lambda m: 1 if m.z < 0.287 else 0)

# --- Head: a big block with its corners cut off, a little narrower at the chin --------------------
HEAD = Vector((0.0, 0.0, 0.987))
SIZE = Vector((0.487, 0.355, 0.388))


def head_point(p):
    r = cut_corners(p)
    chin = 0.975 + 0.025 * r.z
    return Vector((r.x * SIZE.x * chin, r.y * SIZE.y * chin, HEAD.z + r.z * SIZE.z))


HEAD_CUTS = (-1, -CUT, CUT, 1)
points, faces = cube_grid(HEAD_CUTS, HEAD_CUTS, HEAD_CUTS)
head = add("Head", [head_point(p) for p in points], faces, (0, 0, 0.615), BASE, ["Skin"], parent=body)

# --- Arms and legs: each one turns around its own shoulder or hip ---------------------------------
arm_grid = cube_grid(BOX, BOX, (-1, -0.2, 1))
leg_grid = cube_grid(BOX, BOX, (0.0, 0.06, 0.205))
for side, letter in ((1, "L"), (-1, "R")):
    shoulder = Vector((side * 0.135, 0.0, 0.565))
    lean = math.radians(24) * side
    arm_points = []
    for x, y, w in arm_grid[0]:
        t = (1 - w) / 2  # 0 at the shoulder, 1 at the hand
        wide = 0.040 + 0.022 * t
        down = 0.038 - t * 0.25
        p = Vector((x * wide, y * wide * 0.92, down))
        arm_points.append(shoulder + Vector((p.x * math.cos(lean) - p.z * math.sin(lean), p.y, p.x * math.sin(lean) + p.z * math.cos(lean))))
    add("Arm." + letter, arm_points, arm_grid[1], shoulder, BASE, ["Shirt", "Skin"],
        lambda m, s=shoulder: 1 if (m - s).length > 0.14 else 0, body)
    hip = Vector((side * 0.143, 0.0, 0.195))
    leg_points = []
    for x, y, z in leg_grid[0]:
        wide = between(z, [(0.0, 0.088), (0.06, 0.083), (0.205, 0.06)])  # narrower inside the body
        deep = between(z, [(0.0, 0.095), (0.06, 0.085), (0.205, 0.05)])
        toe = -0.025 if z < 0.1 else 0.0
        leg_points.append((hip.x + x * wide, y * deep + toe, z))
    add("Leg." + letter, leg_points, leg_grid[1], hip, BASE, ["Trousers", "Shoes"], lambda m: 1 if m.z < 0.055 else 0, body)

# --- Only for people: ears and eyes (hair is added in the game's character creator) ---------------------------------------------------------
points, faces = cube_grid(BOX, BOX, BOX)
for side, letter in ((1, "L"), (-1, "R")):
    ear = Vector((side * 0.52, 0.06, 0.80))
    ear_points = [ear + Vector((x * 0.075, y * 0.06, z * 0.065 * (1.0 if x * side > 0 else 0.7))) for x, y, z in points]
    add("Ear." + letter, ear_points, faces, (side * 0.45, 0.06, 0.80), HUMAN, ["Skin"], parent=head)
    eye = Vector((side * 0.175, -0.352, 0.895))
    eye_points = [eye + Vector((x * 0.034, y * 0.014, z * 0.056)) for x, y, z in points]
    add("Eye." + letter, eye_points, faces, eye, HUMAN, ["Eyes"], parent=head)

# --- Where clothes and extras go -------------------------------------------------------------------
spot("Spot_HeadTop", (0, 0, 1.375), head)
spot("Spot_Face", (0, -0.36, 0.895), head)
spot("Spot_Ear.L", (0.33, 0.02, 1.30), head)
spot("Spot_Ear.R", (-0.33, 0.02, 1.30), head)
spot("Spot_Snout", (0, -0.355, 0.775), head)
spot("Spot_Neck", (0, 0, 0.615), body)
spot("Spot_Back", (0, 0.135, 0.43), body)
spot("Spot_Tail", (0, 0.125, 0.21), body)
for side, letter in ((1, "L"), (-1, "R")):
    spot("Spot_Hand." + letter, (side * 0.22, 0, 0.375), bpy.data.objects["Arm." + letter], 0.08)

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
