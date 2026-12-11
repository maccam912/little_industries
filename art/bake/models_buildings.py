"""Depot facilities. Each builder takes a tier from 1 to 3 and keeps the same body across tiers.

Footprints are square and centred on the origin. The yard and work spots face +y.
"""

import math

from lib import (barrel, board_stack, box, chimney, crate, cyl, door, fence, gable_house, group,
                 lamp_post, log, log_pile, prism, roof, sawhorse, sphere, window)


def _posts(parent, xs, ys, height, mat="timber_dark", size=0.1):
    for x in xs:
        for y in ys:
            box(parent, (size, size, height), (x, y, 0), mat, bevel=0.012)


def _steam_engine(parent, pos, stack=1.5, rot=0.0, big=False):
    """A boiler on a brick bed with a stack. The stack top is the smoke marker."""
    holder = group(parent, pos, rot)
    scale = 1.25 if big else 1.0
    box(holder, (0.8 * scale, 0.46 * scale, 0.16), (0, 0, 0), ("brick", "brick"), bevel=0.02)
    cyl(holder, 0.2 * scale, 0.7 * scale, (-0.35 * scale, 0, 0.16 + 0.2 * scale), "iron", tilt=(0, 90))
    for x in (-0.3, 0.0, 0.3):
        cyl(holder, 0.208 * scale, 0.035, (x * scale, 0, 0.16 + 0.2 * scale), "brass", tilt=(0, 90))
    cyl(holder, 0.05, 0.1, (0.1, 0, 0.16 + 0.4 * scale), "brass")
    chimney(holder, (-0.26 * scale, 0, 0.16 + 0.36 * scale), stack, radius=0.085 * scale)
    wheel = group(holder, (0.3 * scale, 0.27 * scale, 0.36))
    cyl(wheel, 0.2 * scale, 0.045, (0, -0.02, 0), "loco_red", segments=14, tilt=(90, 0))
    cyl(wheel, 0.05, 0.07, (0, -0.035, 0), "iron_light", segments=8, tilt=(90, 0))
    return holder


def sawmill(parent, tier=1):
    root = group(parent, (0, 0, 0))
    shed_y = -0.55
    box(root, (2.72, 1.66, 0.07), (0, shed_y, 0), ("timber_gray", "planks_x"), bevel=0.015)
    _posts(root, (-1.28, 0, 1.28), (shed_y - 0.74, shed_y + 0.74), 1.05)
    box(root, (2.62, 0.06, 1.0), (0, shed_y - 0.76, 0.05), ("timber", "planks_v"), bevel=0.01)
    box(root, (0.06, 0.8, 1.0), (-1.3, shed_y - 0.36, 0.05), ("timber", "planks_v"), bevel=0.01)
    box(root, (2.66, 0.08, 0.1), (0, shed_y + 0.74, 0.98), "timber_dark", bevel=0.012)
    roof(root, (2.7, 1.62), (0, shed_y, 1.06), ("roof_slate", "shingles"), 0.52, overhang=0.16)
    for x in (-1.3, 1.3):
        prism(root, (0.05, 1.56, 0.5), (x, shed_y, 1.06), ("timber", "planks_v"), bevel=0.0)

    # The saw line inside the shed changes with each tier.
    if tier == 1:
        for x in (-0.55, 0.55):
            box(root, (0.1, 0.7, 0.42), (x, shed_y, 0.07), "timber_dark", bevel=0.012)
        log(root, 0.13, 1.5, (0, shed_y, 0.49))
        box(root, (0.03, 0.05, 0.75), (0.1, shed_y, 0.45), "steel", bevel=0.0)
        box(root, (0.05, 0.4, 0.04), (0.1, shed_y, 1.2), "timber_light", bevel=0.008)
    else:
        box(root, (1.5, 0.62, 0.36), (-0.3, shed_y + 0.05, 0.07), ("timber", "planks_h"), bevel=0.015)
        blade = group(root, (-0.1, shed_y + 0.05, 0.47))
        cyl(blade, 0.3, 0.02, (0, -0.01, 0), "steel", segments=18, tilt=(90, 0))
        cyl(blade, 0.07, 0.05, (0, -0.025, 0), "iron", segments=8, tilt=(90, 0))
        log(root, 0.11, 0.9, (-0.72, shed_y + 0.05, 0.43))
        _steam_engine(root, (1.0, shed_y - 0.3, 0), stack=1.55 if tier == 2 else 1.9, big=tier == 3)
        box(root, (0.04, 0.9, 0.04), (0.45, shed_y - 0.1, 0.62), "bark_dark", bevel=0.0)
    if tier == 3:
        # A clerestory vent and a roller deck out front mark the automated mill.
        box(root, (2.0, 0.5, 0.2), (0, shed_y, 1.5), ("timber", "planks_h"), bevel=0.012)
        roof(root, (2.1, 0.56), (0, shed_y, 1.7), ("roof_slate", "shingles"), 0.2, overhang=0.1)
        for x in (-0.6, 0.0, 0.6):
            box(root, (0.3, 0.52, 0.1), (x, shed_y, 1.55), "glass_dark", bevel=0.0)
        for side in (-1, 1):
            box(root, (0.06, 0.62, 0.22), (side * 0.3, 0.6, 0.0), "timber_dark", bevel=0.01)
        for i in range(4):
            cyl(root, 0.045, 0.6, (-0.3, 0.38 + i * 0.15, 0.2), "steel", segments=8, tilt=(0, 90))

    # Yard: a sawhorse between the two work spots, tools on the back wall.
    if tier < 3:
        sawhorse(root, (0.0, 0.8), width=0.5)
        log(root, 0.08, 0.8, (0.0, 0.8, 0.36))
    box(root, (0.5, 0.03, 0.3), (-0.75, shed_y - 0.72, 0.5), "timber_light", bevel=0.008)
    barrel(root, (1.22, 0.3, 0))
    return root


