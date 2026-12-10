"""Stock piles, carried goods and item icons. `level` runs from 1 (a little) to 3 (a lot)."""

import math
import random

from lib import board_stack, box, crate, cyl, group, log, log_pile, sawhorse
from models_nature import boulder

ITEMS = ["logs", "stone", "firewood", "boards", "beams", "sleepers", "blocks", "crates", "furniture",
         "gears", "frames", "trusses"]


def _gear(parent, pos, radius=0.17, lean=0.0, rot=0.0):
    holder = group(parent, pos, rot)
    holder.rotation_euler[0] = math.radians(lean)
    cyl(holder, radius, 0.055, (0, 0, 0), "timber_light", segments=12)
    cyl(holder, radius * 0.3, 0.075, (0, 0, -0.01), "timber_dark", segments=8)
    for i in range(8):
        angle = i * math.pi / 4
        box(holder, (0.07, 0.055, 0.05), (math.cos(angle) * radius, math.sin(angle) * radius, 0.003), "timber_light",
            rot=math.degrees(angle), bevel=0.008)
    return holder


def _chair(parent, pos, rot=0.0):
    holder = group(parent, pos, rot)
    box(holder, (0.17, 0.17, 0.03), (0, 0, 0.15), "timber_light", bevel=0.008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(holder, (0.03, 0.03, 0.15 if sy > 0 else 0.36), (sx * 0.07, sy * 0.07, 0), "timber", bevel=0.005)
    box(holder, (0.17, 0.025, 0.1), (0, -0.07, 0.26), "timber_light", bevel=0.006)
    return holder


def _table(parent, pos, rot=0.0):
    holder = group(parent, pos, rot)
    box(holder, (0.42, 0.28, 0.035), (0, 0, 0.21), "timber_light", bevel=0.008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(holder, (0.035, 0.035, 0.21), (sx * 0.17, sy * 0.1, 0), "timber", bevel=0.005)
    return holder


def _frame_panel(parent, pos, lean=14.0, rot=0.0):
    holder = group(parent, pos, rot)
    panel = group(holder, (0, 0, 0))
    panel.rotation_euler[0] = math.radians(lean)
    width, height, t = 0.72, 0.52, 0.045
    box(panel, (width, t, t), (0, 0, 0), "timber_pale", bevel=0.006)
    box(panel, (width, t, t), (0, 0, height - t), "timber_pale", bevel=0.006)
    for i in range(5):
        x = -width / 2 + t / 2 + i * (width - t) / 4
        box(panel, (t, t, height), (x, 0, 0), "timber_pale", bevel=0.006)
    brace = box(panel, (t * 0.8, t * 0.6, 0.6), (-width / 2 + 0.03, 0.01, 0.02), "timber_light", bevel=0.004)
    brace.rotation_euler[1] = math.radians(50)
    return holder


def _truss(parent, pos, lean=10.0, rot=0.0):
    holder = group(parent, pos, rot)
    panel = group(holder, (0, 0, 0))
    panel.rotation_euler[0] = math.radians(lean)
    span, rise, t = 0.84, 0.36, 0.055
    box(panel, (span, t, t), (0, 0, 0), "timber_light", bevel=0.006)
    for side in (-1, 1):
        rafter = box(panel, (t, t, math.hypot(span / 2, rise)), (side * span / 2, 0, t / 2), "timber_light", bevel=0.006)
        rafter.rotation_euler[1] = math.radians(-side * math.degrees(math.atan2(span / 2, rise)))
        strut = box(panel, (t * 0.8, t * 0.8, 0.24), (side * 0.2, 0, t), "timber", bevel=0.004)
        strut.rotation_euler[1] = math.radians(side * 32)
    box(panel, (t, t, rise), (0, 0, t / 2), "timber", bevel=0.006)
    return holder


def pile(parent, item, level=2):
    root = group(parent, (0, 0, 0))
    rng = random.Random(hash((item, level)) & 0xFFFF)
    if item == "logs":
        log_pile(root, (0, 0, 0), rows=[(2,), (3, 2), (4, 3, 2)][level - 1], length=0.82, radius=0.085)
    elif item == "stone":
        spots = [(-0.1, 0.05), (0.14, -0.08), (0.0, -0.22), (-0.24, -0.12), (0.22, 0.16), (-0.12, 0.24), (0.05, 0.02)]
        for i in range([2, 4, 7][level - 1]):
            x, y = spots[i]
            rock = boulder(root, 0.2 + 0.05 * (i % 3), seed=i * 3 + 1, mat=["stone", "stone_dark", "stone_light"][i % 3])
            rock.location = (x, -y, 0.1 if i == 6 else 0.0)
    elif item == "firewood":
        rows = [1, 2, 3][level - 1]
        if level == 3:
            for x in (-0.33, 0.33):
                box(root, (0.04, 0.04, 0.42), (x, 0, 0), "timber_dark", bevel=0.006)
        for row in range(rows):
            for i in range(6 if level > 1 else 4):
                log(root, 0.043, 0.26, (-0.25 + i * 0.1 + (0.05 if row % 2 else 0), 0, row * 0.085), rot=90,
                    bark="timber", end="timber_pale")
    elif item == "boards":
        board_stack(root, (0, 0, 0), count=4, layers=[2, 4, 7][level - 1], length=0.84)
    elif item == "beams":
        for layer in range(level):
            for i in range(3 if level > 1 else 2):
                offset = (i - (1 if level > 1 else 0.5)) * 0.19
                if layer % 2:
                    box(root, (0.16, 0.8, 0.14), (offset, 0, layer * 0.15), "timber_light", bevel=0.012)
                else:
                    box(root, (0.8, 0.16, 0.14), (0, offset, layer * 0.15), "timber_light", bevel=0.012)
    elif item == "sleepers":
        for layer in range([1, 3, 5][level - 1]):
            for i in range(3):
                offset = (i - 1) * 0.2
                if layer % 2:
                    box(root, (0.17, 0.62, 0.1), (offset, 0, layer * 0.105), "bark_dark", bevel=0.012)
                else:
                    box(root, (0.62, 0.17, 0.1), (0, offset, layer * 0.105), "bark_dark", bevel=0.012)
    elif item == "blocks":
        plan = [[(0, 0, 0), (1, 0, 0)], [(0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0), (0.5, 0.5, 1)],
                [(0, 0, 0), (1, 0, 0), (2, 0, 0), (0, 1, 0), (1, 1, 0), (2, 1, 0), (0.5, 0.5, 1), (1.5, 0.5, 1), (1, 0.5, 2)]][level - 1]
        cols = 3 if level == 3 else 2
        for i, (cx, cy, cz) in enumerate(plan):
            box(root, (0.25, 0.2, 0.16), ((cx - (cols - 1) / 2) * 0.27, (cy - 0.5) * 0.22 if level > 1 else 0, cz * 0.165),
                ["stone_light", "stone"][i % 2], bevel=0.015)
    elif item == "crates":
        plan = [[(0, 0, 0)], [(-0.15, 0, 0), (0.15, 0.03, 0), (0, 0, 1)],
                [(-0.28, -0.1, 0), (0.02, -0.12, 0), (0.3, -0.08, 0), (-0.14, 0.2, 0), (0.17, 0.2, 0), (-0.12, -0.1, 1), (0.18, -0.08, 1)]][level - 1]
        for i, (x, y, z) in enumerate(plan):
            crate(root, (x, y, z * 0.27), size=0.26, rot=rng.uniform(-8, 8))
    elif item == "furniture":
        if level == 1:
            _chair(root, (0, 0, 0), rot=200)
        elif level == 2:
            _table(root, (-0.05, -0.08, 0), rot=10)
            _chair(root, (0.12, 0.24, 0), rot=170)
        else:
            _table(root, (-0.12, -0.14, 0), rot=10)
            _chair(root, (0.05, 0.2, 0), rot=170)
            _chair(root, (-0.3, 0.2, 0), rot=190)
            box(root, (0.3, 0.2, 0.5), (0.3, -0.2, 0), ("timber", "planks_v"), bevel=0.012)
            box(root, (0.32, 0.22, 0.03), (0.3, -0.2, 0.5), "timber_dark", bevel=0.008)
    elif item == "gears":
        if level == 1:
            _gear(root, (0, 0, 0.0))
        elif level == 2:
            _gear(root, (-0.08, -0.06, 0.0))
            _gear(root, (0.1, 0.1, 0.07), radius=0.14)
        else:
            for i in range(3):
                _gear(root, (-0.1, -0.08, i * 0.075), radius=0.18 - i * 0.015, rot=i * 17)
            leaning = _gear(root, (0.24, 0.16, 0.16), radius=0.15, lean=72, rot=30)
    elif item == "frames":
        box(root, (0.06, 0.06, 0.5), (0, -0.2, 0), "timber_dark", bevel=0.008)
        for i in range(level):
            _frame_panel(root, (0, -0.12 + i * 0.13, 0))
    elif item == "trusses":
        box(root, (0.06, 0.06, 0.42), (0, -0.22, 0), "timber_dark", bevel=0.008)
        for i in range(level):
            _truss(root, (0, -0.14 + i * 0.14, 0))
    return root
