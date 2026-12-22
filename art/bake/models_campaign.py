"""The railway's workshops, produce and public works, in the starter's tile coordinates."""

import math

from lib import (
    barrel,
    board_stack,
    box,
    chimney,
    crate,
    cyl,
    door,
    fence,
    gable_house,
    group,
    lamp_post,
    log_pile,
    prism,
    roof,
    sphere,
    window,
)
from models_people import locomotive, wagon


def beam(parent, start, end, width, mat):
    """A square timber or tie running between two points."""
    from mathutils import Vector

    delta = Vector((end[0] - start[0], start[1] - end[1], end[2] - start[2]))
    obj = box(parent, (width, width, delta.length), start, mat, bevel=width * 0.13)
    obj.rotation_euler = delta.to_track_quat("Z", "Y").to_euler()
    return obj


def wheel(parent, x, y, z, radius, mat="red", spokes=6):
    """A wheel on a transverse shaft with a recessed web and painted spokes."""
    cyl(parent, radius, 0.09, (x, y, z), mat, segments=18, tilt=(90, 0))
    cyl(parent, radius * 0.78, 0.015, (x, y + 0.09, z), "soot", segments=18, tilt=(90, 0))
    for i in range(spokes):
        a = math.tau * i / spokes
        beam(
            parent,
            (x, y + 0.113, z),
            (x + math.sin(a) * radius * 0.82, y + 0.113, z + math.cos(a) * radius * 0.82),
            radius * 0.13,
            mat,
        )
    cyl(parent, radius * 0.21, 0.16, (x, y, z), "steel", segments=8, tilt=(90, 0))


def hall(
    parent,
    pos=(0, -0.63),
    width=2.4,
    depth=1.22,
    h=0.95,
    wall=("brick", "brick"),
    top="roof_slate",
    rise=0.36,
):
    """Daylit working hall, with a delivery door at the yard and windows on all four elevations."""
    shed = gable_house(
        parent, (width, depth), pos, wall, (top, "shingles"), h, rise, base="stone_dark", overhang=0.10
    )
    door(
        shed,
        (-width * 0.24, depth / 2, 0.12),
        width=min(0.55, width * 0.37),
        height=h * 0.77,
        mat="enamel",
        frame="stone_light",
    )
    for side in (-1, 1):
        window(
            shed,
            (side * width / 2, 0, h * 0.50),
            rot=side * -90,
            width=depth * 0.57,
            height=h * 0.34,
            lit=False,
            frame="muted",
        )
    window(
        shed,
        (width * 0.23, depth / 2, h * 0.50),
        width=width * 0.28,
        height=h * 0.36,
        lit=False,
        frame="muted",
    )
    window(
        shed,
        (0, -depth / 2, h * 0.50),
        rot=180,
        width=width * 0.45,
        height=h * 0.36,
        lit=False,
        frame="muted",
    )
    return shed


def motor(parent, x, y, size=1):
    g = group(parent, (x, y, 0.01))
    g.scale = (size,) * 3
    box(g, (0.68, 0.47, 0.14), (0, 0, 0), "stone")
    cyl(g, 0.19, 0.45, (-0.24, 0, 0.34), "green", tilt=(0, 90))
    for dx in (-0.20, -0.12, -0.04, 0.04, 0.12):
        cyl(g, 0.205, 0.035, (dx, 0, 0.34), "spruce_dark", tilt=(0, 90))
    wheel(g, 0.25, 0.12, 0.32, 0.17, "iron_light")
    return g


def gantry(parent, x, y, width, h, mat="iron_light"):
    for dx in (-width / 2, width / 2):
        box(parent, (0.12, 0.20, h), (x + dx, y, 0), mat)
        box(parent, (0.28, 0.30, 0.10), (x + dx, y, 0), "stone_dark")
    box(parent, (width + 0.18, 0.18, 0.13), (x, y, h), mat)
    box(parent, (0.26, 0.22, 0.18), (x - 0.1, y, h - 0.17), "brass")
    cyl(parent, 0.014, 0.38, (x - 0.1, y, h - 0.55), "soot", segments=6)


def mine(root, t):
    hall(root, (-0.76, -0.56), 0.90, 0.85, 0.55, ("bark", "planks_h"), "roof_moss", 0.26)
    # Trestle headframe, cross-braces and orange winding sheaves.
    for x in (0.16, 1.02):
        for y in (-1.10, -0.26):
            beam(
                root,
                (x, y, 0),
                (0.59 + (x - 0.59) * 0.65, -0.68 + (y + 0.68) * 0.72, 1.82),
                0.12,
                "timber_gray",
            )
        beam(root, (x, -1.08, 0.22), (0.59 + (x - 0.59) * 0.7, -0.35, 1.48), 0.08, "timber_light")
    box(root, (0.97, 0.96, 0.10), (0.59, -0.68, 1.79), "timber_dark")
    for x in (0.36, 0.78):
        wheel(root, x, -0.51, 1.99, 0.22, "roof_red")
    roof(root, (1.03, 0.91), (0.59, -0.69, 2.23), "roof_tar", 0.19, overhang=0.02)
    for x in (0.35, 0.83):
        box(root, (0.047, 1.4, 0.035), (x, 0.23, 0.01), "steel")
    box(root, (0.58, 0.47, 0.35), (0.60, 0.42, 0.10), "iron_light", bevel=0.05)
    if t >= 2:
        gantry(root, -0.74, 0.08, 0.64, 0.88, "timber_dark")
    if t >= 3:
        motor(root, -0.63, 0.18, 1.0)