def forestry(parent, tier=1):
    """2x2. A log cabin at the back left, a chopping block and room for the log pile."""
    root = group(parent, (0, 0, 0))
    cabin = gable_house(root, (1.05, 0.85), (-0.42, -0.5), ("bark", "planks_h"), ("spruce_dark", "shingles"),
                        0.62, 0.42, base="stone_dark")
    door(cabin, (0.05, 0.43, 0.12), width=0.28, height=0.48)
    window(cabin, (0.53, 0.0, 0.32), rot=-90, width=0.24, height=0.22)
    chimney(cabin, (-0.3, -0.2, 0.7), 0.5, radius=0.07, mat="stone_dark", cap="stone")
    # Firewood under the eaves and an axe in the block.
    for i in range(5):
        log(root, 0.045, 0.3, (-0.85 + i * 0.1, 0.02, 0.0), rot=90)
    for i in range(4):
        log(root, 0.045, 0.3, (-0.8 + i * 0.1, 0.02, 0.08), rot=90)
    if tier < 3:
        cyl(root, 0.13, 0.2, (0.55, -0.55, 0), "bark", segments=10)
        cyl(root, 0.115, 0.012, (0.55, -0.55, 0.2), "timber_pale", segments=10)
        handle = box(root, (0.035, 0.035, 0.36), (0.6, -0.55, 0.2), "timber_light", bevel=0.006)
        handle.rotation_euler[1] = math.radians(28)
        box(root, (0.11, 0.03, 0.08), (0.56, -0.55, 0.21), "steel", bevel=0.006)
    if tier >= 2:
        # Crosscut saws on a rack and a log bunk.
        box(root, (0.06, 0.06, 0.6), (0.2, -0.92, 0), "timber_dark", bevel=0.01)
        box(root, (0.06, 0.06, 0.6), (0.9, -0.92, 0), "timber_dark", bevel=0.01)
        box(root, (0.8, 0.04, 0.05), (0.55, -0.92, 0.56), "timber_dark", bevel=0.008)
        box(root, (0.62, 0.02, 0.09), (0.55, -0.9, 0.4), "steel", bevel=0.0)
        box(root, (0.62, 0.02, 0.09), (0.55, -0.9, 0.24), "steel", bevel=0.0)
        for x in (-0.75, -0.25):
            box(root, (0.07, 0.7, 0.07), (x, 0.58, 0), "timber_dark", bevel=0.01)
    if tier == 3:
        # A steam donkey: boiler, winch drum and sled.
        donkey = group(root, (0.52, -0.45, 0))
        box(donkey, (0.8, 0.5, 0.08), (0, 0, 0), "timber_dark", bevel=0.015)
        cyl(donkey, 0.17, 0.5, (-0.18, 0, 0.08), "iron", segments=12)
        cyl(donkey, 0.178, 0.03, (-0.18, 0, 0.3), "brass", segments=12)
        chimney(donkey, (-0.18, 0, 0.58), 0.5, radius=0.06)
        drum = group(donkey, (0.2, 0, 0.26))
        cyl(drum, 0.13, 0.34, (0, -0.17, 0), "timber_light", segments=10, tilt=(90, 0))
        for y in (-0.19, 0.17):
            cyl(drum, 0.17, 0.025, (0, y, 0), "loco_red", segments=12, tilt=(90, 0))
    return root


