"""Gives the character template its skeleton and movements: idle, walk, run, jump, fall and land.

It keeps the shapes in the .blend as they are, also when you changed them by hand. It stops if there's
already a skeleton in the file; --again takes that one away, movements included, and makes a new one.
Needs Blender's Python module:  pip install bpy
    python tools/add_character_skeleton.py art/characters/character_template.blend [--again] [--glb file]
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

FILE = os.path.abspath(sys.argv[1])
FPS = 30

# Bone: (its parent, where it starts, where it ends). The character looks along -Y.
BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.12)),
    "Hips": ("Root", (0, 0, 0.17), (0, 0, 0.29)),
    "Body": ("Hips", (0, 0, 0.29), (0, 0, 0.60)),
    "Head": ("Body", (0, 0, 0.615), (0, 0, 1.30)),
    "Arm.L": ("Body", (0.135, 0, 0.565), (0.22, 0, 0.375)),
    "Arm.R": ("Body", (-0.135, 0, 0.565), (-0.22, 0, 0.375)),
    "Leg.L": ("Hips", (0.143, 0, 0.195), (0.143, 0, 0.0)),
    "Leg.R": ("Hips", (-0.143, 0, 0.195), (-0.143, 0, 0.0)),
    "Tail": ("Hips", (0, 0.125, 0.21), (0, 0.35, 0.28)),  # for the animals
}
# Which part hangs on which bone. (Ears and eyes hang on the head, the spots on their part.)
PARTS = {"Body": "Body", "Head": "Head", "Arm.L": "Arm.L", "Arm.R": "Arm.R", "Leg.L": "Leg.L", "Leg.R": "Leg.R",
         "Spot_Tail": "Tail"}

bpy.ops.wm.open_mainfile(filepath=FILE)
scene = bpy.context.scene


def places():
    """Where every part is now. (All read before any is moved: the parts hang on each other.)"""
    return {name: bpy.data.objects[name].matrix_world.copy() for name in PARTS if name in bpy.data.objects}


old = bpy.data.objects.get("Skeleton")
if old is not None:
    if "--again" not in sys.argv:
        sys.exit("There's already a skeleton in this file. --again replaces it and its movements.")
    old.data.pose_position = "REST"
    bpy.context.view_layer.update()
    for name, where in places().items():
        bpy.data.objects[name].parent = None
        bpy.data.objects[name].matrix_world = where
    bpy.data.objects.remove(old, do_unlink=True)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)

# --- The bones ------------------------------------------------------------------------------------
data = bpy.data.armatures.new("Skeleton")
skeleton = bpy.data.objects.new("Skeleton", data)
group = bpy.data.collections.get("Skeleton") or bpy.data.collections.new("Skeleton")
if group.name not in scene.collection.children:
    scene.collection.children.link(group)
group.objects.link(skeleton)
skeleton.show_in_front = True
data.display_type = "STICK"
bpy.context.view_layer.objects.active = skeleton
bpy.ops.object.mode_set(mode="EDIT")
for name, (parent, start, end) in BONES.items():
    bone = data.edit_bones.new(name)
    bone.head, bone.tail = start, end
    if parent:
        bone.parent = data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.update()
for name, where in places().items():
    part = bpy.data.objects[name]
    part.parent = skeleton
    part.parent_type = "BONE"
    part.parent_bone = PARTS[name]
    bpy.context.view_layer.update()
    part.matrix_world = where
    bpy.context.view_layer.update()

# --- Posing: angles as seen from outside, not along each bone -------------------------------------
REST = {name: data.bones[name].matrix_local.to_3x3() for name in BONES}
FEET = {}
for side in ("L", "R"):
    leg = bpy.data.objects["Leg." + side]
    hip = data.bones["Leg." + side].head_local
    FEET[side] = [leg.matrix_world @ v.co - hip for v in leg.data.vertices]


def turn(pitch=0.0, roll=0.0, yaw=0.0):
    """Degrees. pitch: forward. roll: to the character's left (+X). yaw: turning to its left."""
    return Euler((math.radians(pitch), math.radians(roll), math.radians(yaw)), "XYZ").to_matrix()


def leg_turn(forward, outward, side):
    return turn(-forward, -outward if side == "L" else outward)


def lift(legs):
    """How far the hips must go up so that the lowest foot is just on the ground."""
    lowest = min((leg_turn(*legs[s], s) @ p).z for s in legs for p in FEET[s])
    return -data.bones["Leg.L"].head_local.z - lowest


def key(frame, pose):
    """pose: {bone: {"turn": matrix, "move": (x, y, z), "size": (wide, tall)}}"""
    for name in BONES:
        bone = skeleton.pose.bones[name]
        bone.rotation_mode = "QUATERNION"
        change = pose.get(name, {})
        rest = REST[name]
        rotation = (rest.inverted() @ change.get("turn", Matrix.Identity(3)) @ rest).to_quaternion()
        if name in LAST:
            rotation.make_compatible(LAST[name])
        LAST[name] = rotation
        bone.rotation_quaternion = rotation
        bone.keyframe_insert("rotation_quaternion", frame=frame, group=name)
        if name in ("Root", "Hips", "Head"):
            bone.location = rest.inverted() @ Vector(change.get("move", (0, 0, 0)))
            bone.keyframe_insert("location", frame=frame, group=name)
        if name == "Root":  # its own Y points up
            wide, tall = change.get("size", (1, 1))
            bone.scale = (wide, tall, wide)
            bone.keyframe_insert("scale", frame=frame, group=name)