def kiln(root, t):
    # Twin beehive kilns, clay chambers and open stoking mouths.
    for i, (x, y, r) in enumerate([(-0.59, -0.40, 0.64), (0.72, -0.63, 0.46)]):
        cyl(root, r, 0.53, (x, y, 0), ("brick", "brick"), segments=18)
        cyl(root, r, 0.49, (x, y, 0.53), ("brick", "brick"), top=r * 0.36, segments=18)
        chimney(root, (x, y, 1.0), 0.34 if i == 0 else 0.19, radius=r * 0.17)
        box(root, (0.36, 0.09, 0.29), (x, y + r - 0.04, 0.02), "soot", bevel=0.07)
        box(root, (0.24, 0.05, 0.10), (x, y + r + 0.02, 0.02), "roof_red")
    log_pile(root, (-0.77, 0.58, 0), rows=(3, 2), length=0.70, radius=0.07)
    if t >= 2:
        roof(root, (0.94, 0.68), (-0.77, 0.55, 0.63), "roof_tar", 0.20, overhang=0.02)
    if t >= 3:
        chimney(root, (1.15, -0.96, 0), 1.85, 0.16, mat="brick", cap="stone_dark")


def furnace(root, t):
    hall(root, (-0.65, -0.66), 1.08, 1.12, 0.77, ("brick", "brick"), "roof_tar", 0.29)
    x, y = 0.66, -0.49
    cyl(root, 0.52, 0.34, (x, y, 0), "stone_dark", segments=12)
    cyl(root, 0.46, 0.87, (x, y, 0.29), ("brick", "brick"), top=0.53)
    cyl(root, 0.53, 0.54, (x, y, 1.16), "iron_light", top=0.29)
    cyl(root, 0.29, 0.36, (x, y, 1.70), "iron", top=0.22)
    for z, r in ((0.44, 0.48), (0.96, 0.52), (1.40, 0.44), (1.81, 0.29)):
        cyl(root, r + 0.025, 0.054, (x, y, z), "soot")
    box(root, (0.31, 0.07, 0.36), (x, y + 0.45, 0.15), "soot", bevel=0.08)
    box(root, (0.20, 0.07, 0.19), (x, y + 0.49, 0.17), "roof_red")
    for side in (-1, 1):
        box(root, (0.055, 0.80, 0.065), (x + side * 0.14, 0.34, 0.04), "iron")
    if t >= 2:
        chimney(root, (-1.05, -1.02, 0.65), 1.25, 0.14, mat="brick")
    if t >= 3:
        cyl(root, 0.24, 1.4, (-0.31, 0.25, 0.04), "iron_light", top=0.21)


def forge(root, t):
    hall(root, (-0.20, -0.69), 2.11, 1.17, 0.83, ("stone", "blocks"), "roof_red")
    chimney(root, (0.51, -0.76, 0.92), 1.15, 0.17, mat="brick", cap="stone_light")
    # Prominent hand forge and dressed anvil in the working yard.
    box(root, (0.88, 0.53, 0.43), (0.63, 0.14, 0.02), ("brick", "brick"))
    box(root, (0.64, 0.38, 0.07), (0.63, 0.14, 0.45), "soot")
    box(root, (0.33, 0.22, 0.045), (0.62, 0.14, 0.52), "roof_red")
    cyl(root, 0.19, 0.32, (-0.64, 0.32, 0), "bark")
    box(root, (0.53, 0.20, 0.14), (-0.64, 0.32, 0.34), "steel")
    if t >= 2:
        gantry(root, -0.60, 0.26, 0.75, 1.22, "spruce_dark")
        box(root, (0.26, 0.30, 0.33), (-0.62, 0.25, 0.72), "iron")
    if t >= 3:
        motor(root, 0.94, 0.69, 0.88)


def rolling_mill(root, t):
    hall(root, (0, -0.67), 2.52, 1.11, 0.93, ("brick", "brick"), "roof_slate", 0.29)
    for x in (-0.88, 0.88):
        box(root, (0.20, 0.62, 0.63), (x, 0.32, 0), "enamel")
    for z in (0.32, 0.62):
        cyl(root, 0.14, 1.73, (-0.87, 0.30, z), "steel", tilt=(0, 90))
    for y in (0.12, 0.40, 0.68):
        box(root, (2.16, 0.09, 0.10), (0, y, 0.11), "iron_light")
    wheel(root, 1.00, 0.34, 0.59, 0.31, "roof_red")
    if t >= 2:
        motor(root, -0.87, 0.72, 0.95)
    if t >= 3:
        box(root, (1.42, 0.4, 0.22), (0, -0.66, 1.3), "glass_dark")
        roof(root, (1.5, 0.45), (0, -0.66, 1.53), "roof_tar", 0.12, overhang=0.03)


def drawing_office(root, t):
    shed = hall(root, (-0.24, -0.52), 1.80, 1.05, 0.89, "plaster", "loco_green", 0.58)
    # North-light dormer, survey table and brass transit on its tripod.
    box(shed, (0.92, 0.52, 0.26), (0, -0.07, 1.33), "glass_dark")
    roof(shed, (0.99, 0.55), (0, -0.07, 1.59), "roof_moss", 0.16, overhang=0.02)
    box(root, (0.78, 0.40, 0.06), (-0.47, 0.41, 0.40), "timber_gray")
    for x in (-0.77, -0.17):
        box(root, (0.07, 0.27, 0.42), (x, 0.42, 0), "timber_dark")
    box(root, (0.55, 0.31, 0.012), (-0.48, 0.4, 0.465), "paper", rot=5)
    for x, y in ((0.66, 0.43), (1.03, 0.49), (0.83, 0.13)):
        beam(root, (x, y, 0), (0.83, 0.34, 0.63), 0.045, "brass")
    cyl(root, 0.07, 0.21, (0.83, 0.34, 0.63), "brass", top=0.10)