def workshop(parent, tier=1):
    """3x3. An enclosed shop with a red roof and a bench under an awning."""
    root = group(parent, (0, 0, 0))
    wall_h = 0.85 if tier < 3 else 1.25
    shop = gable_house(root, (2.5, 1.35), (0, -0.72), ("timber_light", "planks_v"), ("roof_red", "shingles"),
                       wall_h, 0.6, base="stone")
    front = 0.68
    box(shop, (0.72, 0.05, 0.7), (-0.55, front, 0.12), "glass_dark", bevel=0.0)
    for side in (-1, 1):
        leaf = box(shop, (0.36, 0.04, 0.7), (-0.55 + side * 0.52, front + 0.12, 0.12), ("timber", "planks_v"), bevel=0.01)
        leaf.rotation_euler[2] = math.radians(side * 55)
    window(shop, (0.65, front, 0.42), width=0.34, height=0.3)
    window(shop, (1.26, 0.0, 0.42), rot=-90, width=0.34, height=0.3)
    if tier == 3:
        window(shop, (-0.55, front, 0.98), width=0.3, height=0.24)
        window(shop, (0.65, front, 0.98), width=0.3, height=0.24)
        window(shop, (1.26, 0.0, 0.98), rot=-90, width=0.3, height=0.24)
        box(shop, (0.9, 0.04, 0.2), (0.05, front + 0.02, 1.05), "paper", bevel=0.01)
    # Awning over the bench.
    awning = box(root, (1.5, 0.75, 0.04), (0.35, 0.28, wall_h - 0.02), ("roof_red", "planks_x"), bevel=0.01)
    awning.rotation_euler[0] = math.radians(-14)
    _posts(root, (-0.36, 1.06), (0.6,), wall_h - 0.2, size=0.07)
    box(root, (1.0, 0.36, 0.05), (0.0, 0.72, 0.3), "timber_pale", bevel=0.012)
    _posts(root, (-0.42, 0.42), (0.6, 0.84), 0.3, mat="timber_dark", size=0.06)
    box(root, (0.18, 0.14, 0.12), (-0.3, 0.72, 0.35), "iron", bevel=0.015)
    crate(root, (0.25, 0.72, 0.35), size=0.2, rot=20)
    barrel(root, (1.25, 0.25, 0))
    chimney(shop, (0.85, -0.3, wall_h + 0.3), 0.55, radius=0.09, mat="brick", cap="stone")
    if tier >= 2:
        _steam_engine(root, (-1.0, -0.05, 0), stack=1.5 if tier == 2 else 1.95, rot=90, big=tier == 3)
        # A belt drive running along the eaves.
        box(root, (1.7, 0.05, 0.05), (0.2, 0.02, wall_h + 0.02), "bark_dark", bevel=0.0)
        for x in (-0.4, 0.3, 1.0):
            wheel = group(root, (x, 0.02, wall_h + 0.04))
            cyl(wheel, 0.1, 0.05, (0, -0.025, 0), "iron_light", segments=10, tilt=(90, 0))
    return root


def quarry(parent, tier=1):
    """3x3. A stepped rock cut along the back with a tool shed, then a derrick, then a steam drill."""
    root = group(parent, (0, 0, 0))
    steps = [(-0.9, -1.05, 1.1, 0.75, 0.95), (0.0, -1.1, 1.0, 0.7, 1.3), (0.95, -1.05, 0.95, 0.8, 0.8),
             (-0.5, -0.55, 0.9, 0.5, 0.45), (0.55, -0.5, 1.0, 0.5, 0.55), (-1.2, -0.45, 0.5, 0.5, 0.3)]
    for i, (x, y, w, d, h) in enumerate(steps):
        slab = box(root, (w, d, h), (x, y, 0), ["stone", "stone_dark", "stone", "stone_light"][i % 4], rot=(i * 37) % 13 - 6, bevel=0.06)
        slab.rotation_euler[0] = math.radians((i * 5) % 7 - 3)
    for i, (x, y) in enumerate([(-0.2, -0.15), (0.25, -0.1), (1.2, 0.0)]):
        box(root, (0.22, 0.18, 0.14), (x, y, 0), "stone", rot=i * 31, bevel=0.03)
    shed = gable_house(root, (0.75, 0.62), (-1.05, 0.25), ("timber_gray", "planks_v"), "roof_tar", 0.5, 0.26, overhang=0.08)
    door(shed, (0.0, 0.315, 0.0), width=0.26, height=0.42)
    if tier >= 2:
        # A timber derrick with a boom and block.
        mast = group(root, (0.9, -0.2, 0))
        box(mast, (0.1, 0.1, 1.7), (0, 0, 0), "timber_dark", bevel=0.012)
        for angle in (135, 225):
            stay = box(mast, (0.05, 0.05, 1.55), (0, 0, 0), "timber", bevel=0.008)
            stay.rotation_euler = (0, math.radians(32), -math.radians(angle))
        boom = box(mast, (0.07, 0.07, 1.25), (0, 0, 0.35), "timber_light", bevel=0.008)
        boom.rotation_euler = (0, math.radians(-52), -math.radians(160))
        cyl(mast, 0.008, 0.7, (-0.92, 0.34, 0.42), "soot", segments=5)
        box(mast, (0.2, 0.2, 0.16), (-0.92, 0.34, 0.26), "stone_light", bevel=0.03)
    if tier == 3:
        _steam_engine(root, (0.1, 0.25, 0), stack=1.4, big=False)
        for x in (-0.3, 0.3):
            box(root, (0.04, 1.2, 0.04), (1.25 + x * 0.5, 0.8, 0), "iron_light", bevel=0.0)
    return root