LAST = {}


def movement(name, frames, poses, loops):
    """poses: {frame: pose}. A loop ends in the pose it starts with."""
    LAST.clear()
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    skeleton.animation_data_create()
    skeleton.animation_data.action = action
    for frame, pose in sorted(poses.items()):
        key(frame, pose)
    action.use_frame_range = True
    action.frame_start, action.frame_end = 0, frames
    action.use_cyclic = loops


def legs_pose(left, right):
    return {"Leg.L": {"turn": leg_turn(*left, "L")}, "Leg.R": {"turn": leg_turn(*right, "R")}}


def wave(t, offset=0.0):
    return math.sin(math.tau * (t + offset))


def stride(frames, swing, arms, lean, bounce, sway, tail):
    """A step with each foot. t = 0: left foot in front."""
    poses = {}
    for i in range(9):
        t = i / 8
        front = math.cos(math.tau * t)
        left = (swing * front + 4, 3)
        right = (-swing * front + 4, 3)
        up = lift({"L": left, "R": right})
        air = bounce * abs(wave(t)) ** 0.8  # highest as the feet pass each other
        side = wave(t)  # the weight goes over the foot that stands
        pose = legs_pose(left, right)
        pose["Hips"] = {"move": (sway * 0.012 * side, 0, up + air), "turn": turn(yaw=-front * swing * 0.12, roll=sway * side)}
        pose["Body"] = {"turn": turn(lean, yaw=front * swing * 0.22)}
        pose["Head"] = {"turn": turn(-lean * 0.7 + 2.0 * math.cos(math.tau * 2 * t + 0.8), roll=-sway * 1.3 * side, yaw=-front * swing * 0.10)}
        pose["Arm.L"] = {"turn": turn(arms * front, -8)}
        pose["Arm.R"] = {"turn": turn(-arms * front, 8)}
        pose["Tail"] = {"turn": turn(tail * 0.4 * math.cos(math.tau * 2 * t), yaw=tail * wave(t, 0.1))}
        poses[round(frames * i / 8, 2)] = pose
    return poses


scene.render.fps = FPS
# Standing: breathing, and the tail and head move a little.
idle = {}
for i in range(5):
    t = i / 4
    breath = 0.5 - 0.5 * math.cos(math.tau * t)
    idle[72 * i // 4] = {
        "Root": {"size": (1 - 0.006 * breath, 1 + 0.018 * breath)},
        "Head": {"turn": turn(1.5 * wave(t, -0.1)), "move": (0, 0, 0.004 * breath)},
        "Arm.L": {"turn": turn(2 * wave(t), -4 - 5 * breath)},
        "Arm.R": {"turn": turn(2 * wave(t), 4 + 5 * breath)},
        "Tail": {"turn": turn(yaw=12 * wave(t))},
    }
movement("idle", 72, idle, True)
movement("walk", 16, stride(16, 38, 34, 4, 0.012, 4.5, 14), True)
movement("run", 12, stride(12, 58, 62, 13, 0.055, 3.0, 20), True)

# In the air: off the ground, and coming down. (Higher than this the arms vanish into the big head.)
stand = {"Arm.L": {"turn": turn(0, -4)}, "Arm.R": {"turn": turn(0, 4)}}


def air(forward, back, arms_out, stretch, tilt, tail):
    pose = legs_pose((forward, 6), (-back, 6))
    pose.update({
        "Root": {"size": (1 - stretch * 0.45, 1 + stretch)},
        "Body": {"turn": turn(tilt)},
        "Head": {"turn": turn(-tilt * 1.4)},
        "Arm.L": {"turn": turn(-12, -arms_out)},
        "Arm.R": {"turn": turn(-12, arms_out)},
        "Tail": {"turn": turn(tail)},
    })
    return pose


movement("jump", 9, {0: stand, 3: air(18, 26, 52, 0.10, -4, 25), 9: air(34, 30, 66, 0.02, 4, 5)}, False)
movement("fall", 12, {
    0: air(24, 24, 62, 0.03, 6, -28), 6: air(14, 14, 74, 0.03, 6, -22), 12: air(24, 24, 62, 0.03, 6, -28)}, True)


def squash(amount, spread):
    legs = {"L": (4, spread), "R": (4, spread)}
    pose = legs_pose(legs["L"], legs["R"])
    pose.update({
        "Root": {"size": (1 + amount * 0.6, 1 - amount)},
        "Hips": {"move": (0, 0, lift(legs))},
        "Body": {"turn": turn(amount * 50)},
        "Head": {"turn": turn(-amount * 20)},
        "Arm.L": {"turn": turn(0, -4 - amount * 180)},
        "Arm.R": {"turn": turn(0, 4 + amount * 180)},
        "Tail": {"turn": turn(amount * 100)},
    })
    return pose


movement("land", 9, {0: squash(0.05, 6), 2: squash(0.20, 16), 6: squash(-0.03, 0), 9: stand}, False)

skeleton.animation_data.action = bpy.data.actions["idle"]
scene.frame_start, scene.frame_end = 0, 72
scene.frame_set(0)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=FILE)
print("movements:", [(a.name, a.frame_end) for a in bpy.data.actions])
if "--glb" in sys.argv:
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(sys.argv[sys.argv.index("--glb") + 1]), export_format="GLB",
        export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=False)
