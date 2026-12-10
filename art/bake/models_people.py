"""Workers, carts and the freight train."""

import math

from lib import box, cyl, group, log, sphere, crate, prism

ROLES = {
    # shirt, trousers, hat, tool
    "logger": ("red", "bark_dark", "spruce_dark", "axe"),
    "maker": ("blue", "timber_dark", "canvas", "hammer"),
    "mason": ("stone_light", "iron", "timber", "pick"),
    "hauler": ("mustard", "enamel", "timber_dark", "hammer"),
}

# pose name -> frame count
POSES = {"idle": 1, "walk": 4, "carry": 4, "push": 4, "work": 3}


def _limb(parent, pivot, length, radius, mat, angle, end_mat=None, end_radius=None, side_angle=0.0):
    """A limb hanging from `pivot`, swung forward (+x) by `angle` degrees."""
    holder = group(parent, pivot)
    holder.rotation_euler = (math.radians(side_angle), math.radians(-angle), 0)
    cyl(holder, radius, length, (0, 0, -length), mat, segments=8)
    if end_mat:
        sphere(holder, end_radius or radius * 1.15, (0, 0, -length - (end_radius or radius) * 0.9), end_mat, segments=8, rings=6)
    return holder


def _tool(arm, kind, hand_z):
    """A tool gripped at the hand. The handle runs out along the arm's local +x and the head strikes toward -z."""
    holder = group(arm, (0, 0, hand_z))
    cyl(holder, 0.017, 0.36, (-0.05, 0, 0), "timber_light", segments=6, tilt=(0, 90))
    if kind == "axe":
        box(holder, (0.05, 0.03, 0.14), (0.28, 0, -0.12), "steel", bevel=0.006)
    elif kind == "pick":
        box(holder, (0.04, 0.04, 0.34), (0.29, 0, -0.17), "iron_light", bevel=0.008)
    else:
        box(holder, (0.08, 0.075, 0.14), (0.28, 0, -0.07), "iron", bevel=0.012)
    return holder


def worker(parent, role="hauler", pose="idle", frame=0):
    shirt, trousers, hat, tool = ROLES[role]
    root = group(parent, (0, 0, 0))

    stride = [1.0, 0.0, -1.0, 0.0][frame % 4] if pose in ("walk", "carry", "push") else 0.0
    bob = 0.018 if pose in ("walk", "carry", "push") and frame % 2 == 1 else 0.0
    lean = {"push": 12.0, "carry": -4.0}.get(pose, 0.0)
    swing = 0.0
    if pose == "work":
        swing = [150.0, 85.0, 25.0][frame % 3]
        lean = [-8.0, 4.0, 16.0][frame % 3]

    body = group(root, (0, 0, 0.2 + bob))
    body.rotation_euler = (0, math.radians(lean), 0)

    # Legs pivot at the hip and stay under the leaning body.
    for side in (-1, 1):
        leg = group(root, (0, side * 0.058, 0.22 + bob))
        leg.rotation_euler = (0, math.radians(-side * stride * 30.0), 0)
        cyl(leg, 0.05, 0.15, (0, 0, -0.16), trousers, segments=8)
        box(leg, (0.13, 0.085, 0.065), (0.018, 0, -0.225), "bark_dark", bevel=0.02)

    cyl(body, 0.125, 0.25, (0, 0, 0), shirt, top=0.105, segments=12)
    # Braces and a belt give the front and back different reads at small sizes.
    box(body, (0.03, 0.2, 0.05), (0.105, 0, 0.0), trousers, bevel=0.008)
    for side in (-1, 1):
        box(body, (0.025, 0.035, 0.2), (0.1, side * 0.055, 0.04), trousers, bevel=0.006)

    head = group(body, (0.0, 0, 0.245))
    sphere(head, 0.118, (0.005, 0, 0.0), "skin", segments=12, rings=8)
    sphere(head, 0.02, (0.117, 0, 0.085), "skin_dark", segments=6, rings=4)
    cyl(head, 0.122, 0.065, (-0.006, 0, 0.135), hat, top=0.1, segments=12)
    cyl(head, 0.15, 0.018, (0.03, 0, 0.13), hat, segments=12)

    shoulder_z = 0.225
    if pose == "carry":
        angles = (78.0, 78.0)
    elif pose == "push":
        angles = (58.0, 58.0)
    elif pose == "work":
        angles = (swing, swing * 0.35)
    else:
        angles = (-stride * 26.0, stride * 26.0)
    for index, side in enumerate((1, -1)):
        arm = _limb(body, (0, side * 0.148, shoulder_z), 0.17, 0.036, shirt, angles[index],
                    end_mat="skin", end_radius=0.04, side_angle=side * -6.0)
        if pose == "work" and index == 0:
            _tool(arm, tool, -0.2)
    return root