def recycling_plant(root, t):
    # A square firebox under an iron charging hopper, with one tall banded stack.
    box(root, (1.30, 1.08, 0.74), (0.52, -0.62, 0), ("brick", "brick"))
    box(root, (1.42, 1.20, 0.09), (0.52, -0.62, 0.74), "stone_dark")
    cyl(root, 0.27, 0.46, (0.22, -0.56, 0.83), "iron_light", top=0.56, segments=4, rot=45, smooth=False)
    cyl(root, 0.50, 0.012, (0.22, -0.56, 1.285), "soot", segments=4, rot=45, smooth=False)
    box(root, (0.42, 0.42, 1.42), (0.92, -0.84, 0.83), ("brick", "brick"))
    for z in (1.16, 1.68):
        box(root, (0.46, 0.46, 0.05), (0.92, -0.84, z), "iron")
    box(root, (0.54, 0.54, 0.10), (0.92, -0.84, 2.25), "stone_light")
    box(root, (0.30, 0.30, 0.012), (0.92, -0.84, 2.35), "soot")
    # The stoking mouth glows over a tray of raked ash.
    box(root, (0.52, 0.09, 0.42), (0.50, -0.07, 0.10), "iron", bevel=0.05)
    box(root, (0.38, 0.09, 0.28), (0.50, -0.045, 0.16), "soot", bevel=0.05)
    box(root, (0.30, 0.09, 0.12), (0.50, -0.03, 0.17), ("mustard", "plain", 1.4), bevel=0.03)
    box(root, (0.66, 0.40, 0.07), (0.50, 0.24, 0), "iron_light")
    sphere(root, 0.24, (0.50, 0.24, 0.04), "stone_light", squash=0.42, segments=12, rings=6)
    # Open sorting shed, with a bay each for timber, castings and barrels.
    for x in (-1.24, -0.32):
        for y in (-1.10, 0.10):
            box(root, (0.09, 0.09, 0.92), (x, y, 0), "timber_dark")
    roof(root, (1.02, 1.28), (-0.78, -0.50, 0.92), ("roof_moss", "shingles"), 0.24, rot=90, overhang=0.09)
    box(root, (1.02, 0.07, 0.62), (-0.78, -1.10, 0), ("timber_gray", "planks_h"))
    for y in (-0.70, -0.30):
        box(root, (0.88, 0.05, 0.34), (-0.80, y, 0), ("timber_gray", "planks_h"))
    board_stack(root, (-0.80, -0.90, 0), count=2, layers=4, length=0.76, mat="timber_pale")
    wheel(root, -0.98, -0.54, 0.22, 0.20, "roof_red")
    box(root, (0.26, 0.20, 0.17), (-0.60, -0.50, 0), "iron_light", rot=18)
    barrel(root, (-1.00, -0.08, 0), 0.14, 0.34)
    crate(root, (-0.62, -0.06, 0), 0.27, rot=12)


def build_facility(parent, kind, tier):
    root = group(parent)
    globals()[kind](root, tier)
    return root


FACILITIES = (
    "mine",
    "kiln",
    "furnace",
    "forge",
    "rolling_mill",
    "farm",
    "orchard",
    "flour_mill",
    "bakery",
    "press",
    "weaving_shed",
    "glassworks",
    "wireworks",
    "machine_shop",
    "electrical_works",
    "boiler_shop",
    "engine_works",
    "drawing_office",
    "recycling_plant",
)
# These have a single tier and never change shape.
SINGLE_TIER = ("drawing_office", "recycling_plant")


def add_assets(add, quarter, eight):
    for i in range(1, 5):
        for region, builder in (("siding", siding), ("market", market), ("power", power_station)):
            add(f"region_{region}_{i}", lambda r, b=builder, s=i: b(r, s), quarter, (520, 480, 312))
        add(f"valley_engine_{i}", lambda r, s=i: valley_engine(r, s), quarter, (384, 284, 196))
    add("region_market_cider", lambda r: market(r, 2, True), quarter, (520, 480, 312))
    add("region_power_lighting", lambda r: power_station(r, 3, True), quarter, (520, 480, 312))
    add("region_power_5", lambda r: power_station(r, 5), quarter, (520, 480, 312))
    add("mail_van", mail_van, quarter, (312, 260, 175))
    add("mineral_hopper", mineral_hopper, quarter, (312, 260, 175))
    add("branch_engine", branch_engine, quarter, (280, 240, 162))
    add("branch_hopper", hopper, quarter, (320, 256, 164))
    add("erection_bed", erection_bed, quarter, (360, 224, 152))
    add("engine_frames", lambda r: erection_bed(r, True), quarter, (360, 224, 152))
    add("motor_retrofit", motor_retrofit, quarter, (182, 160, 105))
    add("grid_lamp", grid_lamp, quarter, (160, 212, 164))
    import models_freight as freight

    for item in freight.ITEMS:
        for level in (1, 2, 3):
            add(
                f"pile_{item}_{level}",
                lambda r, it=item, lv=level: freight.pile(r, it, lv),
                quarter,
                (188, 152, 98),
            )
        add(
            f"carry_{item}",
            lambda r, it=item: freight.pile(r, it, 1),
            quarter,
            (108, 104, 66),
            catcher=False,
            scale=0.72,
        )
        add(
            f"carry_diagonal_{item}",
            lambda r, it=item: freight.pile(r, it, 1),
            eight[1::2],
            (108, 104, 66),
            catcher=False,
            scale=0.72,
        )
        add(
            f"icon_{item}",
            lambda r, it=item: freight.pile(r, it, 1),
            [0],
            (148, 144, 92),
            catcher=False,
            zoom=1.9,
        )
    for kind in FACILITIES:
        for tier in range(1, 2 if kind in SINGLE_TIER else 4):
            add(
                f"{kind}_t{tier}", lambda r, k=kind, t=tier: build_facility(r, k, t), quarter, (520, 480, 312)
            )