def stoneyard(parent, tier=1):
    """3x3. A canvas canopy over the banker bench, then a frame saw, then a powered saw."""
    root = group(parent, (0, 0, 0))
    box(root, (2.5, 1.5, 0.05), (0, -0.6, 0), ("stone_light", "blocks"), bevel=0.012)
    _posts(root, (-1.15, 1.15), (-1.25, 0.05), 1.0, mat="timber_dark", size=0.09)
    canopy = roof(root, (2.4, 1.36), (0, -0.6, 1.0), "canvas", 0.34, overhang=0.12, trim="timber_dark")
    box(root, (2.3, 0.05, 0.55), (0, -1.28, 0.0), ("stone", "blocks"), bevel=0.015)
    # Banker bench with a block being dressed.
    box(root, (0.8, 0.45, 0.28), (0.0, 0.45, 0), ("timber", "planks_h"), bevel=0.015)
    box(root, (0.4, 0.3, 0.22), (0.0, 0.45, 0.28), "stone_light", bevel=0.02)
    box(root, (0.5, 0.36, 0.26), (-0.7, -0.75, 0.05), "stone", bevel=0.03)
    box(root, (0.42, 0.3, 0.2), (-0.62, -0.72, 0.31), "stone_light", bevel=0.03)
    barrel(root, (1.2, 0.3, 0))
    if tier >= 2:
        saw = group(root, (0.35, -0.6, 0.05))
        _posts(saw, (-0.4, 0.4), (-0.3, 0.3), 0.78, mat="timber_dark", size=0.07)
        box(saw, (0.9, 0.07, 0.07), (0, -0.3, 0.74), "timber_dark", bevel=0.01)
        box(saw, (0.9, 0.07, 0.07), (0, 0.3, 0.74), "timber_dark", bevel=0.01)
        box(saw, (0.7, 0.5, 0.3), (0, 0, 0), "stone_light", bevel=0.03)
        box(saw, (0.78, 0.015, 0.4), (0, 0.0, 0.22), "steel", bevel=0.0)
        box(saw, (0.84, 0.05, 0.05), (0, 0.0, 0.62), "timber_light", bevel=0.008)
    if tier == 3:
        _steam_engine(root, (-0.85, -0.2, 0.05), stack=1.75, rot=90)
    return root


def framing(parent, tier=1):
    """3x3. A truss stood up on the assembly floor beside a tool shed, then a gin pole, then a steam crane."""
    root = group(parent, (0, 0, 0))
    box(root, (1.9, 1.5, 0.05), (0.35, -0.65, 0), ("timber_gray", "planks_x"), bevel=0.012)
    shed = gable_house(root, (0.8, 1.1), (-1.02, -0.75), ("timber", "planks_v"), ("mustard", "shingles"), 0.7, 0.34,
                       rot=90, overhang=0.1)
    door(shed, (0.56, 0.0, 0.0), rot=-90, width=0.3, height=0.5)
    # A standing truss braced on trestles.
    truss = group(root, (0.35, -0.9, 0.05))
    box(truss, (1.7, 0.1, 0.1), (0, 0, 0.3), "timber_light", bevel=0.012)
    for side in (-1, 1):
        rafter = box(truss, (1.06, 0.09, 0.09), (side * 0.43, 0, 0.3), "timber_light", bevel=0.012)
        rafter.location.z = 0.63
        rafter.rotation_euler[1] = math.radians(side * 34)
        strut = box(truss, (0.07, 0.07, 0.35), (side * 0.42, 0, 0.38), "timber", bevel=0.008)
        strut.rotation_euler[1] = math.radians(side * -30)
    box(truss, (0.08, 0.08, 0.58), (0, 0, 0.38), "timber", bevel=0.008)
    for x in (-0.6, 0.6):
        sawhorse(root, (0.35 + x, -0.9, 0.05), rot=90, width=0.5, height=0.3)
    for i in range(3):
        box(root, (1.5, 0.11, 0.1), (0.35, -0.25 + i * 0.13, 0.05), "timber_pale", bevel=0.012)
    sawhorse(root, (0.0, 0.72), width=0.6)
    box(root, (0.9, 0.1, 0.09), (0.0, 0.72, 0.36), "timber_pale", bevel=0.012)
    if tier >= 2:
        pole = group(root, (1.25, -0.2, 0))
        mast = box(pole, (0.09, 0.09, 1.9), (0, 0, 0), "timber_dark", bevel=0.012)
        mast.rotation_euler = (0, math.radians(14), -math.radians(150))
        cyl(pole, 0.008, 0.9, (-0.4, -0.23, 0.85), "soot", segments=5)
        box(pole, (0.1, 0.06, 0.1), (-0.4, -0.23, 0.78), "iron", bevel=0.01)
    if tier == 3:
        _steam_engine(root, (1.0, 0.25, 0), stack=1.5)
        cab = group(root, (1.0, 0.25, 0))
        box(cab, (0.5, 0.5, 0.04), (0.0, -0.6, 0.9), "roof_tar", bevel=0.01)
    return root


