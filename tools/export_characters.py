"""Brings the characters from Blender into the game: art/characters/*.blend -> client/assets/characters/.

Run it after changing a character or a hairstyle in Blender, then open Godot once so it imports them.
Needs Blender's Python module:  pip install bpy
    python tools/export_characters.py
"""
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "..", "art", "characters")
GAME = os.path.join(HERE, "..", "client", "assets", "characters")
FILES = {"character_template.blend": "human.glb", "hair_styles.blend": "hair.glb"}

os.makedirs(GAME, exist_ok=True)
for source, target in FILES.items():
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(os.path.join(ART, source)))
    guide = bpy.data.collections.get("Guide (not exported)")
    for made in list(guide.objects) if guide else []:
        bpy.data.objects.remove(made, do_unlink=True)
    moves = len(bpy.data.actions) > 0
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(GAME, target)), export_format="GLB",
        export_animations=moves, export_animation_mode="ACTIONS", export_force_sampling=True,
        export_optimize_animation_size=True)
    print("exported", target)
