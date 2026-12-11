"""Goods made by the valley. Each unit is a recognisable load at handcart scale."""

import math

from lib import barrel, box, crate, cyl, group, sphere

ITEMS = (
    "ore coal clay charcoal bricks iron billets fasteners tools rails fishplates wheels axles plates "
    "wheat flax apples flour bran bread juice linen twine sacks preserves barrels canvas copper_ore sand "
    "limestone copper wire glass insulators steel steel_beams concrete coils lamps motors turbines pumps "
    "bearings wheelsets rods steel_gears tubes rivets boiler chassis controls cab brakes cladding couplers"
).split()


def stones(g, colors):
    for j, (x, y, z, r) in enumerate(
        ((-0.13, 0.03, 0, 0.145), (0.07, -0.10, 0, 0.13), (0.12, 0.11, 0, 0.145), (0, 0, 0.13, 0.12))
    ):
        stone = sphere(g, r, (x, y, z), colors[j % len(colors)], squash=0.77, segments=7, rings=4)
        stone.rotation_euler.z = 0.4 * j


def rods(g, mat, radius=0.047, length=0.68, ends=False):
    for j, (y, z) in enumerate(((-0.08, radius), (0.04, radius), (-0.02, radius * 2.72))):
        cyl(g, radius, length, (-length / 2, y, z), mat, segments=9, tilt=(0, 90))
        if ends:
            cyl(g, radius * 1.4, 0.04, (length / 2 - 0.08, y, z), mat, segments=9, tilt=(0, 90))


def steel_section(g, length, z, mat):
    for h in (0, 0.12):
        box(g, (length, 0.14, 0.027), (0, 0, z + h), mat, bevel=0.004)
    box(g, (length, 0.042, 0.12), (0, 0, z + 0.02), mat, bevel=0.005)


def open_case(g, mat="timber_light"):
    box(g, (0.50, 0.41, 0.075), (0, 0, 0.015), mat)
    for y in (-0.178, 0.178):
        box(g, (0.50, 0.052, 0.13), (0, y, 0.06), mat, bevel=0.006)
    for x in (-0.22, 0.22):
        box(g, (0.052, 0.40, 0.13), (x, 0, 0.06), mat, bevel=0.006)


def sack(g, mat, band):
    sphere(g, 0.205, (0, 0, 0.007), mat, squash=0.86, segments=10, rings=6)
    cyl(g, 0.082, 0.084, (0, 0, 0.30), mat, top=0.11, segments=7)
    cyl(g, 0.090, 0.028, (0, 0, 0.301), band, segments=8)
    box(g, (0.15, 0.024, 0.092), (0, 0.196, 0.13), band, bevel=0.007)


def reel(g, mat, flange):
    for z in (0, 0.24):
        cyl(g, 0.22, 0.035, (0, 0, z), flange, segments=16)
    cyl(g, 0.172, 0.20, (0, 0, 0.041), mat, segments=16)
    for j in range(4):
        cyl(g, 0.18, 0.017, (0, 0, 0.05 + j * 0.05), mat, segments=16)
    cyl(g, 0.050, 0.018, (0, 0, 0.275), "soot", segments=10)


def gear(g, radius, mat):
    cyl(g, radius * 0.87, 0.095, (0, 0, 0.01), mat, segments=16)
    for j in range(10):
        a = j * math.tau / 10
        box(
            g,
            (0.066, 0.081, 0.09),
            (radius * 0.90 * math.cos(a), radius * 0.90 * math.sin(a), 0.014),
            mat,
            rot=math.degrees(a),
            bevel=0.009,
        )
    cyl(g, radius * 0.36, 0.08, (0, 0, 0.09), "iron_light", segments=12)
    cyl(g, radius * 0.19, 0.011, (0, 0, 0.17), "soot", segments=8)


