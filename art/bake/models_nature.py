"""Trees, rocks and ground cover."""

import math
import random

import bpy

from lib import box, cyl, group, sphere, _finish, _place


def _skirt(parent, radius, height, z, mat, segments=11, jag=0.16, seed=0, top=0.02):
    """A cone of boughs with an uneven hem, flat shaded so the tiers catch the light."""
    rng = random.Random(seed)
    verts, faces = [], []
    for i in range(segments):
        angle = 2 * math.pi * (i + rng.uniform(-0.2, 0.2)) / segments
        r = radius * (1 + (jag if i % 2 else -jag) * rng.uniform(0.5, 1.0))
        verts.append((r * math.cos(angle), r * math.sin(angle), -height * 0.08 * (i % 2)))
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((top * math.cos(angle), top * math.sin(angle), height))
    faces.append(tuple(reversed(range(segments))))
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    mesh = bpy.data.meshes.new("skirt")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("skirt", mesh)
    _place(obj, (0, 0, z))
    return _finish(obj, parent, mat, 0.0)


def spruce(parent, height=1.7, seed=0, tiers=4):
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    lean = group(root, (0, 0, 0))
    lean.rotation_euler = (math.radians(rng.uniform(-3, 3)), math.radians(rng.uniform(-3, 3)), rng.uniform(0, 6.28))
    trunk = height * 0.2
    cyl(lean, 0.075, trunk + 0.1, (0, 0, 0), "bark", top=0.055, segments=8)
    crown = height - trunk
    base_radius = height * 0.26
    for tier in range(tiers):
        t = tier / tiers
        radius = base_radius * (1 - t * 0.78)
        tier_height = crown / tiers * 1.55
        z = trunk + crown * t
        mat = ["spruce_deep", "spruce_dark", "spruce_dark", "spruce"][min(tier, 3)]
        _skirt(lean, radius, tier_height, z, mat, seed=seed * 7 + tier)
    return root


def broadleaf(parent, height=1.3, seed=0):
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    cyl(root, 0.07, height * 0.5, (0, 0, 0), "bark", top=0.05, segments=8)
    for i in range(5):
        angle = rng.uniform(0, 6.28)
        spread = rng.uniform(0.0, 0.22)
        radius = rng.uniform(0.26, 0.36) * height / 1.3
        sphere(root, radius, (math.cos(angle) * spread, math.sin(angle) * spread,
                              height * 0.42 + rng.uniform(0, 0.3) * height / 1.3),
               ["leaf", "leaf_light", "leaf_dark"][i % 3], squash=0.85, segments=10, rings=6)
    return root


def sapling(parent, seed=0):
    root = group(parent, (0, 0, 0))
    cyl(root, 0.025, 0.14, (0, 0, 0), "bark", segments=6)
    _skirt(root, 0.13, 0.24, 0.1, "spruce_light", segments=9, seed=seed)
    _skirt(root, 0.09, 0.2, 0.22, "spruce_light", segments=9, seed=seed + 1)
    return root


def stump(parent, seed=0):
    root = group(parent, (0, 0, 0))
    cyl(root, 0.1, 0.11, (0, 0, 0), "bark", top=0.085, segments=9)
    cyl(root, 0.078, 0.012, (0, 0, 0.11), "timber_pale", segments=9)
    return root


def boulder(parent, size=0.5, seed=0, mat="stone"):
    """An angular rock built from a jittered, flat shaded sphere."""
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    count = 1 + (size > 0.45) + (size > 0.8)
    for i in range(count):
        radius = size * (0.55 if i == 0 else rng.uniform(0.28, 0.4))
        angle = rng.uniform(0, 6.28)
        offset = 0 if i == 0 else size * 0.55
        rock = sphere(root, radius, (math.cos(angle) * offset, math.sin(angle) * offset, -radius * 0.3),
                      mat if i == 0 else "stone_dark", squash=rng.uniform(0.6, 0.85), segments=7, rings=5)
        for vertex in rock.data.vertices:
            vertex.co.x *= 1 + rng.uniform(-0.2, 0.2)
            vertex.co.y *= 1 + rng.uniform(-0.2, 0.2)
            vertex.co.z *= 1 + rng.uniform(-0.15, 0.15)
        for poly in rock.data.polygons:
            poly.use_smooth = False
    return root


def rock_face(parent, seed=0):
    """A one-tile chunk of quarry outcrop."""
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    for i in range(4):
        w = rng.uniform(0.4, 0.62)
        d = rng.uniform(0.4, 0.62)
        h = rng.uniform(0.35, 0.95)
        x = rng.uniform(-0.22, 0.22)
        y = rng.uniform(-0.22, 0.22)
        slab = box(root, (w, d, h), (x, y, 0), ["stone", "stone_dark", "stone_light"][i % 3],
                   rot=rng.uniform(-18, 18), bevel=0.05)
        slab.rotation_euler[0] = math.radians(rng.uniform(-6, 6))
    return root


def tuft(parent, seed=0, flower=None):
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    for i in range(5):
        angle = rng.uniform(0, 6.28)
        blade = box(root, (0.03, 0.012, rng.uniform(0.07, 0.14)),
                    (math.cos(angle) * 0.05, math.sin(angle) * 0.05, 0), "spruce_light", bevel=0.0)
        blade.rotation_euler = (math.radians(rng.uniform(-22, 22)), math.radians(rng.uniform(-22, 22)), angle)
    if flower:
        for i in range(3):
            angle = rng.uniform(0, 6.28)
            sphere(root, 0.028, (math.cos(angle) * 0.07, math.sin(angle) * 0.07, 0.08), flower, segments=6, rings=4)
    return root


def bush(parent, seed=0):
    rng = random.Random(seed)
    root = group(parent, (0, 0, 0))
    for i in range(3):
        angle = rng.uniform(0, 6.28)
        sphere(root, rng.uniform(0.14, 0.2), (math.cos(angle) * 0.1, math.sin(angle) * 0.1, -0.04),
               ["leaf_dark", "leaf", "spruce"][i], squash=0.8, segments=8, rings=5)
    return root
