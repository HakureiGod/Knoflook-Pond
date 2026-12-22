"""Makes art/characters/hair_styles.blend: the hairstyles for the character template, and the hats that
fit close round its head.

This is how the file was first made. It never writes over an existing .blend: to make it anew, give
another folder. Needs Blender's Python module:  pip install bpy
    python tools/make_hair_styles.py [folder to write to]

Every style is one or two objects, standing where they sit on the head:
    <style>       the hair under a hat: the sides and the back
    <style>_top   the top, which the game hides when a hat covers it
To add a style: model it over the head in this file, name it like that, put its name in
client/data/characters.json ("hair_styles") and run tools/export_characters.py.
Hats are called hat_<shape> (the shapes in client/data/cosmetics.json). Their materials say which colour
the game gives them: Main is the item's own colour, Dark and Light are shades of it.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "characters")
TEMPLATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "characters", "character_template.blend")
FILE = os.path.abspath(os.path.join(OUT, "hair_styles.blend"))
if os.path.exists(FILE):
    sys.exit("%s already exists; give another folder." % FILE)

# The head itself, to model over. It isn't exported.
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
guide = bpy.data.collections.new("Guide (not exported)")
scene.collection.children.link(guide)
with bpy.data.libraries.load(os.path.abspath(TEMPLATE)) as (there, here):
    here.objects = [n for n in there.objects if n in ("Head", "Ear.L", "Ear.R", "Eye.L", "Eye.R")]
for made in bpy.data.objects:
    made.parent = None
places = {"Head": (0, 0, 0.615), "Ear.L": (0.45, 0.06, 0.80), "Ear.R": (-0.45, 0.06, 0.80), "Eye.L": (0.175, -0.352, 0.895), "Eye.R": (-0.175, -0.352, 0.895)}
for made in list(bpy.data.objects):
    if made.name in places and made.type == "MESH":
        guide.objects.link(made)
        made.matrix_world = Matrix.Translation(places[made.name])
        made.hide_select = True
styles = bpy.data.collections.new("Hair styles")
scene.collection.children.link(styles)
hair = bpy.data.materials.new("Hair")
hair.diffuse_color = (0.15, 0.06, 0.02, 1)

hats = bpy.data.collections.new("Hats")
scene.collection.children.link(hats)
MATERIALS = {"Hair": hair}
for name, color in {"Main": (0.6, 0.05, 0.04), "Dark": (0.4, 0.03, 0.03), "Light": (0.8, 0.3, 0.3),
        "Band": (0.02, 0.037, 0.10), "Visor": (0.012, 0.012, 0.016), "Badge": (0.88, 0.54, 0.03)}.items():
    MATERIALS[name] = bpy.data.materials.new(name)
    MATERIALS[name].diffuse_color = (*color, 1)

CUT = 0.64
HEAD = Vector((0.0, 0.0, 0.987))
SIZE = Vector((0.487, 0.355, 0.388))
THICK = 0.035


def on_head(x, y, z, grow=THICK):
    """A point on the head's surface (-1 to 1 each way, like the head's own grid), a little outside it."""
    p = (x, y, z)
    outside = sum(abs(c) >= 1 for c in p)
    pull = [1.0, 1.0, (1 + CUT) / 2, (1 + 2 * CUT) / 3][outside]
    r = [c * pull if abs(c) >= 1 else c for c in p]
    chin = 0.975 + 0.025 * r[2]
    return Vector((r[0] * (SIZE.x * chin + grow), r[1] * (SIZE.y * chin + grow), HEAD.z + r[2] * (SIZE.z + grow)))


class Shape:
    def __init__(self):
        self.points, self.faces, self.slots = [], [], []
        self.color = "Hair"

    def face(self, *corners):
        """Corners counter-clockwise, seen from outside."""
        start = len(self.points)
        self.points += [Vector(c) for c in corners]
        self.faces.append(tuple(range(start, start + len(corners))))
        self.slots.append(self.color)

    def block(self, at, size, turn=Matrix.Identity(3), tip=1.0):
        """A box standing on `at`, with its top `tip` times as wide as its foot."""
        x, y, z = size[0] / 2, size[1] / 2, size[2]
        low = [Vector((a * x, b * y, 0)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        high = [Vector((v.x * tip, v.y * tip, z)) for v in low]
        low, high = [Vector(at) + turn @ v for v in low], [Vector(at) + turn @ v for v in high]
        self.face(*reversed(low))
        self.face(*high)
        for i in range(4):
            j = (i + 1) % 4
            self.face(low[i], low[j], high[j], high[i])

    def make(self, name, group=styles):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        used = sorted(set(self.slots))
        for slot in used:
            mesh.materials.append(MATERIALS[slot])
        for face, slot in zip(mesh.polygons, self.slots):
            face.material_index = used.index(slot)
        made = bpy.data.objects.new(name, mesh)
        group.objects.link(made)
        bpy.context.view_layer.objects.active = made
        for other in bpy.data.objects:
            other.select_set(other == made)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0005)
        bpy.ops.uv.cube_project(cube_size=1.0)
        bpy.ops.object.mode_set(mode="OBJECT")
        return made


GRID = (-1, -CUT, CUT, 1)


def top(shape, grow=THICK):
    """The flat top and the slanted edge round it, closed underneath."""
    for i in range(3):
        for j in range(3):
            x0, x1, y0, y1 = GRID[i], GRID[i + 1], GRID[j], GRID[j + 1]
            shape.face(*[on_head(x, y, 1, grow) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))])
    ring = [(-CUT, -1), (CUT, -1), (1, -1), (1, -CUT), (1, CUT), (1, 1), (CUT, 1), (-CUT, 1), (-1, 1), (-1, CUT), (-1, -CUT), (-1, -1)]
    for (a, b) in zip(ring, ring[1:] + ring[:1]):
        shape.face(on_head(*a, CUT, grow), on_head(*b, CUT, grow), on_head(*b, 1, grow), on_head(*a, 1, grow))
        shape.face(on_head(*b, CUT, grow), on_head(*a, CUT, grow), on_head(*a, CUT, -0.01), on_head(*b, CUT, -0.01))


def curtain(shape, front, down, grow=THICK, flare=0.0):
    """Hair round the sides and back, from y = `front` on both sides, down to the height `down`."""
    path = [(1, front), (1, CUT), (1, 1), (CUT, 1), (-CUT, 1), (-1, 1), (-1, CUT), (-1, front)]
    level = (down - HEAD.z) / SIZE.z

    def low(x, y, g):
        p = on_head(x, y, max(level, -CUT), g)
        out = Vector((p.x, p.y, 0)).normalized() * (flare if g > 0 else 0)
        return Vector((p.x, p.y, down)) + out
    for a, b in zip(path, path[1:]):
        shape.face(low(*a, grow), low(*b, grow), on_head(*b, CUT, grow), on_head(*a, CUT, grow))
        shape.face(low(*b, grow), low(*a, grow), low(*a, -0.01), low(*b, -0.01))
        if level < -CUT:  # below the head's own edge you can see the inside
            shape.face(low(*b, -0.01), low(*a, -0.01), on_head(*a, -CUT, -0.01), on_head(*b, -CUT, -0.01))
    for (x, y), first in ((path[0], True), (path[-1], False)):  # the front edges
        quad = [low(x, y, grow), on_head(x, y, CUT, grow), on_head(x, y, CUT, -0.01), low(x, y, -0.01)]
        shape.face(*(quad if first else reversed(quad)))


def forehead(u, z, grow):
    """Along the front of the head at height z: -CUT to CUT is the face, beyond that its slanted corners."""
    level = (z - HEAD.z) / SIZE.z
    if abs(u) <= CUT:
        return on_head(u, -1, level, grow)
    side = 1 if u > 0 else -1
    return on_head(side * CUT, -1, level, grow).lerp(on_head(side, -CUT, level, grow), (abs(u) - CUT) / (1 - CUT))


def fringe(shape, bottoms):
    """Locks over the forehead: (from u, to u, height of their lower edge)."""
    up = HEAD.z + CUT * SIZE.z - 0.001
    for u0, u1, low in bottoms:
        cuts = [u0] + [c for c in (-CUT, CUT) if u0 < c < u1] + [u1]
        for a, b in zip(cuts, cuts[1:]):
            shape.face(forehead(a, low, THICK), forehead(b, low, THICK), forehead(b, up, THICK), forehead(a, up, THICK))
            shape.face(forehead(b, low, THICK), forehead(a, low, THICK), forehead(a, low, -0.01), forehead(b, low, -0.01))
        shape.face(forehead(u0, low, -0.01), forehead(u0, low, THICK), forehead(u0, up, THICK), forehead(u0, up, -0.01))
        shape.face(forehead(u1, low, THICK), forehead(u1, low, -0.01), forehead(u1, up, -0.01), forehead(u1, up, THICK))


def both(name, under, over):
    low, high = Shape(), Shape()
    under(low)
    over(high)
    low.make(name)
    high.make(name + "_top")


def lean(pitch=0, roll=0):
    return Matrix.Rotation(math.radians(pitch), 3, "X") @ Matrix.Rotation(math.radians(roll), 3, "Y")


def short_under(shape):
    curtain(shape, -0.45, 0.92)


both("short", short_under, lambda shape: (top(shape), fringe(shape, [(-1, 1, 1.18)])))


def swept_over(shape):
    top(shape)
    fringe(shape, [(-1, -0.45, 1.05), (-0.45, 0.1, 1.11), (0.1, 0.64, 1.165), (0.64, 1, 1.2)])
    shape.block((0.12, -0.10, 1.40), (0.62, 0.42, 0.07), lean(roll=-5), 0.72)


both("swept", short_under, swept_over)
both("long", lambda shape: curtain(shape, -CUT, 0.46, flare=0.02),
    lambda shape: (top(shape), fringe(shape, [(-1, -0.55, 1.03), (-0.55, 0.55, 1.13), (0.55, 1, 1.03)])))
both("bob", lambda shape: curtain(shape, -CUT, 0.70, flare=0.045),
    lambda shape: (top(shape), fringe(shape, [(-1, 1, 1.09)])))


def bun_over(shape):
    top(shape)
    shape.block((0, 0.10, 1.39), (0.34, 0.30, 0.07), tip=1.25)
    shape.block((0, 0.10, 1.46), (0.425, 0.375, 0.14), tip=0.62)


both("bun", lambda shape: curtain(shape, -0.2, 0.95), bun_over)


def tail_under(shape):
    curtain(shape, -0.2, 0.95)
    shape.block((0, 0.36, 1.13), (0.17, 0.15, 0.17), lean(-65))
    shape.block((0, 0.56, 1.29), (0.27, 0.22, 0.12), lean(-180), 1.15)
    shape.block((0, 0.56, 1.17), (0.31, 0.253, 0.50), lean(-176), 0.35)


both("ponytail", tail_under, lambda shape: (top(shape), fringe(shape, [(-1, -0.6, 1.06), (-0.6, -0.3, 1.15), (0.6, 1, 1.06)])))


def spikes_over(shape):
    top(shape)
    for x, y, roll, pitch, tall in ((-0.30, -0.16, -28, 12, 0.24), (0.0, -0.20, 4, 16, 0.28), (0.30, -0.16, 28, 12, 0.24),
            (-0.20, 0.03, -14, -4, 0.30), (0.20, 0.03, 14, -4, 0.30), (-0.30, 0.20, -28, -28, 0.24), (0.0, 0.20, 0, -28, 0.27), (0.30, 0.20, 28, -28, 0.24)):
        shape.block((x, y, 1.355), (0.25, 0.22, tall), lean(pitch, roll), 0.08)
    for x in (-0.33, 0.0, 0.33):
        shape.block((x, -0.375, 1.275), (0.25, 0.06, 0.16), lean(180), 0.1)


both("spiky", lambda shape: curtain(shape, -0.3, 0.97), spikes_over)


def curls(shape, spots):
    for x, y, z, size in spots:
        shape.block((x, y, z - size * 0.5), (size * 0.74, size * 0.74, size * 0.28), tip=1.35)
        shape.block((x, y, z - size * 0.22), (size, size, size * 0.44))
        shape.block((x, y, z + size * 0.22), (size, size, size * 0.28), tip=0.74)


def curly_under(shape):
    curtain(shape, -0.35, 0.98)
    curls(shape, [(s * 0.50, y, z, 0.24) for s in (-1, 1) for y, z in ((-0.05, 1.13), (0.16, 1.02))])
    curls(shape, [(x, 0.37, z, 0.25) for x, z in ((-0.33, 1.10), (-0.11, 1.0), (0.11, 1.1), (0.33, 1.0))])


def curly_over(shape):
    top(shape)
    curls(shape, [(x, y, 1.37 + 0.03 * ((i * 2) % 3), 0.29) for i, (x, y) in enumerate(
        [(-0.31, -0.19), (0.0, -0.21), (0.31, -0.19), (-0.33, 0.04), (0.0, 0.03), (0.33, 0.04), (-0.27, 0.24), (0.02, 0.25), (0.29, 0.23)])])
    curls(shape, [(x, -0.35, 1.25, 0.20) for x in (-0.36, -0.12, 0.12, 0.36)])


both("curly", curly_under, curly_over)

# --- Hats -----------------------------------------------------------------------------------------
RING = [(CUT, -1), (1, -1), (1, -CUT), (1, CUT), (1, 1), (CUT, 1), (-CUT, 1), (-1, 1), (-1, CUT), (-1, -CUT), (-1, -1), (-CUT, -1)]


def round_head(shape, low, high, grow):
    """A band round the whole head, from one height to another (below the slanted edge of the head)."""
    a_level, b_level = (low - HEAD.z) / SIZE.z, (high - HEAD.z) / SIZE.z
    for a, b in zip(RING, RING[1:] + RING[:1]):
        shape.face(on_head(*a, a_level, grow), on_head(*b, a_level, grow), on_head(*b, b_level, grow), on_head(*a, b_level, grow))
        shape.face(on_head(*b, a_level, grow), on_head(*a, a_level, grow), on_head(*a, a_level, -0.01), on_head(*b, a_level, -0.01))
        shape.face(on_head(*a, b_level, grow), on_head(*b, b_level, grow), on_head(*b, b_level, -0.01), on_head(*a, b_level, -0.01))


EDGE = HEAD.z + CUT * SIZE.z
cap = Shape()
cap.color = "Main"
top(cap, 0.055)
round_head(cap, 1.17, EDGE, 0.055)
cap.block((0, 0, 1.425), (0.13, 0.13, 0.035), tip=0.8)
cap.color = "Dark"
cap.block((0, -0.56, 1.135), (0.66, 0.34, 0.035), lean(pitch=4), 0.96)
cap.make("hat_cap", hats)

beanie = Shape()
beanie.color = "Main"
top(beanie, 0.06)
beanie.block((0, 0, 1.43), (0.66, 0.46, 0.075), tip=0.62)
beanie.color = "Dark"
round_head(beanie, 1.13, EDGE + 0.02, 0.085)
beanie.color = "Light"
beanie.block((0, 0, 1.49), (0.13, 0.13, 0.05), tip=1.4)
beanie.block((0, 0, 1.54), (0.182, 0.182, 0.10), tip=0.7)
beanie.make("hat_beanie", hats)

captain = Shape()
captain.color = "Band"
round_head(captain, 1.18, 1.30, 0.05)
captain.color = "Main"
captain.block((0, 0, 1.29), (1.02, 0.78, 0.09), tip=1.16)
captain.block((0, 0, 1.38), (1.183, 0.905, 0.10), tip=0.80)
captain.color = "Visor"
captain.block((0, -0.53, 1.135), (0.70, 0.28, 0.03), lean(pitch=6), 0.95)
captain.color = "Badge"
captain.block((0, -0.44, 1.215), (0.13, 0.05, 0.13))
captain.make("hat_captain_hat", hats)

for made in hats.objects:
    made.hide_set(True)
for made in styles.objects:  # only one at a time in view, so you can see what you're doing
    made.hide_set(not made.name.startswith("short"))
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces[0].shading.color_type = "MATERIAL"
os.makedirs(OUT, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=FILE)
print({o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in styles.objects})