def handcart(parent, tier=2):
    """A hand cart whose handles point back toward -x, where the worker pushes."""
    root = group(parent, (0, 0, 0))
    length = 0.62 if tier == 2 else 0.8
    width = 0.42 if tier == 2 else 0.5
    deck = 0.2
    box(root, (length, width, 0.05), (0.1, 0, deck), ("timber", "planks_x"), bevel=0.01)
    for side in (-1, 1):
        box(root, (length, 0.035, 0.12), (0.1, side * (width / 2 - 0.018), deck + 0.04), "timber_dark", bevel=0.008)
        handle = box(root, (0.4, 0.03, 0.03), (-length / 2 - 0.02, side * (width / 2 - 0.03), deck + 0.07), "timber_light", bevel=0.008)
        handle.rotation_euler[1] = math.radians(-10)
        wheel = group(root, (0.12 if tier == 2 else 0.3, side * (width / 2 + 0.03), 0.15))
        cyl(wheel, 0.15, 0.04, (0, -0.02, 0), "timber_dark", segments=12, tilt=(90, 0))
        cyl(wheel, 0.05, 0.05, (0, -0.025, 0), "iron", segments=8, tilt=(90, 0))
    box(root, (0.035, width, 0.12), (0.1 + length / 2 - 0.018, 0, deck + 0.04), "timber_dark", bevel=0.008)
    if tier == 3:
        for side in (-1, 1):
            wheel = group(root, (-0.18, side * (width / 2 + 0.03), 0.15))
            cyl(wheel, 0.15, 0.04, (0, -0.02, 0), "timber_dark", segments=12, tilt=(90, 0))
            cyl(wheel, 0.05, 0.05, (0, -0.025, 0), "iron", segments=8, tilt=(90, 0))
        box(root, (0.035, width, 0.3), (0.1 - length / 2, 0, deck + 0.04), "loco_green", bevel=0.008)
    return root


def _wheel(parent, pos, radius, mat="iron", rim="loco_red"):
    holder = group(parent, pos)
    cyl(holder, radius, 0.06, (0, -0.03, 0), mat, segments=14, tilt=(90, 0))
    cyl(holder, radius * 0.72, 0.07, (0, -0.035, 0), rim, segments=12, tilt=(90, 0))
    cyl(holder, radius * 0.22, 0.09, (0, -0.045, 0), "iron_light", segments=8, tilt=(90, 0))
    return holder