def machine(g, kind):
    box(g, (0.57, 0.34, 0.065), (0, 0, 0), "timber_gray")
    if kind in ("motors", "pumps"):
        mat = "green" if kind == "motors" else "blue"
        cyl(g, 0.155, 0.34, (-0.20, 0, 0.22), mat, tilt=(0, 90), segments=14)
        if kind == "motors":
            for j in range(5):
                cyl(g, 0.17, 0.025, (-0.17 + j * 0.065, 0, 0.22), "spruce_dark", tilt=(0, 90), segments=14)
            cyl(g, 0.056, 0.12, (0.15, 0, 0.22), "steel", tilt=(0, 90))
        else:
            cyl(g, 0.18, 0.105, (0.12, 0, 0.22), "river", tilt=(0, 90))
            cyl(g, 0.075, 0.19, (0.13, 0, 0.33), "enamel")
            cyl(g, 0.109, 0.04, (0.13, 0, 0.50), "brass")
    elif kind == "turbines":
        cyl(g, 0.08, 0.53, (-0.263, 0, 0.27), "steel", tilt=(0, 90))
        for j in range(8):
            a = j * math.tau / 8
            vane = box(
                g,
                (0.18, 0.105, 0.21),
                (-0.04, 0.062 * math.sin(a), 0.27 + 0.062 * math.cos(a)),
                "#A38962",
                bevel=0.021,
                tilt=(math.degrees(a), 12),
            )
    elif kind == "controls":
        box(g, (0.42, 0.31, 0.26), (0, 0, 0.075), "enamel")
        for j in range(3):
            cyl(g, 0.044, 0.036, (-0.13 + j * 0.13, 0.175, 0.216), "paper", tilt=(90, 0), segments=10)
            cyl(g, 0.016, 0.13, (-0.13 + j * 0.13, 0, 0.33), "brass", segments=6)
    elif kind == "boiler":
        cyl(g, 0.19, 0.57, (-0.28, 0, 0.265), "iron_light", tilt=(0, 90), segments=18)
        for x in (-0.25, 0, 0.24):
            cyl(g, 0.202, 0.026, (x, 0, 0.265), "iron", tilt=(0, 90))
        cyl(g, 0.082, 0.11, (0.10, 0, 0.43), "brass")