def warehouse(parent, tier=1):
    """3x3. The depot store. It grows taller, then gains a clerestory and a hoist."""
    root = group(parent, (0, 0, 0))
    wall_h = [0.95, 1.2, 1.35][tier - 1]
    barn = gable_house(root, (2.6, 1.7), (0, -0.55), ("loco_green", "planks_v"), "roof_tar", wall_h, 0.62, base="stone")
    front = 0.855
    box(barn, (1.0, 0.05, 0.78), (0, front, 0.12), "glass_dark", bevel=0.0)
    box(barn, (0.56, 0.05, 0.8), (0.72, front + 0.03, 0.12), ("timber", "planks_v"), bevel=0.01)
    box(barn, (1.7, 0.05, 0.06), (0.3, front + 0.03, 0.95), "iron", bevel=0.0)
    box(barn, (2.66, 0.03, 0.08), (0, front + 0.01, wall_h + 0.08), "paper", bevel=0.0)
    box(barn, (0.03, 1.76, 0.08), (1.31, 0, wall_h + 0.08), "paper", bevel=0.0)
    window(barn, (1.31, -0.4, 0.5), rot=-90, width=0.3, height=0.26)
    window(barn, (1.31, 0.4, 0.5), rot=-90, width=0.3, height=0.26)
    box(barn, (0.5, 0.04, 0.26), (-0.85, front + 0.02, 0.62), "paper", bevel=0.01)
    # Loading dock across the front.
    box(root, (2.5, 0.42, 0.14), (0, 0.56, 0), ("timber", "planks_x"), bevel=0.015)
    crate(root, (-1.0, 0.56, 0.14), size=0.26)
    crate(root, (-0.72, 0.6, 0.14), size=0.2, rot=25)
    if tier >= 2:
        lean = box(root, (0.05, 1.3, 0.7), (-1.33, -0.55, 0), ("loco_green", "planks_v"), bevel=0.01)
        lean.location.x = -1.36
        slab = box(root, (0.5, 1.5, 0.05), (-1.5, -0.55, 0.74), "roof_tar", bevel=0.01)
        slab.rotation_euler[1] = math.radians(-18)
        _posts(root, (-1.68,), (-1.2, 0.1), 0.62, size=0.07)
        barrel(root, (-1.52, -0.9, 0))
        barrel(root, (-1.52, -0.6, 0))
    if tier == 3:
        box(barn, (1.6, 0.6, 0.24), (0, 0, wall_h + 0.5), ("loco_green", "planks_h"), bevel=0.012)
        roof(barn, (1.7, 0.66), (0, 0, wall_h + 0.74), "roof_tar", 0.22, overhang=0.1)
        for x in (-0.5, 0.0, 0.5):
            box(barn, (0.3, 0.63, 0.12), (x, 0, wall_h + 0.56), ("glass", "plain", 1.0), bevel=0.0)
        box(barn, (0.08, 0.6, 0.08), (0, front + 0.25, wall_h + 0.3), "timber_dark", bevel=0.01)
        cyl(barn, 0.008, 0.5, (0, front + 0.5, wall_h - 0.2), "soot", segments=5)
        lamp_post(root, (1.2, 1.2), height=0.85)
    return root


def station(parent):
    """2x2. A waiting shelter with a hipped roof, open toward the track on +y."""
    root = group(parent, (0, 0, 0))
    box(root, (1.5, 1.0, 0.08), (0, -0.3, 0), "stone", bevel=0.015)
    box(root, (1.4, 0.06, 0.8), (0, -0.74, 0.08), ("plaster", "planks_v"), bevel=0.01)
    for x in (-0.7, 0.7):
        box(root, (0.06, 0.5, 0.8), (x, -0.5, 0.08), ("plaster", "planks_v"), bevel=0.01)
    _posts(root, (-0.68, 0.68), (0.12,), 0.86, mat="enamel", size=0.08)
    box(root, (1.44, 0.08, 0.1), (0, 0.12, 0.84), "enamel", bevel=0.01)
    top = prism(root, (1.9, 1.3, 0.42), (0, -0.3, 0.92), ("roof_slate", "shingles"), ridge=0.45, bevel=0.01)
    box(root, (1.94, 1.34, 0.05), (0, -0.3, 0.9), "enamel", bevel=0.012)
    box(root, (1.0, 0.24, 0.05), (0, -0.55, 0.32), "timber", bevel=0.01)
    _posts(root, (-0.42, 0.42), (-0.55,), 0.24, mat="timber_dark", size=0.05)
    box(root, (0.6, 0.04, 0.2), (0, 0.17, 0.96), "paper", bevel=0.01)
    cyl(root, 0.11, 0.04, (0.0, -0.7, 0.62), "paper", segments=12, tilt=(90, 0))
    return root