def farm(root, t):
    hall(root, (-0.71, -0.78), 1.06, 0.89, 0.64, ("roof_red", "planks_v"), "roof_tar", 0.54)
    box(root, (1.39, 2.5, 0.05), (0.54, -0.04, 0), "dirt")
    # The drilled field has rows with individual, heavy golden ears.
    for i in range(5):
        for j in range(6):
            x, y = 0.02 + i * 0.25, -0.98 + j * 0.36 + 0.04 * (i % 2)
            cyl(root, 0.035, 0.34, (x, y, 0.05), "mustard", top=0.02, segments=5)
            for dx in (-0.047, 0.047):
                ear = sphere(root, 0.057, (x + dx, y, 0.23), "brass", squash=2.1, segments=7, rings=4)
                ear.rotation_euler.y = dx * 6
    if t >= 2:
        cyl(root, 0.29, 1.13, (-0.96, 0.36, 0), "timber_light")
        cyl(root, 0.36, 0.23, (-0.96, 0.36, 1.13), "roof_red", top=0.04)
    if t >= 3:
        cyl(root, 0.29, 1.28, (-0.44, 0.48, 0), "steel")
        cyl(root, 0.33, 0.22, (-0.44, 0.48, 1.28), "roof_tar", top=0.04)


def orchard(root, t):
    for i, (x, y) in enumerate([(-0.83, -0.83), (0.02, -0.81), (0.85, -0.65), (-0.65, 0.04), (0.51, 0.18)]):
        h = 0.39 + 0.06 * (i % 2)
        cyl(root, 0.068, h + 0.10, (x, y, 0), "bark_dark", top=0.043, segments=7)
        for j, (dx, dy, dz) in enumerate([(-0.14, 0.04, 0), (0.11, -0.11, 0.04), (0.09, 0.13, 0.09)]):
            sphere(
                root,
                0.27,
                (x + dx, y + dy, h + dz),
                ["leaf_dark", "leaf", "leaf_light"][j],
                segments=9,
                rings=5,
            )
        for a in range(6):
            k = math.tau * a / 6 + i
            sphere(
                root,
                0.078,
                (x + 0.34 * math.sin(k), y + 0.34 * math.cos(k), h + 0.22 + (a % 2) * 0.14),
                "red",
                segments=8,
                rings=5,
            )
    fence(root, (-1.26, -1.26), (1.25, -1.26), posts=6, height=0.27)
    crate(root, (-0.91, 0.63, 0), size=0.34)
    if t >= 2:
        for x in (0.47, 1.16):
            box(root, (0.06, 0.07, 0.60), (x, 0.77, 0), "timber")
        roof(root, (0.89, 0.52), (0.82, 0.76, 0.59), "roof_moss", 0.18, overhang=0.04)
    if t >= 3:
        box(root, (0.77, 0.46, 0.22), (0.83, 0.76, 0.19), "enamel")
        wheel(root, 0.85, 0.76, 0.42, 0.15, "roof_red")


def flour_mill(root, t):
    hall(root, (-0.32, -0.65), 1.99, 1.16, 1.72, "plaster", "roof_red", 0.48)
    # Grain elevator with a trunk up one side and a copper weather cap.
    for i, x in enumerate((0.96, -1.05)):
        cyl(root, 0.28, 1.42 + i * 0.26, (x, -0.38, 0), "timber_light", segments=16)
        cyl(root, 0.32, 0.22, (x, -0.38, 1.42 + i * 0.26), "roof_moss", top=0.025)
    for x in (-0.88, -0.35, 0.19):
        window(root, (x, -0.06, 1.1), width=0.25, height=0.33, lit=False, frame="roof_red")
    wheel(root, 0.12, 0.34, 0.44, 0.40, "timber_dark", 8)
    if t >= 2:
        barrel(root, (-0.92, 0.43, 0), 0.19, 0.45)
    if t >= 3:
        motor(root, 0.82, 0.46, 0.92)


def bakery(root, t):
    hall(root, (-0.31, -0.70), 1.83, 1.05, 0.87, "plaster", "roof_red", 0.46)
    for i, (x, y) in enumerate([(-0.52, 0.15), (0.51, 0.01)]):
        box(root, (0.78, 0.69, 0.45), (x, y, 0), ("brick", "brick"))
        sphere(root, 0.40, (x, y, 0.31), "roof_red", squash=0.80, segments=16)
        box(root, (0.36, 0.08, 0.28), (x, y + 0.35, 0.17), "soot", bevel=0.10)
    chimney(root, (0.59, -0.50, 0.7), 0.99, 0.12, mat="brick")
    if t >= 2:
        roof(root, (0.91, 0.68), (-0.48, 0.50, 0.86), "roof_moss", 0.20, overhang=0.02)
    if t >= 3:
        chimney(root, (-0.91, -0.93, 0.75), 1.38, 0.10, mat="stone")