def unit(g, item):
    ores = {
        "ore": ("stone_dark", "#AB7155", "stone"),
        "coal": ("soot", "iron", "black"),
        "charcoal": ("bark_dark", "soot", "black"),
        "clay": ("brick", "clay", "#A67959"),
        "limestone": ("stone_light", "plaster", "muted"),
        "copper_ore": ("#61988A", "#B97A52", "stone_dark"),
    }
    if item in ores:
        stones(g, ores[item])
    elif item in ("iron", "steel", "copper", "bricks", "billets"):
        mat = {
            "iron": "iron_light",
            "steel": "steel",
            "copper": "#BB7150",
            "bricks": "brick",
            "billets": "iron_light",
        }[item]
        for k, (x, y, z) in enumerate(((-0.03, -0.07, 0), (0.02, 0.08, 0), (0, 0, 0.10))):
            box(g, (0.43 if item != "billets" else 0.62, 0.14, 0.095), (x, y, z), mat, bevel=0.018)
    elif item in ("rails", "steel_beams"):
        for y in (-0.105, 0.105):
            section = group(g, (0, y, 0))
            steel_section(
                section, 0.75 if item == "rails" else 0.63, 0, "iron_light" if item == "rails" else "steel"
            )
    elif item in ("rods", "axles", "tubes"):
        rods(
            g,
            "steel" if item != "tubes" else "#9B755C",
            radius=0.048 if item != "axles" else 0.070,
            ends=item == "axles",
        )
    elif item in ("fasteners", "rivets", "bearings", "fishplates", "brakes", "couplers", "tools"):
        open_case(g)
        if item == "tools":
            for j in range(3):
                box(
                    g,
                    (0.30, 0.035, 0.034),
                    (-0.036, -0.10 + j * 0.10, 0.182),
                    "timber_pale",
                    rot=-7 + j * 5,
                    bevel=0.004,
                )
                box(g, (0.08, 0.108, 0.068), (0.11, -0.10 + j * 0.10, 0.17), "steel", rot=7)
        elif item in ("fishplates", "brakes", "couplers"):
            for j in range(3):
                pos = (-0.08 + (j % 2) * 0.156, -0.06 + (j // 2) * 0.14, 0.12 + j * 0.027)
                box(g, (0.20, 0.085, 0.056), pos, "iron_light" if item != "brakes" else "brick", rot=j * 20)
                if item == "couplers":
                    cyl(g, 0.05, 0.072, (pos[0] + 0.09, pos[1], pos[2]), "iron", segments=8)
        else:
            mat = "brass" if item == "fasteners" else "steel"
            for j in range(6):
                x = -0.145 + 0.13 * (j % 3)
                y = -0.064 + (j // 3) * 0.139
                cyl(
                    g,
                    0.054 if item != "bearings" else 0.064,
                    0.068,
                    (x, y, 0.14 + 0.03 * (j % 2)),
                    mat,
                    segments=8,
                )
                if item == "bearings":
                    cyl(g, 0.030, 0.01, (x, y, 0.207 + 0.03 * (j % 2)), "ink", segments=8)
    elif item in ("plates", "glass", "cladding"):
        mat = {"plates": "iron_light", "glass": "#86B9B0", "cladding": "loco_green"}[item]
        for j in range(3):
            box(g, (0.49, 0.33, 0.037), (0.018 * j, 0, 0.038 * j), mat, rot=j * 4, bevel=0.008)
    elif item == "wheels":
        cyl(g, 0.23, 0.08, (0, 0, 0), "iron_light", segments=18)
        cyl(g, 0.18, 0.017, (0, 0, 0.08), "iron", segments=16)
        for j in range(4):
            box(g, (0.32, 0.030, 0.025), (0, 0, 0.096), "steel", rot=j * 45, bevel=0.004)
        cyl(g, 0.056, 0.06, (0, 0, 0.10), "iron_light", segments=10)
    elif item in ("wheat", "flax"):
        for j in range(8):
            y = (j % 4 - 0.5) * 0.065 - 0.066
            z = 0.049 + (j // 4) * 0.068
            cyl(g, 0.024, 0.43, (-0.23, y, z), "timber_pale", tilt=(0, 90), segments=6)
            tip = sphere(
                g,
                0.049,
                (0.12, y, z - 0.028),
                "mustard" if item == "wheat" else "river",
                squash=1.9,
                segments=6,
                rings=5,
            )
            tip.rotation_euler.y = math.radians(77)
        box(g, (0.065, 0.29, 0.14), (-0.07, 0, 0), "canvas", bevel=0.02)
    elif item == "apples":
        open_case(g)
        for j in range(6):
            sphere(
                g,
                0.079,
                (-0.135 + j % 3 * 0.13, -0.065 + (j // 3) * 0.13, 0.13 + (0.016 if j % 2 else 0)),
                "red" if j % 3 else "clay",
                segments=9,
                rings=5,
            )
    elif item in ("flour", "bran", "sand", "concrete"):
        sack(
            g,
            {"flour": "paper", "bran": "timber_pale", "sand": "canvas", "concrete": "stone_light"}[item],
            {"flour": "blue", "bran": "roof_red", "sand": "timber_light", "concrete": "enamel"}[item],
        )
    elif item == "bread":
        for j in range(2):
            loaf = sphere(g, 0.105, (0, -0.11 + j * 0.22, 0), "#CA8943", squash=0.78, rings=6)
            loaf.scale.x = 2.1
            for k in range(3):
                box(
                    g,
                    (0.025, 0.088, 0.014),
                    (-0.101 + k * 0.09, -0.11 + j * 0.22, 0.146),
                    "timber_pale",
                    rot=20,
                    bevel=0.007,
                )
    elif item in ("juice", "preserves", "lamps", "insulators"):
        for j in range(3):
            x, y = (-0.11 + 0.22 * (j % 2), -0.068 + 0.177 * (j // 2))
            if item == "insulators":
                cyl(g, 0.039, 0.28, (x, y, 0), "iron", segments=8)
                for k in range(3):
                    cyl(g, 0.093, 0.050, (x, y, 0.045 + 0.068 * k), "paper", top=0.054, segments=10)
            elif item == "lamps":
                cyl(g, 0.076, 0.042, (x, y, 0), "iron")
                sphere(g, 0.093, (x, y, 0.041), "glass", squash=1.13, segments=10)
                cyl(g, 0.10, 0.057, (x, y, 0.23), "enamel", top=0.05)
            else:
                cyl(g, 0.084, 0.17, (x, y, 0.011), "mustard" if item == "juice" else "roof_red", top=0.078)
                cyl(
                    g,
                    0.078,
                    0.064,
                    (x, y, 0.18),
                    "mustard" if item == "juice" else "roof_red",
                    top=0.040 if item == "juice" else 0.07,
                )
                cyl(
                    g,
                    0.049 if item == "juice" else 0.086,
                    0.03,
                    (x, y, 0.245),
                    "timber_pale" if item == "juice" else "paper",
                )
    elif item in ("linen", "sacks", "canvas"):
        mat = {"linen": "paper", "sacks": "canvas", "canvas": "sage"}[item]
        for j in range(4):
            box(g, (0.43, 0.29, 0.045), (0.006 * j, 0.003 * j, 0.044 * j), mat, bevel=0.020)
        box(g, (0.073, 0.30, 0.19), (0, 0, 0), "timber_light", bevel=0.004)
    elif item in ("wire", "coils", "twine"):
        reel(
            g,
            {"wire": "#C77A50", "coils": "#945631", "twine": "timber_pale"}[item],
            "iron_light" if item == "coils" else "timber",
        )
    elif item == "barrels":
        barrel(g, (0, 0, 0), radius=0.17, height=0.38)
    elif item in ("motors", "turbines", "pumps", "boiler", "controls"):
        machine(g, item)
    elif item == "wheelsets":
        cyl(g, 0.044, 0.52, (-0.26, 0, 0.17), "iron_light", tilt=(0, 90))
        for x in (-0.23, 0.18):
            cyl(g, 0.18, 0.06, (x, 0, 0.18), "iron", tilt=(0, 90), segments=16)
            cyl(g, 0.071, 0.071, (x, 0, 0.18), "steel", tilt=(0, 90), segments=10)
    elif item == "steel_gears":
        gear(g, 0.23, "steel")
    elif item == "chassis":
        for y in (-0.126, 0.126):
            box(g, (0.66, 0.055, 0.13), (0, y, 0), "iron")
        for x in (-0.25, 0.02, 0.23):
            box(g, (0.046, 0.28, 0.065), (x, 0, 0.032), "iron_light")
    elif item == "cab":
        for y in (-0.157, 0.157):
            box(g, (0.43, 0.046, 0.19), (0, y, 0), "loco_green")
            for x in (-0.17, 0.17):
                box(g, (0.06, 0.046, 0.19), (x, y, 0.17), "timber_light")
        box(g, (0.48, 0.4, 0.049), (0, 0, 0.36), "roof_tar", bevel=0.018)
    else:
        raise ValueError(f"Missing model for {item}")


def pile(parent, item, level):
    root = group(parent)
    plan = [(0, 0, 0, 0)] if level == 1 else [(-0.16, -0.14, 0, -4), (0.16, 0.14, 0, 4)]
    if level == 3:
        plan = [(-0.23, -0.19, 0, 0), (0.22, -0.12, 0, 3), (-0.01, 0.23, 0, -3), (0.02, -0.07, 0.20, 0)]
    for x, y, z, rot in plan:
        unit(group(root, (x, y, z), rot), item)
    return root