def platform(parent, length=8.0, width=2.0):
    """A low timber deck. Drawn under workers, so it stays close to the ground."""
    root = group(parent, (0, 0, 0))
    box(root, (length - 0.1, width - 0.1, 0.08), (0, 0, 0), ("timber_gray", "planks_x"), bevel=0.012)
    box(root, (length - 0.06, 0.1, 0.1), (0, width / 2 - 0.08, 0), "timber_dark", bevel=0.01)
    box(root, (length - 0.06, 0.1, 0.1), (0, -width / 2 + 0.08, 0), "timber_dark", bevel=0.01)
    box(root, (length - 0.2, 0.05, 0.085), (0, width / 2 - 0.2, 0), "paper", bevel=0.0)
    return root


def track(parent, length=1.0):
    """One tile of track along local x: ballast, sleepers and rails."""
    root = group(parent, (0, 0, 0))
    bed = prism(root, (length, 0.86, 0.07), (0, 0, 0), "gravel", bevel=0.0, ridge=1.0)
    bed.scale = (1, 1, 1)
    box(root, (length, 0.6, 0.07), (0, 0, 0), "gravel", bevel=0.0)
    count = max(1, round(length * 3))
    for i in range(count):
        x = -length / 2 + (i + 0.5) * length / count
        box(root, (0.13, 0.7, 0.05), (x, 0, 0.055), "bark_dark", bevel=0.008)
    for side in (-1, 1):
        box(root, (length, 0.045, 0.05), (0, side * 0.3, 0.1), "steel", bevel=0.0)
    return root


def buffer_stop(parent):
    root = group(parent, (0, 0, 0))
    for side in (-1, 1):
        box(root, (0.1, 0.1, 0.5), (0, side * 0.3, 0.05), "timber_dark", bevel=0.012)
        brace = box(root, (0.08, 0.08, 0.6), (-0.3, side * 0.3, 0.05), "timber_dark", bevel=0.01)
        brace.rotation_euler[1] = math.radians(35)
    box(root, (0.12, 0.86, 0.16), (0.02, 0, 0.42), "loco_red", bevel=0.015)
    box(root, (0.13, 0.2, 0.165), (0.02, 0, 0.42), "paper", bevel=0.0)
    return root


def cottage(parent, kind="a"):
    """2x2 homes for the village. The door faces +y."""
    root = group(parent, (0, 0, 0))
    if kind == "a":
        house = gable_house(root, (1.3, 1.0), (-0.1, -0.3), "plaster", ("roof_red", "shingles"), 0.62, 0.5, base="stone")
        door(house, (-0.25, 0.505, 0.12), width=0.26, height=0.46)
        window(house, (0.3, 0.505, 0.36), width=0.24, height=0.22)
        window(house, (0.655, 0.0, 0.36), rot=-90, width=0.24, height=0.22)
        chimney(house, (0.35, -0.2, 0.86), 0.5, radius=0.08, mat="brick", cap="stone")
    elif kind == "b":
        house = gable_house(root, (1.0, 1.25), (-0.25, -0.2), ("timber", "planks_h"), ("roof_moss", "shingles"), 0.6, 0.46,
                            rot=90, base="stone_dark")
        door(house, (0.505, 0.0, 0.12), rot=-90, width=0.26, height=0.46)
        window(house, (0.0, 0.63, 0.36), width=0.24, height=0.22)
        chimney(house, (-0.2, -0.3, 0.8), 0.5, radius=0.08, mat="stone_dark", cap="stone")
        box(root, (0.5, 0.4, 0.06), (0.5, -0.2, 0), ("timber_gray", "planks_x"), bevel=0.01)
    else:
        house = gable_house(root, (1.2, 1.0), (-0.15, -0.3), "plaster", ("roof_slate", "shingles"), 0.95, 0.46,
                            base="stone_dark")
        box(house, (1.23, 1.03, 0.4), (0, 0, 0.1), ("stone_light", "blocks"), bevel=0.015)
        door(house, (-0.2, 0.52, 0.12), width=0.26, height=0.44)
        window(house, (0.3, 0.52, 0.3), width=0.22, height=0.18)
        window(house, (-0.25, 0.505, 0.72), width=0.22, height=0.2)
        window(house, (0.3, 0.505, 0.72), width=0.22, height=0.2)
        window(house, (0.605, 0.0, 0.72), rot=-90, width=0.22, height=0.2)
        chimney(house, (0.3, -0.2, 1.2), 0.5, radius=0.08, mat="brick", cap="stone")
    fence(root, (-0.92, 0.9), (0.92, 0.9), posts=5, height=0.22)
    fence(root, (0.92, 0.9), (0.92, 0.2), posts=3, height=0.22)
    barrel(root, (0.7, -0.75, 0), radius=0.1, height=0.26)
    return root