def press(root, t):
    hall(root, (0, -0.70), 2.36, 1.03, 0.75, ("timber_light", "planks_h"), "roof_moss", 0.46)
    box(root, (0.93, 0.65, 0.10), (-0.39, 0.24, 0), "stone")
    cyl(root, 0.33, 0.45, (-0.39, 0.24, 0.10), ("timber", "planks_v"))
    for z in (0.22, 0.47):
        cyl(root, 0.341, 0.045, (-0.39, 0.24, z), "iron")
    gantry(root, -0.39, 0.24, 0.78, 1.16, "timber_dark")
    cyl(root, 0.052, 0.51, (-0.39, 0.24, 0.55), "steel")
    box(root, (0.66, 0.045, 0.05), (-0.39, 0.24, 0.90), "timber_pale", rot=15)
    barrel(root, (0.70, 0.19, 0), 0.24, 0.54)
    if t >= 2:
        barrel(root, (1.13, -0.05, 0), 0.18, 0.43)
    if t >= 3:
        motor(root, -1.04, 0.31, 0.92)


def weaving_shed(root, t):
    hall(root, (0, -0.58), 2.27, 1.27, 0.96, ("timber", "planks_h"), "roof_slate", 0.27)
    loom = group(root, (-0.12, 0.39, 0))
    for x in (-0.56, 0.56):
        box(loom, (0.10, 0.53, 0.89), (x, 0, 0), "timber_dark")
    for z in (0.28, 0.83):
        cyl(loom, 0.062, 1.16, (-0.58, 0.07, z), "timber_pale", tilt=(0, 90))
    for j in range(10):
        beam(
            loom,
            (-0.51 + j * 0.115, 0.09, 0.80),
            (-0.51 + j * 0.115, 0.20, 0.31),
            0.038,
            "paper" if j % 3 else "blue",
        )
    for i in range(t):
        cyl(
            root,
            0.11,
            0.36 + (0.1 * i),
            (0.81, -0.02 + 0.29 * i, 0),
            ["canvas", "river", "brick"][i],
            top=0.12,
        )


def glassworks(root, t):
    hall(root, (-0.58, -0.62), 1.32, 1.17, 0.86, ("brick", "brick"), "roof_slate", 0.36)
    # Tapering glass cone and the gatherer's port at its foot.
    cyl(root, 0.57, 1.51, (0.72, -0.43, 0), ("brick", "brick"), top=0.26, segments=20)
    cyl(root, 0.26, 0.18, (0.72, -0.43, 1.51), "stone_dark", top=0.21)
    cyl(root, 0.14, 0.025, (0.72, -0.43, 1.69), "soot")
    box(root, (0.29, 0.13, 0.31), (0.72, 0.04, 0.09), "soot", bevel=0.07)
    for j in range(2 + t):
        box(root, (0.58, 0.05, 0.59), (-0.62, 0.18 + j * 0.10, 0.07), "#8EB4AD", tilt=(-9, 0), bevel=0.012)
    if t >= 2:
        chimney(root, (-0.96, -0.57, 0.81), 0.87, 0.10)
    if t >= 3:
        chimney(root, (-0.61, -0.57, 0.92), 1.08, 0.13, mat="brick")


def spool(parent, x, y, z, radius=0.24, mat="#B96F4B"):
    cyl(parent, radius * 0.72, 0.3, (x, y, z + 0.04), mat, segments=18)
    for h in (z, z + 0.32):
        cyl(parent, radius, 0.045, (x, y, h), "timber_pale", segments=16)
        cyl(parent, radius * 0.19, 0.05, (x, y, h + 0.003), "iron", segments=8)
    for k in range(4):
        cyl(parent, radius * 0.77, 0.034, (x, y, z + 0.07 + k * 0.063), mat, segments=18)


def wireworks(root, t):
    hall(root, (0, -0.72), 2.5, 0.97, 0.81, ("roof_red", "brick"), "roof_tar", 0.31)
    for i, x in enumerate((-0.87, -0.24, 0.40, 0.97)):
        spool(root, x, 0.22, 0.02, 0.25 - 0.02 * (i % 2))
    for x in (-0.58, 0.04, 0.68):
        box(root, (0.13, 0.34, 0.37), (x, 0.22, 0), "enamel")
        box(root, (0.36, 0.027, 0.027), (x, 0.22, 0.26), "#BC7452")
    if t >= 2:
        motor(root, -0.88, 0.73, 0.86)
    if t >= 3:
        gantry(root, 0.60, 0.34, 0.89, 1.03, "iron_light")


def machine_shop(root, t):
    hall(root, (0, -0.64), 2.40, 1.15, 1.0, ("stone", "blocks"), "roof_moss", 0.33)
    for x in (-0.75, 0.48):
        box(root, (0.28, 0.48, 0.42), (x, 0.29, 0), "spruce_dark")
    box(root, (1.7, 0.42, 0.13), (-0.12, 0.29, 0.40), "steel")
    box(root, (0.38, 0.51, 0.41), (-0.75, 0.29, 0.49), "green")
    cyl(root, 0.155, 0.75, (-0.53, 0.29, 0.64), "steel", tilt=(0, 90))
    wheel(root, 0.34, 0.39, 0.60, 0.20, "roof_red")
    if t >= 2:
        motor(root, 0.95, 0.24)
    if t >= 3:
        box(root, (1.71, 0.40, 0.28), (0, -0.65, 1.34), "glass_dark")
        roof(root, (1.73, 0.44), (0, -0.65, 1.63), "roof_moss", 0.14, overhang=0.03)


def insulator(parent, x, y, z, scale=1):
    cyl(parent, scale * 0.056, scale * 0.33, (x, y, z), "iron", segments=8)
    for j in range(3):
        cyl(
            parent,
            scale * 0.122,
            scale * 0.075,
            (x, y, z + scale * (0.045 + j * 0.083)),
            "paper",
            top=scale * 0.07,
            segments=12,
        )


