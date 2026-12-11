"""Render every sprite frame to art/bake/out/raw. Run through tools/bake_art.sh.

Facing f shows the model turned a quarter turn f times, matching the game's view
rotation, so a building placed with rotation r is drawn with facing (r + view) % 4.
Workers and carts use eight headings, 45 degrees apart in tile space.
"""

import json
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy

import lib
import models_buildings as mb
import models_items as mi
import models_nature as mn
import models_people as mp

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
campaign = "--campaign" in args
if campaign:
    args.remove("--campaign")
out_dir = args[0]
only = args[1].split(",") if len(args) > 1 else []
os.makedirs(out_dir, exist_ok=True)

ASSETS = []  # (name, builder, headings in degrees, (width, height, origin_y), options)


def add(name, builder, headings, frame, **options):
    ASSETS.append((name, builder, headings, frame, options))


QUARTER = [0, 90, 180, 270]
EIGHT = [i * 45 for i in range(8)]
B3 = (640, 544, 350)
B2 = (480, 448, 290)

for tier in (1, 2, 3):
    add(f"forestry_t{tier}", lambda r, t=tier: mb.forestry(r, t), QUARTER, B2)
    for kind in ("sawmill", "workshop", "quarry", "stoneyard", "framing", "warehouse"):
        add(f"{kind}_t{tier}", lambda r, k=kind, t=tier: getattr(mb, k)(r, t), QUARTER, B3)
add("station", mb.station, QUARTER, B2)
add("platform", mb.platform, QUARTER, (768, 448, 210))
add("track", mb.track, QUARTER, (192, 144, 76), catcher=False)
add("buffer_stop", mb.buffer_stop, QUARTER, (224, 208, 130))
for kind in "abc":
    add(f"cottage_{kind}", lambda r, k=kind: mb.cottage(r, k), QUARTER, B2)
add("hall", mb.hall, QUARTER, (640, 608, 420))
add("well", mb.well, QUARTER, (224, 256, 170))
add("site_2", lambda r: mb.site(r, 2), QUARTER, B2)
add("site_3", lambda r: mb.site(r, 3), QUARTER, B3)
add("stakes", mb.stakes, QUARTER, (224, 224, 150))
add("campfire", mb.campfire, QUARTER, (288, 224, 130))
add("lamp", lambda r: lib.lamp_post(r, (0, 0, 0)), [0], (160, 224, 180))
for stage in range(5):
    add(f"bridge_s{stage}_back", lambda r, s=stage: mb.bridge(r, s, "back"), QUARTER, (768, 512, 250), catcher_z=-0.35)
    if stage >= 3:
        for side, tag in (("front+", "p"), ("front-", "n")):
            add(f"bridge_s{stage}_front{tag}", lambda r, s=stage, sd=side: mb.bridge(r, s, sd), QUARTER, (768, 512, 250),
                catcher=False)

for i in range(4):
    add(f"spruce_{i}", lambda r, i=i: mn.spruce(r, height=1.45 + 0.2 * i, seed=11 + i), [0], (288, 288, 230))
for i in range(2):
    add(f"spruce_young_{i}", lambda r, i=i: mn.spruce(r, height=0.85 + 0.15 * i, seed=31 + i, tiers=3), [0], (192, 192, 150))
    add(f"broadleaf_{i}", lambda r, i=i: mn.broadleaf(r, height=1.2 + 0.2 * i, seed=5 + i), [0], (288, 288, 220))
    add(f"bush_{i}", lambda r, i=i: mn.bush(r, seed=3 + i), [0], (160, 128, 90))
    add(f"tuft_{i}", lambda r, i=i: mn.tuft(r, seed=i), [0], (64, 64, 44), catcher=False)
    add(f"flowers_{i}", lambda r, i=i: mn.tuft(r, seed=7 + i, flower=["paper", "brass"][i]), [0], (64, 64, 44), catcher=False)
add("sapling", mn.sapling, [0], (128, 128, 96))
add("stump", mn.stump, [0], (128, 112, 76))
for i in range(3):
    add(f"boulder_{i}", lambda r, i=i: mn.boulder(r, 0.3 + 0.18 * i, seed=20 + i), [0], (256, 208, 130))
    add(f"rock_{i}", lambda r, i=i: mn.rock_face(r, seed=40 + i), [0], (288, 288, 200))

for role in mp.ROLES:
    for pose, frames in mp.POSES.items():
        for frame in range(frames):
            add(f"w_{role}_{pose}_{frame}", lambda r, ro=role, p=pose, f=frame: mp.worker(r, ro, p, f), EIGHT,
                (128, 160, 118), scale=1.18)
add("cart_t2", lambda r: mp.handcart(r, 2), EIGHT, (192, 160, 104))
add("cart_t3", lambda r: mp.handcart(r, 3), EIGHT, (224, 176, 112))
add("loco", mp.locomotive, QUARTER, (448, 352, 220))
add("wagon", lambda r: mp.wagon(r, "flat"), QUARTER, (384, 288, 180))

for item in mi.ITEMS:
    for level in (1, 2, 3):
        add(f"pile_{item}_{level}", lambda r, it=item, lv=level: mi.pile(r, it, lv), QUARTER, (224, 208, 130))
    add(f"carry_{item}", lambda r, it=item: mi.pile(r, it, 1), QUARTER, (112, 112, 72), catcher=False, scale=0.72)
    add(f"carry_diagonal_{item}", lambda r, it=item: mi.pile(r, it, 1), EIGHT[1::2], (112, 112, 72), catcher=False, scale=0.72)
    add(f"icon_{item}", lambda r, it=item: mi.pile(r, it, 2), [0], (160, 160, 104), catcher=False, zoom=1.55)

if campaign:
    import models_campaign as campaign_models
    ASSETS.clear()
    campaign_models.add_assets(add, QUARTER, EIGHT)

scene = lib.reset_scene()
catcher = bpy.data.objects["catcher"]
started = time.time()
count = 0
meta = {}
for name, builder, headings, frame, options in ASSETS:
    if only and not any(name.startswith(prefix) for prefix in only):
        continue
    root = lib.empty(name)
    model = builder(root)
    scale = options.get("scale", 1.0)
    model.scale = (scale, scale, scale)
    zoom = options.get("zoom", 1.0)
    width, height, origin_y = frame
    lib.set_frame(scene, width, height, origin_y)
    scene.camera.data.ortho_scale = max(width, height) / (lib.PX_PER_UNIT * zoom)
    catcher.location.z = options.get("catcher_z", 0.0)
    for index, heading in enumerate(headings):
        path = os.path.join(out_dir, f"{name}__{index}.png")
        lib.render(scene, root, heading, path, catcher=options.get("catcher", True))
        count += 1
    meta[name] = {"frames": len(headings), "origin": [width // 2, origin_y], "size": [width, height]}
    # Free the model before building the next one.
    stack = [root]
    doomed = []
    while stack:
        obj = stack.pop()
        doomed.append(obj)
        stack.extend(obj.children)
    for obj in doomed:
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if data and data.users == 0 and isinstance(data, bpy.types.Mesh):
            bpy.data.meshes.remove(data)

meta_path = os.path.join(out_dir, "frames.json")
existing = {}
if only and os.path.exists(meta_path):
    with open(meta_path) as handle:
        existing = json.load(handle)
existing.update(meta)
with open(meta_path, "w") as handle:
    json.dump(existing, handle, indent=1, sort_keys=True)
print(f"BAKED {count} frames in {time.time() - started:.1f}s")