def hall(parent):
    """3x3. The village schoolhouse with a bell cupola."""
    root = group(parent, (0, 0, 0))
    house = gable_house(root, (2.2, 1.5), (0, -0.45), "plaster", ("roof_red", "shingles"), 0.95, 0.66, base="stone")
    door(house, (0, 0.755, 0.12), width=0.4, height=0.62, mat="enamel", frame="paper")
    for x in (-0.72, 0.72):
        window(house, (x, 0.755, 0.42), width=0.3, height=0.4)
    for y in (-0.4, 0.4):
        window(house, (1.105, y, 0.42), rot=-90, width=0.3, height=0.4)
    cupola = group(house, (0, 0, 1.6))
    box(cupola, (0.42, 0.42, 0.3), (0, 0, 0), "plaster", bevel=0.012)
    _posts(cupola, (-0.17, 0.17), (-0.17, 0.17), 0.28, mat="paper", size=0.05)
    for child in cupola.children[1:]:
        child.location.z = 0.3
    sphere(cupola, 0.08, (0, 0, 0.32), "brass", segments=8, rings=6)
    prism(cupola, (0.6, 0.6, 0.36), (0, 0, 0.58), ("roof_red", "shingles"), ridge=0.0, bevel=0.01)
    box(root, (1.0, 0.4, 0.1), (0, 0.55, 0), "stone", bevel=0.015)
    fence(root, (-1.4, 1.35), (-0.4, 1.35), posts=4, height=0.24, mat="paper")
    fence(root, (0.4, 1.35), (1.4, 1.35), posts=4, height=0.24, mat="paper")
    lamp_post(root, (-1.1, 0.9), height=0.8)
    return root


def well(parent):
    root = group(parent, (0, 0, 0))
    cyl(root, 0.26, 0.26, (0, 0, 0), ("stone", "blocks"), segments=12)
    cyl(root, 0.2, 0.01, (0, 0, 0.255), "river", segments=12)
    _posts(root, (-0.24, 0.24), (0,), 0.7, size=0.05)
    roof(root, (0.6, 0.4), (0, 0, 0.68), ("roof_red", "shingles"), 0.16, overhang=0.06)
    return root


def site(parent, size=3):
    """A construction site: a timber skeleton, a ladder and a stack under canvas."""
    root = group(parent, (0, 0, 0))
    half = size / 2 - 0.3
    back = -half
    front = half - 0.9
    xs = (-half, 0.0, half) if size == 3 else (-half, half)
    _posts(root, xs, (back, front), 0.95, mat="timber_pale", size=0.08)
    for y in (back, front):
        box(root, (half * 2 + 0.1, 0.08, 0.08), (0, y, 0.93), "timber_pale", bevel=0.01)
    for x in xs:
        box(root, (0.08, front - back, 0.08), (x, (back + front) / 2, 0.93), "timber_pale", bevel=0.01)
    for x in (xs[0], xs[-1]):
        brace = box(root, (0.06, 0.06, 1.1), (x, back, 0.0), "timber_light", bevel=0.008)
        brace.rotation_euler[0] = math.radians(-38)
    for side in (-1, 1):
        rafter = box(root, (0.07, (front - back) / 2 + 0.25, 0.07), (0, (back + front) / 2 + side * (front - back) / 4, 1.12),
                     "timber_pale", bevel=0.008)
        rafter.rotation_euler[0] = math.radians(side * -28)
    # Ladder and a canvas covered stack in the yard.
    ladder = group(root, (half * 0.5, front + 0.05, 0))
    for side in (-1, 1):
        rail = box(ladder, (0.035, 0.035, 1.05), (side * 0.11, 0, 0), "timber", bevel=0.006)
    for i in range(5):
        box(ladder, (0.22, 0.03, 0.03), (0, 0, 0.15 + i * 0.19), "timber", bevel=0.005)
    ladder.rotation_euler = (math.radians(-16), 0, 0)
    box(root, (0.7, 0.45, 0.24), (-half * 0.5, half - 0.35, 0), "canvas", bevel=0.05)
    sawhorse(root, (half * 0.45, half - 0.3), width=0.5, height=0.28)
    return root


def stakes(parent):
    """Survey stakes with flags."""
    root = group(parent, (0, 0, 0))
    for i, (x, y) in enumerate([(-0.3, -0.25), (0.3, -0.1), (0.0, 0.3)]):
        cyl(root, 0.02, 0.5, (x, y, 0), "timber_light", segments=6)
        box(root, (0.16, 0.012, 0.1), (x + 0.08, y, 0.38), ["loco_red", "brass", "loco_red"][i], bevel=0.0)
    return root


def campfire(parent):
    """Where idle workers gather: a ring of stones, a kettle and two log benches."""
    root = group(parent, (0, 0, 0))
    for i in range(7):
        angle = i * 0.9
        sphere(root, 0.06, (math.cos(angle) * 0.18, math.sin(angle) * 0.18, -0.03), "stone", squash=0.7, segments=6, rings=4)
    for i in range(3):
        stick = log(root, 0.03, 0.3, (0, 0, 0.01), rot=i * 60)
    sphere(root, 0.07, (0, 0, 0.05), ("brass", "plain", 3.0), squash=1.3, segments=7, rings=5)
    log(root, 0.09, 0.7, (-0.1, 0.55, 0), rot=10)
    log(root, 0.09, 0.7, (0.55, -0.05, 0), rot=95)
    return root