def electrical_works(root, t):
    hall(root, (-0.13, -0.66), 2.32, 1.08, 1.02, "plaster", "river", 0.35)
    for i, x in enumerate((-0.70, 0.38)):
        box(root, (0.65, 0.54, 0.45), (x, 0.28, 0.10), "spruce_dark", bevel=0.05)
        for j in range(5):
            box(root, (0.05, 0.59, 0.35), (x - 0.23 + j * 0.11, 0.28, 0.15), "sage", bevel=0.008)
        for dx in (-0.17, 0.17):
            insulator(root, x + dx, 0.27, 0.56)
    if t >= 2:
        spool(root, 0.99, 0.53, 0, 0.25)
    if t >= 3:
        for x in (-1.11, 1.08):
            box(root, (0.08, 0.08, 1.27), (x, 0.57, 0), "timber_gray")
        beam(root, (-1.2, 0.57, 1.26), (1.18, 0.57, 1.26), 0.075, "enamel")
        for x in (-0.86, 0, 0.86):
            insulator(root, x, 0.57, 1.27, 0.87)


def boiler_shop(root, t):
    hall(root, (0, -0.67), 2.55, 1.11, 1.04, ("brick", "brick"), "roof_red", 0.40)
    for x in (-0.63, 0.63):
        box(root, (0.27, 0.61, 0.25), (x, 0.29, 0), "timber_dark")
    cyl(root, 0.35, 1.60, (-0.8, 0.28, 0.52), "iron_light", tilt=(0, 90), segments=20)
    for x in (-0.81, -0.32, 0.24, 0.77):
        cyl(root, 0.364, 0.042, (x, 0.28, 0.52), "iron", tilt=(0, 90), segments=20)
    cyl(root, 0.13, 0.23, (0.29, 0.28, 0.83), "brass")
    if t >= 2:
        gantry(root, -0.17, 0.28, 2.01, 1.24, "roof_red")
    if t >= 3:
        motor(root, 1.11, 0.63, 0.85)


def engine_works(root, t):
    # The repair shed sits behind a transverse erection road. The player can
    # inspect the running gear and boiler in the open beneath the travelling hoist.
    hall(root, (0, -0.86), 2.37, 0.85, 0.99, ("brick", "brick"), "roof_slate", 0.38)
    for x in (-0.91, 0, 0.91):
        window(root, (x, -0.42, 0.49), width=0.33, height=0.38, lit=False, frame="timber_gray")
    for y in (0.37, 0.96):
        box(root, (2.75, 0.045, 0.035), (0, y, 0.05), "steel")
    for i in range(8):
        box(root, (0.10, 0.84, 0.053), (-1.22 + i * 0.35, 0.66, 0), "timber_dark")
    gantry(root, 0, 0.22, 2.55, 1.64, "roof_red")
    if t >= 2:
        box(root, (1.63, 0.40, 0.22), (0, -0.86, 1.43), "glass_dark")
        roof(root, (1.68, 0.45), (0, -0.86, 1.65), "roof_tar", 0.13, overhang=0.02)
    if t >= 3:
        motor(root, 1.08, -0.06, 0.75)


def siding(parent, stage):
    g = group(parent)
    box(g, (2.81, 1.73, 0.16), (0, 0.10, 0), ("stone", "blocks"))
    box(g, (2.83, 1.77, 0.06), (0, 0.10, 0.16), "timber_gray")
    camp = group(g, (-0.73, -0.19, 0.22))
    hall(camp, (0, 0), 0.99, 0.89, 0.61, ("timber_gray", "planks_h"), "roof_red", 0.32)
    chimney(camp, (-0.25, -0.15, 0.77), 0.35, 0.076, mat="brick")
    if stage >= 2:
        for x in (0.05, 1.18):
            for y in (-0.54, 0.43):
                box(g, (0.075, 0.075, 0.90), (x, y, 0.22), "timber_dark")
        roof(g, (1.26, 1.18), (0.62, -0.06, 1.13), "roof_tar", 0.24, overhang=0.08)
    if stage >= 3:
        gantry(g, 0.64, 0.55, 0.79, 1.28, "iron_light")
        crate(g, (-0.69, 0.48, 0.22), 0.24)
    if stage >= 4:
        for x in (0.33, 0.79):
            crate(g, (x, -0.10, 0.22), 0.31)
        box(g, (0.10, 0.10, 1.74), (1.27, -0.64, 0.21), "paper")
        box(g, (0.57, 0.055, 0.11), (1.11, -0.64, 1.78), "loco_red", rot=-12)
    return g


def market(parent, stage, cider_first=False):
    g = group(parent)
    box(g, (2.75, 2.42, 0.07), (0, -0.02, 0), ("stone_light", "blocks"))
    # One permanent covered market, with the exchanges growing on either side of its forecourt.
    hall(g, (0, -0.74), 2.03, 0.72, 0.63, "plaster", "roof_red", 0.44)
    roof(g, (2.15, 0.49), (0, -0.24, 0.73), "roof_red", 0.10, overhang=0.07, trim="paper")
    for x in (-0.96, 0.96):
        box(g, (0.065, 0.065, 0.71), (x, -0.04, 0.07), "timber_dark")
    for x, color, goods in [(-0.71, "mustard", "grain"), (0.72, "roof_moss", "cider")]:
        if stage < 2 or stage == 2 and (goods == "cider") != cider_first:
            continue
        for dx in (-0.46, 0.46):
            for y in (0.32, 0.89):
                box(g, (0.05, 0.05, 0.78), (x + dx, y, 0.07), "timber")
        roof(g, (0.97, 0.69), (x, 0.60, 0.86), color, 0.21, overhang=0.045, trim="paper")
        box(g, (0.98, 0.36, 0.27), (x, 0.53, 0.07), ("timber", "planks_v"))
        if goods == "grain":
            for j in range(3):
                sphere(g, 0.13, (x - 0.27 + j * 0.25, 0.54, 0.34), "canvas", squash=1.15, segments=9, rings=6)
        else:
            for j in range(2):
                barrel(g, (x - 0.21 + j * 0.36, 0.54, 0.34), 0.14, 0.29)
    if stage >= 4:
        lamp_post(g, (1.18, -0.16), 0.99)
        for j in range(9):
            x = -1.04 + j * 0.26
            h = 1.15 - 0.16 * (1 - (x / 1.04) ** 2)
            beam(g, (x - 0.13, 0.55, h + 0.018), (x + 0.13, 0.55, h), 0.015, "timber_gray")
            box(
                g,
                (0.13, 0.015, 0.13),
                (x, 0.55, h - 0.13),
                ["clay", "paper", "brass", "river"][j % 4],
                tilt=(7, 10),
                bevel=0.005,
            )
    return g


