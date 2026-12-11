"""Partition the existing facility frames into rectangular pieces for Godot's Y sort.

Run after packing. Each covered pixel still samples the original atlas at the same UV.
The pieces interleave with carts, workers and stockpiles according to the ground depth
of the visible model surface. Empty pixels and the baked ground shadow draw first.
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import lib
import models_buildings as buildings

SPRITES = os.path.join(HERE, "../../assets/sprites")
CELL = 3  # atlas pixels per depth sample (two game pixels at the normal export scale)
BAND = 6  # projected ground depth in game pixels
RIGHT = Vector((1, 1, 0)).normalized()
CAMERA = Vector((math.sqrt(3 / 8), -math.sqrt(3 / 8), 0.5))
UP = CAMERA.cross(RIGHT)


def model_tree(model, facing):
    model.rotation_euler.z = -facing * math.pi / 2
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    vertices, polygons = [], []
    for child in model.children_recursive:
        if child.type != "MESH":
            continue
        obj = child.evaluated_get(graph)
        mesh = obj.data
        offset = len(vertices)
        vertices.extend(obj.matrix_world @ vertex.co for vertex in mesh.vertices)
        polygons.extend(tuple(i + offset for i in p.vertices) for p in mesh.polygons)
    return BVHTree.FromPolygons(vertices, polygons)


def partition(tree, frame):
    _, _, _, width, height, pivot_x, pivot_y, scale = frame
    unit = lib.PX_PER_UNIT * scale
    shadow = -64

    def sample(x, y):
        origin = CAMERA * 10 + RIGHT * ((x - pivot_x) / unit) + UP * ((pivot_y - y) / unit)
        hit = tree.ray_cast(origin, -CAMERA)[0]
        return round((hit.x - hit.y) * 16 / BAND) * BAND if hit else shadow

    coarse = np.array([[sample((x + min(x + CELL, width)) / 2, (y + min(y + CELL, height)) / 2)
                        for x in range(0, width, CELL)] for y in range(0, height, CELL)], dtype=np.int16)
    # Roof outlines, rails and posts need individual atlas-pixel samples. Broad
    # surfaces can share samples without growing the meshes at normal phone zoom.
    padded = np.pad(coarse, 1, mode="edge")
    neighbours = [padded[dy:dy + len(coarse), dx:dx + coarse.shape[1]] for dy in range(3) for dx in range(3)]
    edge = np.maximum.reduce(neighbours) - np.minimum.reduce(neighbours) > BAND
    depths = coarse.repeat(CELL, 0).repeat(CELL, 1)[:height, :width].copy()
    for cy, cx in zip(*np.nonzero(edge)):
        for y in range(cy * CELL, min((cy + 1) * CELL, height)):
            for x in range(cx * CELL, min((cx + 1) * CELL, width)):
                depths[y, x] = sample(x + 0.5, y + 0.5)

    # Antialiasing and mipmaps mix the solid model's colour into neighbouring
    # texels. Assign that fringe the nearest surface's depth ahead of the shadow.
    for _ in range(3):
        padded = np.pad(depths, 1, constant_values=shadow)
        nearest = np.maximum.reduce([padded[dy:dy + height, dx:dx + width]
                                     for dy, dx in ((0, 1), (1, 0), (1, 2), (2, 1))])
        depths = np.where(depths == shadow, nearest, depths)

    # Merge like-depth cells into horizontal runs, then merge identical runs vertically.
    bands = {}
    previous = {}
    for y, row in enumerate(depths):
        bottom = y + 1
        starts = [0, *(np.flatnonzero(np.diff(row)) + 1).tolist(), width]
        runs = [(int(row[x]), x, end) for x, end in zip(starts, starts[1:])]
        current = {}
        for depth, x, end in runs:
            key = (depth, x, end)
            rect = previous.get(key)
            if rect is None:
                rect = [x, y, end, bottom]
                bands.setdefault(depth, []).append(rect)
            else:
                rect[3] = bottom
            current[key] = rect
        previous = current
    return [[depth, [v for rect in rects for v in rect]] for depth, rects in sorted(bands.items())]


campaign = '--campaign' in sys.argv
if campaign:
    import models_campaign
with open(os.path.join(SPRITES, 'campaign_manifest.json' if campaign else 'manifest.json')) as handle:
    frames = json.load(handle)['sprites']
layers = {}
for name, facings in sorted(frames.items()):
    kind, tier_tag, tier = name.rpartition('_t')
    if not tier_tag or (kind not in models_campaign.FACILITIES if campaign else not hasattr(buildings, kind)):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lib._materials.clear()
    model = lib.empty(name)
    if campaign:
        models_campaign.build_facility(model, kind, int(tier))
    else:
        getattr(buildings, kind)(model, int(tier))
    layers[name] = [partition(model_tree(model, f), frame) for f, frame in enumerate(facings)]
with open(os.path.join(SPRITES, 'campaign_depth.json' if campaign else 'facility_depth.json'), 'w') as handle:
    json.dump(layers, handle, separators=(',', ':'))
