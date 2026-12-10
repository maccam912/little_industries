"""Render a few assets together to judge the look. Not part of the bake."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib
import models_buildings as mb
import models_nature as mn
import models_people as mp

out = sys.argv[sys.argv.index("--") + 1]
tier = int(sys.argv[sys.argv.index("--") + 2]) if len(sys.argv) > sys.argv.index("--") + 2 else 1
scene = lib.reset_scene()
root = lib.empty("root")
mb.sawmill(root, tier)
for i, (x, y) in enumerate([(-2.6, -1.5), (-2.2, 0.2), (-3.0, 1.0), (2.4, -2.2), (3.0, -0.8)]):
    tree = mn.spruce(root, height=1.5 + 0.25 * (i % 3), seed=i)
    tree.location = (x, -y, 0)
mn.broadleaf(root, seed=3).location = (2.6, -1.4, 0)
mn.stump(root).location = (-2.0, -1.6, 0)
mn.boulder(root, 0.5, seed=2).location = (2.2, -2.4, 0)
mn.bush(root, seed=1).location = (1.9, -2.0, 0)
for i, (role, pose, frame, x, y, ang) in enumerate([
        ("logger", "work", 0, -0.45, 1.05, 0), ("maker", "work", 2, 0.45, 1.05, 180),
        ("hauler", "carry", 0, 0.2, 2.2, 45), ("mason", "walk", 0, -1.2, 2.4, 135),
        ("hauler", "push", 1, 1.6, 2.0, 300), ("logger", "idle", 0, -2.2, 2.2, 90)]):
    w = mp.worker(root, role, pose, frame)
    w.location = (x, -y, 0)
    w.rotation_euler = (0, 0, -__import__("math").radians(ang))
cart = mp.handcart(root, 2)
cart.location = (1.6 + 0.3, -(2.0 - 0.5), 0)
cart.rotation_euler = (0, 0, -__import__("math").radians(300))
lib.log_pile(root, (-1.0, 1.05, 0), rows=(3, 2), length=0.8, radius=0.085, rot=90)
lib.board_stack(root, (1.0, 1.05, 0), rot=90, length=0.8)

# An opaque ground makes it easier to judge colour against the valley floor.
catcher = __import__("bpy").data.objects["catcher"]
catcher.is_shadow_catcher = False
catcher.data.materials.append(lib.material("grass"))
scene.render.film_transparent = False
lib.set_frame(scene, 1100, 900, 520)
lib.render(scene, root, 0, out)