def power_station(parent, stage, lights_first=False):
    g = group(parent)
    box(g, (2.75, 2.11, 0.18), (0, -0.08, 0), ("stone", "blocks"))
    for y in (-0.88, -0.53):
        box(g, (2.60, 0.08, 0.21), (0, y, 0.18), "stone_dark")
    if stage >= 2:
        hall(g, (-0.10, -0.44), 2.10, 0.91, 0.88, ("stone_light", "blocks"), "roof_moss", 0.35)
        for x in (-0.67, 0.09):
            box(g, (0.39, 0.82, 0.16), (x, 0.47, 0.18), "stone_dark")
            cyl(g, 0.17, 0.78, (x, 0.10, 0.54), "river", segments=14, tilt=(90, 0))
    if stage >= 4 or (stage == 3 and lights_first):
        lamp_post(g, (-1.08, 0.64, 0.18), 1.22)
    if stage >= 4 or (stage == 3 and not lights_first):
        for x in (0.61, 1.04):
            box(g, (0.28, 0.60, 0.42), (x, 0.12, 0.21), "enamel")
            insulator(g, x, 0.05, 0.63, 0.85)
            insulator(g, x, 0.26, 0.63, 0.85)
    if stage >= 5:
        for x in (-1.12, 0.97):
            box(g, (0.09, 0.09, 1.65), (x, -0.94, 0.18), "timber_gray")
        beam(g, (-1.27, -0.94, 1.80), (1.14, -0.94, 1.80), 0.09, "ink")
        for x in (-1.09, -0.37, 0.33, 0.90):
            insulator(g, x, -0.94, 1.84)
    return g


def valley_engine(parent, stage=4):
    """Valley-built 0-6-0, the same individual machine at each step of assembly."""
    g = group(parent)
    box(g, (2.39, 0.56, 0.13), (-0.02, 0, 0.31), "roof_red")
    for x in (-0.68, -0.04, 0.57):
        cyl(g, 0.054, 0.71, (x, -0.35, 0.24), "steel", tilt=(90, 0))
        for side in (-1, 1):
            wheel(g, x, side * 0.29 - 0.06, 0.26, 0.245, "roof_red", 8)
    for side in (-1, 1):
        box(g, (1.52, 0.035, 0.053), (-0.03, side * 0.386, 0.20), "steel", bevel=0.015)
    for x in (-1.23, 1.23):
        box(g, (0.075, 0.76, 0.14), (x, 0, 0.28), "loco_red")
        for side in (-1, 1):
            cyl(g, 0.068, 0.085, (x if x > 0 else x - 0.09, side * 0.28, 0.36), "soot", tilt=(0, 90))
    if stage >= 2:
        cyl(g, 0.318, 1.39, (-0.46, 0, 0.73), "#476A78", segments=22, tilt=(0, 90))
        cyl(g, 0.33, 0.28, (0.92, 0, 0.73), "ink", segments=22, tilt=(0, 90))
        for x in (-0.39, 0.02, 0.47, 0.91):
            cyl(g, 0.328, 0.044, (x, 0, 0.73), "brass", segments=22, tilt=(0, 90))
        cyl(g, 0.235, 0.035, (1.21, 0, 0.73), "iron", tilt=(0, 90), segments=18)
    if stage >= 3:
        box(g, (0.80, 0.71, 0.33), (-0.79, 0, 0.43), ("timber_light", "planks_v"))
        for x in (-1.12, -0.49):
            for side in (-1, 1):
                box(g, (0.093, 0.075, 0.55), (x, side * 0.31, 0.76), "timber_light")
        box(g, (0.91, 0.88, 0.082), (-0.81, 0, 1.28), "enamel", bevel=0.035)
        for side in (-1, 1):
            box(g, (0.87, 0.23, 0.29), (-0.02, side * 0.30, 0.45), "#476A78")
            box(g, (0.83, 0.024, 0.04), (-0.02, side * 0.425, 0.62), "brass")
    if stage >= 4:
        cyl(g, 0.098, 0.32, (0.86, 0, 1.015), "ink", top=0.146)
        cyl(g, 0.159, 0.045, (0.86, 0, 1.32), "brass")
        sphere(g, 0.163, (0.32, 0, 0.989), "#B78352", squash=0.95)
        cyl(g, 0.083, 0.12, (-0.15, 0, 1.021), "brass")
        cyl(g, 0.109, 0.14, (1.02, 0, 1.05), "brass", segments=14, tilt=(0, 90))
        cyl(g, 0.086, 0.022, (1.16, 0, 1.05), "glass", segments=14, tilt=(0, 90))
    return g


