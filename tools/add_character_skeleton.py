"""Gives the character template its skeleton and its movements (idle, walk, run, jump, sit, wave...).

It keeps the shapes in the .blend as they are, also when you changed them by hand. It stops if there's
already a skeleton in the file; --again takes that one away, movements included, and makes a new one.
Needs Blender's Python module:  pip install bpy
    python tools/add_character_skeleton.py art/characters/character_template.blend [--again]
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

FILE = os.path.abspath(sys.argv[1])
FPS = 30

# Bone: (its parent, where it starts, where it ends). The character looks along -Y. (Chest and Neck, not
# Body and Head: Godot renames bones that are called the same as a part.)
BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.12)),
    "Hips": ("Root", (0, 0, 0.17), (0, 0, 0.29)),
    "Chest": ("Hips", (0, 0, 0.29), (0, 0, 0.60)),
    "Neck": ("Chest", (0, 0, 0.615), (0, 0, 1.30)),
    "Arm.L": ("Chest", (0.135, 0, 0.565), (0.22, 0, 0.375)),
    "Arm.R": ("Chest", (-0.135, 0, 0.565), (-0.22, 0, 0.375)),
    "Leg.L": ("Hips", (0.143, 0, 0.195), (0.143, 0, 0.0)),
    "Leg.R": ("Hips", (-0.143, 0, 0.195), (-0.143, 0, 0.0)),
    "Tail": ("Hips", (0, 0.125, 0.21), (0, 0.35, 0.28)),  # for the animals
}
# Which part hangs on which bone. (Ears and eyes hang on the head, the spots on their part.)
PARTS = {"Body": "Chest", "Head": "Neck", "Arm.L": "Arm.L", "Arm.R": "Arm.R", "Leg.L": "Leg.L", "Leg.R": "Leg.R",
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
        if name in ("Root", "Hips", "Neck"):
            bone.location = rest.inverted() @ Vector(change.get("move", (0, 0, 0)))
            bone.keyframe_insert("location", frame=frame, group=name)
        if name.startswith("Arm"):  # arms can stretch: they're too short to reach past the big head
            bone.scale = (1, change.get("long", 1), 1)
            bone.keyframe_insert("scale", frame=frame, group=name)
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
        pose["Chest"] = {"turn": turn(lean, yaw=front * swing * 0.22)}
        pose["Neck"] = {"turn": turn(-lean * 0.7 + 2.0 * math.cos(math.tau * 2 * t + 0.8), roll=-sway * 1.3 * side, yaw=-front * swing * 0.10)}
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
        "Neck": {"turn": turn(1.5 * wave(t, -0.1)), "move": (0, 0, 0.004 * breath)},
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
        "Chest": {"turn": turn(tilt)},
        "Neck": {"turn": turn(-tilt * 1.4)},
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
        "Chest": {"turn": turn(amount * 50)},
        "Neck": {"turn": turn(-amount * 20)},
        "Arm.L": {"turn": turn(0, -4 - amount * 180)},
        "Arm.R": {"turn": turn(0, 4 + amount * 180)},
        "Tail": {"turn": turn(amount * 100)},
    })
    return pose


movement("land", 9, {0: squash(0.05, 6), 2: squash(0.20, 16), 6: squash(-0.03, 0), 9: stand}, False)

# --- Crouching, sitting, emotes, music and fishing ------------------------------------------------
# Arms: forward and outward in degrees from how they hang (24 degrees out); long: how far they stretch.


def arm(forward, outward, side, long=1.0):
    return {"turn": turn(-forward, -outward if side == "L" else outward), "long": long}


def loop(name, frames, steps, pose_at):
    """A loop from a function of t (0 to 1)."""
    movement(name, frames, {round(frames * i / steps, 2): pose_at(i / steps) for i in range(steps + 1)}, True)


def crouched(swing):
    def pose_at(t):
        front = math.cos(math.tau * t) * swing
        left, right = (front + 14, 24), (-front + 14, 24)
        pose = legs_pose(left, right)
        pose.update({
            "Root": {"size": (1.07, 0.82 + 0.01 * wave(t))},
            "Hips": {"move": (0, 0, lift({"L": left, "R": right}))},
            "Chest": {"turn": turn(24, roll=swing * 0.12 * wave(t))},
            "Neck": {"turn": turn(-20)},
            "Arm.L": arm(20 - front, 22, "L"), "Arm.R": arm(20 + front, 22, "R"),
            "Tail": {"turn": turn(yaw=10 * wave(t))},
        })
        return pose
    return pose_at


loop("crouch", 60, 4, crouched(0))
loop("crouch_walk", 20, 8, crouched(26))


def sitting(t, rod):
    """The seat is just under the hips; the legs dangle in front."""
    pose = legs_pose((76 + 5 * wave(t), 5), (76 - 5 * wave(t), 5))
    pose.update({
        "Root": {"size": (1, 1 + 0.008 * wave(t, 0.25))},
        "Chest": {"turn": turn(-5)},
        "Neck": {"turn": turn(5 + 1.5 * wave(t))},
        "Arm.L": arm(18, 10, "L"), "Arm.R": arm(74 + 2 * wave(t), -6, "R", 1.45) if rod else arm(18, 10, "R"),
        "Tail": {"turn": turn(yaw=14 * wave(t))},
    })
    return pose


loop("sit", 60, 4, lambda t: sitting(t, False))
loop("sit_fish", 60, 4, lambda t: sitting(t, True))
loop("fish", 60, 4, lambda t: {
    **legs_pose((10, 4), (-8, 4)),
    "Hips": {"move": (0, 0, lift({"L": (10, 4), "R": (-8, 4)}))},
    "Root": {"size": (1, 1 + 0.01 * wave(t))},
    "Chest": {"turn": turn(3, yaw=6)},
    "Neck": {"turn": turn(2 + 1.5 * wave(t), yaw=-6)},
    "Arm.L": arm(14, 12, "L"), "Arm.R": arm(74 + 2 * wave(t), -6, "R", 1.45),
    "Tail": {"turn": turn(yaw=10 * wave(t))}})

# One arm high beside the head, waving; the body leans the other way.
loop("wave", 16, 8, lambda t: {
    **legs_pose((0, 3), (0, 3)),
    "Hips": {"move": (0, 0, lift({"L": (0, 3), "R": (0, 3)}) + 0.012 * abs(wave(t)))},
    "Chest": {"turn": turn(0, roll=6)},
    "Neck": {"turn": turn(0, roll=5 + 3 * wave(t))},
    "Arm.L": arm(0, 12, "L"), "Arm.R": arm(8, 80 + 15 * wave(t), "R", 2.3),
    "Tail": {"turn": turn(yaw=22 * wave(t))}})


def cheering(t):
    up = abs(math.sin(math.pi * t))
    legs = (10 * up, 5 + 14 * up)
    return {
        **legs_pose(legs, legs),
        "Root": {"size": (1 + 0.10 * (1 - up) ** 3, 1 - 0.14 * (1 - up) ** 3)},
        "Hips": {"move": (0, 0, lift({"L": legs, "R": legs}) + 0.30 * up)},
        "Neck": {"turn": turn(-8 * up)},
        "Arm.L": arm(8, 66 + 26 * up, "L", 2.3), "Arm.R": arm(8, 66 + 26 * up, "R", 2.3),
        "Tail": {"turn": turn(20 * up)}}


loop("cheer", 13, 8, cheering)


def dancing(t):
    side = wave(t)
    left, right = (0, 4 + 26 * max(side, 0)), (0, 4 + 26 * max(-side, 0))
    return {
        **legs_pose(left, right),
        "Hips": {"move": (-0.05 * side, 0, lift({"L": left, "R": right}) + 0.03 * abs(math.cos(math.tau * t))), "turn": turn(yaw=22 * side, roll=-7 * side)},
        "Chest": {"turn": turn(0, roll=-8 * side)},
        "Neck": {"turn": turn(6 * math.cos(math.tau * 2 * t), roll=13 * side)},
        "Arm.L": arm(12, 58 + 32 * side, "L", 2.0), "Arm.R": arm(12, 58 - 32 * side, "R", 2.0),
        "Tail": {"turn": turn(yaw=-30 * side)}}


loop("dance", 32, 8, dancing)
loop("nap", 90, 4, lambda t: {
    **legs_pose((4, 14), (-4, 14)),
    "Root": {"size": (1 + 0.02 * wave(t), 1)},
    "Neck": {"turn": turn(0, roll=5)},
    "Arm.L": arm(12, 38, "L", 1.3), "Arm.R": arm(38 + 4 * wave(t), -12, "R", 1.3)})  # one hand on the belly


def music(t):
    return {
        **legs_pose((6, 5), (-4, 5)),
        "Hips": {"move": (0, 0, lift({"L": (6, 5), "R": (-4, 5)}) + 0.012 * abs(wave(t))), "turn": turn(roll=3 * wave(t))},
        "Neck": {"turn": turn(6 + 3 * math.cos(math.tau * 2 * t), roll=6 * wave(t))},
        "Tail": {"turn": turn(yaw=20 * wave(t))}}


loop("play_guitar", 48, 16, lambda t: {**music(t),
    "Arm.L": arm(58, 34, "L", 1.6), "Arm.R": arm(44 + 9 * wave(4 * t), -18, "R", 1.35)})
loop("play_ocarina", 60, 8, lambda t: {**music(t),
    "Arm.L": arm(104 + 3 * wave(t), -22, "L", 2.0), "Arm.R": arm(104 - 3 * wave(t), -22, "R", 2.0)})
# Holding up a catch: feet apart, chest out, both arms high.
loop("catch", 36, 4, lambda t: {
    **legs_pose((0, 15), (0, 15)),
    "Root": {"size": (1, 1 + 0.015 * wave(t))},
    "Hips": {"move": (0, 0, lift({"L": (0, 15), "R": (0, 15)}))},
    "Chest": {"turn": turn(-7)},
    "Neck": {"turn": turn(3, roll=3 * wave(t))},
    "Arm.L": arm(8, 88 + 4 * wave(t), "L", 2.4), "Arm.R": arm(8, 88 - 4 * wave(t), "R", 2.4),
    "Tail": {"turn": turn(yaw=26 * wave(t))}})

skeleton.animation_data.action = bpy.data.actions["idle"]
scene.frame_start, scene.frame_end = 0, 72
scene.frame_set(0)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=FILE)
print("movements:", [(a.name, a.frame_end) for a in bpy.data.actions])