def locomotive(parent):
    """A small tank engine heading toward +x. About 2.6 tiles long, track gauge 0.56."""
    root = group(parent, (0, 0, 0))
    gauge = 0.3
    box(root, (2.3, 0.5, 0.12), (0, 0, 0.26), "iron", bevel=0.02)
    for x in (-0.72, -0.05, 0.6):
        for side in (-1, 1):
            _wheel(root, (x, side * gauge, 0.24), 0.24 if x < 0.5 else 0.17)
    for side in (-1, 1):
        box(root, (1.5, 0.03, 0.05), (-0.1, side * (gauge + 0.05), 0.2), "steel", bevel=0.008)
        box(root, (0.34, 0.09, 0.12), (0.78, side * (gauge + 0.02), 0.3), "iron_light", bevel=0.02)
    # Boiler, smokebox and domes.
    cyl(root, 0.29, 1.3, (-0.3, 0, 0.66), "loco_green", segments=16, tilt=(0, 90))
    cyl(root, 0.305, 0.26, (0.98, 0, 0.66), "soot", segments=16, tilt=(0, 90))
    cyl(root, 0.2, 0.03, (1.24, 0, 0.66), "iron_light", segments=12, tilt=(0, 90))
    for x in (-0.25, 0.35, 0.95):
        cyl(root, 0.298, 0.04, (x, 0, 0.66), "brass", segments=16, tilt=(0, 90))
    cyl(root, 0.1, 0.34, (1.08, 0, 0.9), "soot", top=0.13, segments=12)
    cyl(root, 0.15, 0.05, (1.08, 0, 1.24), "brass", segments=12)
    sphere(root, 0.13, (0.5, 0, 0.9), "brass", squash=0.8, segments=12)
    cyl(root, 0.07, 0.12, (0.05, 0, 0.93), "brass", top=0.05, segments=10)
    # Side tanks and cab.
    for side in (-1, 1):
        box(root, (0.95, 0.14, 0.34), (0.1, side * 0.3, 0.42), "loco_green", bevel=0.025)
        box(root, (0.9, 0.02, 0.04), (0.1, side * 0.375, 0.6), "brass", bevel=0.005)
    box(root, (0.7, 0.72, 0.72), (-0.82, 0, 0.38), "loco_green", bevel=0.03)
    for side in (-1, 1):
        box(root, (0.34, 0.03, 0.26), (-0.82, side * 0.36, 0.76), "glass_dark", bevel=0.0)
    box(root, (0.03, 0.42, 0.2), (-0.465, 0, 0.82), "glass_dark", bevel=0.0)
    box(root, (0.86, 0.84, 0.05), (-0.82, 0, 1.1), "roof_tar", bevel=0.02)
    box(root, (0.26, 0.7, 0.36), (-1.25, 0, 0.38), "soot", bevel=0.02)
    # Buffer beams and a cowcatcher.
    for x, sign in ((1.2, 1), (-1.42, -1)):
        box(root, (0.07, 0.7, 0.16), (x, 0, 0.26), "loco_red", bevel=0.015)
        for side in (-1, 1):
            cyl(root, 0.06, 0.08, (x + sign * 0.03 - (0.08 if sign < 0 else 0), side * 0.24, 0.34), "iron_light", segments=8, tilt=(0, 90))
    box(root, (0.16, 0.6, 0.1), (1.3, 0, 0.1), "iron", bevel=0.02)
    return root


def wagon(parent, kind="flat"):
    """A two-axle wagon, about 1.9 tiles long, with the deck at z = 0.42."""
    root = group(parent, (0, 0, 0))
    gauge = 0.3
    box(root, (1.8, 0.66, 0.1), (0, 0, 0.32), ("timber", "planks_x"), bevel=0.015)
    box(root, (1.7, 0.4, 0.08), (0, 0, 0.25), "iron", bevel=0.015)
    for x in (-0.55, 0.55):
        for side in (-1, 1):
            _wheel(root, (x, side * gauge, 0.19), 0.19, rim="iron_light")
    for x, sign in ((0.92, 1), (-0.92, -1)):
        box(root, (0.06, 0.66, 0.14), (x, 0, 0.27), "loco_red", bevel=0.012)
    if kind == "flat":
        for x in (-0.8, 0.0, 0.8):
            for side in (-1, 1):
                box(root, (0.05, 0.05, 0.36), (x, side * 0.3, 0.42), "timber_dark", bevel=0.01)
        for side in (-1, 1):
            box(root, (1.7, 0.03, 0.12), (0, side * 0.31, 0.42), "timber_dark", bevel=0.008)
    else:
        box(root, (1.7, 0.6, 0.6), (0, 0, 0.42), ("roof_red", "planks_v"), bevel=0.015)
        box(root, (1.8, 0.7, 0.06), (0, 0, 1.02), "roof_tar", bevel=0.02)
        for side in (-1, 1):
            box(root, (0.5, 0.03, 0.5), (0, side * 0.3, 0.45), "timber_dark", bevel=0.008)
    return root