def branch_engine(parent):
    """Rust-red industrial saddle tank with a short wheelbase and a spark arrester."""
    g = group(parent)
    box(g, (1.47, 0.63, 0.12), (0, 0, 0.26), "soot")
    for x in (-0.44, 0.38):
        for side in (-1, 1):
            wheel(g, x, side * 0.28 - 0.045, 0.21, 0.19, "iron_light", 6)
    cyl(g, 0.22, 0.86, (-0.18, 0, 0.53), "iron", tilt=(0, 90))
    box(g, (0.61, 0.64, 0.33), (0.17, 0, 0.44), "brick", bevel=0.07)
    box(g, (0.51, 0.63, 0.32), (-0.51, 0, 0.39), "brick")
    for x in (-0.71, -0.32):
        for y in (-0.23, 0.23):
            box(g, (0.065, 0.065, 0.36), (x, y, 0.70), "iron")
    box(g, (0.62, 0.75, 0.06), (-0.51, 0, 1.05), "roof_tar")
    cyl(g, 0.074, 0.18, (0.49, 0, 0.72), "soot", top=0.12)
    cyl(g, 0.13, 0.14, (0.49, 0, 0.89), "iron", top=0.08)
    return g


def hopper(parent):
    g = wagon(parent, "flat")
    for y in (-0.26, 0.26):
        box(g, (1.31, 0.06, 0.35), (0, y, 0.44), ("iron_light", "planks_h"), tilt=(-math.copysign(12, y), 0))
    for x in (-0.64, 0.64):
        box(g, (0.07, 0.62, 0.34), (x, 0, 0.44), "iron_light")
    return g


def grid_lamp(parent):
    g = group(parent)
    box(g, (0.08, 0.08, 1.21), (0, 0, 0), "timber_gray")
    box(g, (0.53, 0.07, 0.065), (0.19, 0, 1.21), "ink")
    insulator(g, 0, 0, 1.25, 0.63)
    cyl(g, 0.028, 0.17, (0.36, 0, 1.07), "iron")
    cyl(g, 0.124, 0.07, (0.36, 0, 1.02), "enamel", top=0.039)
    sphere(g, 0.084, (0.36, 0, 0.899), ("glass", "plain", 1.5), segments=12)
    return g


def motor_retrofit(parent):
    g = group(parent)
    motor(g, 0, 0, 1.12)
    box(g, (0.10, 0.07, 0.39), (-0.26, -0.16, 0.13), "enamel")
    insulator(g, -0.26, -0.16, 0.52, 0.60)
    return g


def erection_bed(parent, frames=False):
    g = group(parent)
    for x in (-0.73, 0.0, 0.73):
        box(g, (0.19, 0.86, 0.11), (x, 0, 0), "timber_dark")
        for y in (-0.30, 0.30):
            box(g, (0.24, 0.17, 0.16), (x, y, 0.10), "timber_light")
    if frames:
        for y in (-0.28, 0.28):
            box(g, (2.06, 0.11, 0.15), (0, y, 0.27), "roof_red")
        for x in (-0.76, 0, 0.76):
            box(g, (0.09, 0.61, 0.08), (x, 0, 0.28), "iron")
    return g


def mail_van(parent):
    g = wagon(parent, "flat")
    # A cream clerestory over the postal compartment and an open brake veranda.
    box(g, (1.40, 0.65, 0.60), (0.11, 0, 0.43), ("#93483C", "planks_h"))
    for side in (-1, 1):
        y = side * 0.331
        box(g, (1.41, 0.025, 0.052), (0.11, y, 0.57), "brass", bevel=0.005)
        for x in (-0.36, 0.0, 0.57):
            window(
                g, (x, y, 0.78), rot=0 if side > 0 else 180, width=0.18, height=0.17, lit=False, frame="paper"
            )
        box(g, (0.26, 0.035, 0.44), (0.29, y + side * 0.014, 0.46), ("roof_red", "planks_v"), bevel=0.011)
        box(g, (0.15, 0.049, 0.029), (0.29, y + side * 0.023, 0.74), "brass", bevel=0.004)
        box(g, (0.048, 0.044, 0.59), (-0.83, side * 0.28, 0.43), "timber_light")
        box(g, (0.28, 0.042, 0.034), (-0.71, side * 0.28, 0.69), "timber_light")
    box(g, (1.80, 0.77, 0.072), (0, 0, 1.026), "roof_tar", bevel=0.032)
    box(g, (1.16, 0.40, 0.14), (0.06, 0, 1.095), "plaster", bevel=0.022)
    for x in (-0.37, -0.08, 0.22, 0.51):
        for y in (-0.20, 0.20):
            box(g, (0.15, 0.021, 0.065), (x, y, 1.13), "glass_dark", bevel=0.006)
    box(g, (1.24, 0.47, 0.052), (0.06, 0, 1.235), "enamel", bevel=0.02)
    lamp_post(g, (-0.82, 0, 0.43), 0.26)
    return g


def mineral_hopper(parent):
    g = wagon(parent, "flat")
    # The open riveted hopper leaves room for visible, real freight inside.
    for y in (-0.30, 0.30):
        sign = 1 if y > 0 else -1
        box(g, (1.66, 0.065, 0.42), (0, y, 0.43), "#404D55", tilt=(-sign * 9, 0), bevel=0.012)
        for x in (-0.63, -0.18, 0.26, 0.64):
            beam(g, (x, y + sign * 0.048, 0.44), (x + 0.057, y + sign * 0.106, 0.84), 0.034, "iron_light")
        box(g, (1.68, 0.046, 0.047), (0, y + sign * 0.07, 0.843), "iron_light", bevel=0.007)
    for x in (-0.80, 0.80):
        box(g, (0.07, 0.66, 0.39), (x, 0, 0.44), "#46535B", bevel=0.012)
    wheel(g, 0.68, 0.38, 0.53, 0.094, "roof_red", 5)
    return g