def bridge(parent, stage=0, part="all"):
    """The railway bridge along local x, seven tiles long, with the deck at ground level.

    The river surface lies 0.35 below the ground. Stages: 0 survey, 1 footings, 2 piers,
    3 trusses, 4 deck and track. `part` is "back", "front+" or "front-" so the game can
    draw the truss nearest the camera over a passing train.
    """
    root = group(parent, (0, 0, 0))
    water = -0.35
    length = 7.0
    piers = (-1.2, 1.2)
    deck_base = 0.015
    # Match the sleepers and railheads of track() where the span meets the banks.
    sleeper_base = 0.055
    rail_base = 0.1
    back = part in ("all", "back")
    if stage == 0:
        if back:
            for x in (-3.3, 3.3):
                for y in (-0.45, 0.45):
                    cyl(root, 0.025, 0.55, (x, y, 0), "timber_light", segments=6)
                    box(root, (0.18, 0.012, 0.11), (x + 0.09, y, 0.42), "loco_red", bevel=0.0)
        return root
    if back:
        abutment_top = deck_base if stage >= 3 else water + 0.42
        for x in (-3.15, 3.15):
            box(root, (0.7, 1.3, abutment_top - water), (x, 0, water), ("stone", "blocks"), bevel=0.02)
        for x in piers:
            box(root, (0.8, 1.2, 0.16), (x, 0, water), ("stone_dark", "blocks"), bevel=0.02)
            if stage >= 2:
                pier_base = water + 0.14
                pier_height = deck_base - pier_base if stage >= 3 else 0.3
                box(root, (0.56, 1.0, pier_height), (x, 0, pier_base), ("stone", "blocks"), bevel=0.02)
                prism(root, (0.56, 0.36, pier_height), (x, -0.62, pier_base), "stone", rot=90, bevel=0.01, ridge=0.2)
            else:
                # Cofferdam piling around the fresh footing.
                for i in range(6):
                    cyl(root, 0.035, 0.34, (x - 0.38 + i * 0.15, 0.66, water), "bark", segments=6)
        if stage == 1:
            for x in (-3.3, 3.3):
                cyl(root, 0.025, 0.55, (x, 0.6, 0), "timber_light", segments=6)
                box(root, (0.18, 0.012, 0.11), (x + 0.09, 0.6, 0.42), "brass", bevel=0.0)
        if stage == 2:
            # Scaffold poles on the piers.
            for x in piers:
                _posts(root, (x - 0.32, x + 0.32), (-0.55, 0.55), 0.7, mat="timber_pale", size=0.05)
        if stage >= 3:
            for y in (-0.36, 0.36):
                box(root, (length - 0.5, 0.12, 0.14), (0, y, deck_base - 0.14), "timber_dark", bevel=0.012)
            for i in range(15):
                x = -length / 2 + 0.25 + i * (length - 0.5) / 14
                box(root, (0.1, 1.0, 0.08), (x, 0, 0.05 - 0.08), "timber", bevel=0.01)
        if stage >= 4:
            box(root, (length, 0.82, sleeper_base - deck_base), (0, 0, deck_base), ("timber_gray", "planks_x"), bevel=0.0)
            for i in range(21):
                x = -length / 2 + (i + 0.5) * length / 21
                box(root, (0.13, 0.7, 0.05), (x, 0, sleeper_base), "bark_dark", bevel=0.008)
            for side in (-1, 1):
                box(root, (length, 0.045, 0.05), (0, side * 0.3, rail_base), "steel", bevel=0.0)
    if stage >= 3:
        for side, name in ((-1, "front-"), (1, "front+")):
            if part not in ("all", name):
                continue
            y = side * 0.6
            height = 0.95
            box(root, (length - 0.3, 0.1, 0.1), (0, y, 0.05), "timber_dark", bevel=0.012)
            box(root, (length - 1.3, 0.1, 0.1), (0, y, height), "timber_dark", bevel=0.012)
            panels = 6
            step = (length - 0.3) / panels
            for i in range(panels + 1):
                x = -(length - 0.3) / 2 + i * step
                if 0 < i < panels:
                    box(root, (0.08, 0.08, height - 0.1), (x, y, 0.1), "timber", bevel=0.01)
            for i in range(panels):
                x0 = -(length - 0.3) / 2 + i * step
                lean = 1 if i < panels / 2 else -1
                if i in (0, panels - 1):
                    lean = 1 if i == 0 else -1
                brace = box(root, (0.08, 0.07, math.hypot(step, height - 0.1)), (x0 + (0 if lean > 0 else step), y, 0.1),
                            "timber_light", bevel=0.01)
                brace.rotation_euler[1] = math.radians(lean * math.degrees(math.atan2(step, height - 0.1)))
            if stage >= 4:
                for x in (-length / 2 + 0.3, length / 2 - 0.3):
                    cyl(root, 0.02, 0.5, (x, y, 0.1), "paper", segments=6)
                    box(root, (0.2, 0.012, 0.12), (x + 0.1, y, 0.46), "loco_red", bevel=0.0)
    return root
