"""Shared modelling and render helpers for the Little Industries sprite bake.

Models are authored in tile coordinates: +x runs down-right on screen in view 0,
+y runs down-left, +z is up, and the origin is the centre of the footprint at
ground level. Tile space is left-handed, so every helper mirrors y on the way
into Blender. One tile is one Blender unit.
"""

import math

import bpy
from mathutils import Matrix, Vector

TILE_PX = 128  # Baked width of one tile diamond. The game draws at half this.
PX_PER_UNIT = (TILE_PX / 2) / math.cos(math.radians(45))

# Design bible palette plus the working colours derived from it.
PALETTE = {
    "enamel": "#263C3C", "ink": "#182B2B", "paper": "#F3E8CE", "muted": "#B8C6B8",
    "spruce": "#537869", "sage": "#9CB3A2", "brass": "#F2BA72", "clay": "#E69A81",
    "river": "#557E8B", "timber": "#B07745",
    "spruce_dark": "#34574A", "spruce_deep": "#274238", "spruce_light": "#6E9480",
    "timber_dark": "#7E5331", "timber_light": "#CC9A66", "timber_pale": "#E0BE8E",
    "timber_gray": "#9A8672", "bark": "#5E4433", "bark_dark": "#463226",
    "stone": "#858B89", "stone_dark": "#626968", "stone_light": "#A3A8A2",
    "roof_slate": "#4D5F66", "roof_red": "#A65B47", "roof_moss": "#5F7355", "roof_tar": "#3A4444",
    "iron": "#3B4447", "iron_light": "#6B777A", "steel": "#9AA5A6",
    "brick": "#A8644E", "plaster": "#D9CBAA", "canvas": "#C4B48C",
    "glass": "#F6D58E", "glass_dark": "#22393D", "soot": "#2A2E2E",
    "grass": "#6F9364", "leaf": "#7FA05F", "leaf_light": "#9BB56C", "leaf_dark": "#5E8553", "dirt": "#9A7B57", "gravel": "#8A8576",
    "skin": "#E8B893", "skin_dark": "#B98562", "hair": "#4A3526",
    "red": "#B9523F", "blue": "#4F7396", "green": "#4F7F5D", "mustard": "#D9A441",
    "white": "#EEE8DA", "black": "#1D2424", "loco_green": "#2F5D50", "loco_red": "#A8442F",
}

_materials = {}


def hex_to_linear(value):
    value = value.lstrip("#")
    channels = [int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]


def material(color, style="plain", emission=0.0, roughness=0.9):
    """A painted matte material. `style` adds restrained surface cues."""
    key = (color, style, emission, roughness)
    if key in _materials:
        return _materials[key]
    rgb = hex_to_linear(PALETTE.get(color, color))
    mat = bpy.data.materials.new(f"{color}-{style}")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    for name in ("Specular IOR Level", "Specular"):
        if name in bsdf.inputs:
            bsdf.inputs[name].default_value = 0.15
            break

    coords = nodes.new("ShaderNodeTexCoord")
    # Broad mottling so flat faces read as brushed paint rather than plastic.
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.2
    noise.inputs["Detail"].default_value = 2.0
    links.new(coords.outputs["Object"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.3
    ramp.inputs["From Max"].default_value = 0.7
    ramp.inputs["To Min"].default_value = 0.9
    ramp.inputs["To Max"].default_value = 1.08
    links.new(noise.outputs["Fac"], ramp.inputs["Value"])
    factor = ramp.outputs["Result"]

    # (brick width, row height, mortar, layout). Layout picks which object axes carry the seams:
    # "wall_v" runs boards up a wall, "wall_h" lays courses along it, "flat" covers a top or roof slab.
    seam_styles = {
        "planks_v": (8.0, 0.16, 0.03, "wall_v"),
        "planks_h": (8.0, 0.15, 0.03, "wall_h"),
        "planks_x": (8.0, 0.19, 0.03, "flat"),
        "shingles": (0.36, 0.2, 0.035, "flat"),
        "blocks": (0.52, 0.25, 0.03, "wall_h"),
        "brick": (0.26, 0.11, 0.02, "wall_h"),
    }
    if style in seam_styles:
        width, row, mortar, layout = seam_styles[style]
        split = nodes.new("ShaderNodeSeparateXYZ")
        links.new(coords.outputs["Object"], split.inputs["Vector"])
        along = nodes.new("ShaderNodeMath")
        along.operation = "ADD"
        links.new(split.outputs["X"], along.inputs[0])
        links.new(split.outputs["Y"], along.inputs[1])
        join = nodes.new("ShaderNodeCombineXYZ")
        if layout == "wall_v":
            links.new(split.outputs["Z"], join.inputs["X"])
            links.new(along.outputs["Value"], join.inputs["Y"])
        elif layout == "wall_h":
            links.new(along.outputs["Value"], join.inputs["X"])
            links.new(split.outputs["Z"], join.inputs["Y"])
        else:
            links.new(split.outputs["X"], join.inputs["X"])
            links.new(split.outputs["Y"], join.inputs["Y"])
        seams = nodes.new("ShaderNodeTexBrick")
        seams.inputs["Scale"].default_value = 1.0
        seams.inputs["Brick Width"].default_value = width
        seams.inputs["Row Height"].default_value = row
        seams.inputs["Mortar Size"].default_value = mortar
        seams.inputs["Mortar Smooth"].default_value = 0.3
        seams.inputs["Color1"].default_value = (1, 1, 1, 1)
        seams.inputs["Color2"].default_value = (0.9, 0.9, 0.9, 1)
        seams.inputs["Mortar"].default_value = (0.6, 0.6, 0.6, 1)
        links.new(join.outputs["Vector"], seams.inputs["Vector"])
        gray = nodes.new("ShaderNodeRGBToBW")
        links.new(seams.outputs["Color"], gray.inputs["Color"])
        mix = nodes.new("ShaderNodeMath")
        mix.operation = "MULTIPLY"
        links.new(factor, mix.inputs[0])
        links.new(gray.outputs["Val"], mix.inputs[1])
        factor = mix.outputs["Value"]

    scale = nodes.new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    scale.inputs[0].default_value = rgb
    links.new(factor, scale.inputs["Scale"])
    links.new(scale.outputs["Vector"], bsdf.inputs["Base Color"])
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    _materials[key] = mat
    return mat


def _mat(value):
    if isinstance(value, bpy.types.Material):
        return value
    if isinstance(value, tuple):
        return material(*value)
    return material(value)


def _finish(obj, parent, mat, bevel):
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(_mat(mat))
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        modifier.limit_method = "ANGLE"
        modifier.angle_limit = math.radians(40)
    return obj


def _place(obj, pos, rot=0.0, tilt=(0.0, 0.0)):
    """`rot` turns about z in tile space; `tilt` leans about the local x and y axes."""
    obj.location = (pos[0], -pos[1], pos[2] if len(pos) > 2 else 0.0)
    obj.rotation_euler = (math.radians(tilt[0]), math.radians(tilt[1]), -math.radians(rot))


def empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    return obj


def group(parent, pos=(0, 0, 0), rot=0.0, name="group"):
    obj = empty(name, parent)
    _place(obj, pos, rot)
    return obj


def box(parent, size, pos, mat, rot=0.0, bevel=0.025, tilt=(0.0, 0.0)):
    """A box sitting on `pos` (centre of its base)."""
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2]
    verts = [(-sx, -sy, 0), (sx, -sy, 0), (sx, sy, 0), (-sx, sy, 0),
             (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    mesh = bpy.data.meshes.new("box")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("box", mesh)
    _place(obj, pos, rot, tilt)
    return _finish(obj, parent, mat, bevel)


def prism(parent, size, pos, mat, rot=0.0, bevel=0.02, ridge=1.0):
    """A triangular prism with its ridge along local x, for gable ends and solid roofs.

    `ridge` below 1 shortens the ridge for a hipped shape.
    """
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2]
    rx = sx * ridge
    verts = [(-sx, -sy, 0), (sx, -sy, 0), (sx, sy, 0), (-sx, sy, 0), (-rx, 0, sz), (rx, 0, sz)]
    faces = [(0, 3, 2, 1), (0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)]
    mesh = bpy.data.meshes.new("prism")
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("prism", mesh)
    _place(obj, pos, rot)
    return _finish(obj, parent, mat, bevel)


def cyl(parent, radius, height, pos, mat, top=None, segments=14, rot=0.0, tilt=(0.0, 0.0),
        bevel=0.0, smooth=True):
    """A cylinder or cone frustum standing on `pos`. `top` is the upper radius."""
    top = radius if top is None else top
    verts, faces = [], []
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((radius * math.cos(angle), radius * math.sin(angle), 0))
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((top * math.cos(angle), top * math.sin(angle), height))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, 2 * segments)))
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    mesh = bpy.data.meshes.new("cyl")
    mesh.from_pydata(verts, [], faces)
    if smooth:
        for poly in mesh.polygons[2:]:
            poly.use_smooth = True
    obj = bpy.data.objects.new("cyl", mesh)
    _place(obj, pos, rot, tilt)
    return _finish(obj, parent, mat, bevel)


def log(parent, radius, length, pos, rot=0.0, bark="bark", end="timber_pale", z_tilt=0.0):
    """A log lying along local x, centred on `pos` (z is the ground it rests on)."""
    holder = group(parent, (pos[0], pos[1], (pos[2] if len(pos) > 2 else 0.0) + radius), rot)
    holder.rotation_euler[1] = math.radians(z_tilt)
    body = cyl(holder, radius, length, (-length / 2, 0, 0), bark, segments=10, tilt=(0, 90))
    cyl(holder, radius * 0.86, 0.012, (length / 2, 0, 0), end, segments=10, tilt=(0, 90))
    cyl(holder, radius * 0.86, 0.012, (-length / 2 - 0.012, 0, 0), end, segments=10, tilt=(0, 90))
    return body


def sphere(parent, radius, pos, mat, squash=1.0, segments=14, rings=8):
    verts, faces = [(0, 0, -radius * squash)], []
    for r in range(1, rings):
        phi = math.pi * r / rings
        for s in range(segments):
            theta = 2 * math.pi * s / segments
            verts.append((radius * math.sin(phi) * math.cos(theta), radius * math.sin(phi) * math.sin(theta),
                          -radius * squash * math.cos(phi)))
    verts.append((0, 0, radius * squash))
    top = len(verts) - 1
    for s in range(segments):
        faces.append((0, 1 + (s + 1) % segments, 1 + s))
    for r in range(rings - 2):
        for s in range(segments):
            a = 1 + r * segments + s
            b = 1 + r * segments + (s + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    base = 1 + (rings - 2) * segments
    for s in range(segments):
        faces.append((base + s, base + (s + 1) % segments, top))
    mesh = bpy.data.meshes.new("sphere")
    mesh.from_pydata(verts, [], faces)
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new("sphere", mesh)
    _place(obj, (pos[0], pos[1], (pos[2] if len(pos) > 2 else 0.0) + radius * squash))
    return _finish(obj, parent, mat, 0.0)


def roof(parent, size, pos, mat, rise, rot=0.0, thickness=0.07, overhang=0.14, trim="timber_dark"):
    """A pitched roof whose ridge runs along local x, resting on `pos` (centre of the eave line)."""
    holder = group(parent, pos, rot)
    half = size[1] / 2
    pitch = rise / half
    span = half + overhang
    angle = math.degrees(math.atan(pitch))
    length = size[0] + overhang * 2
    for side in (-1, 1):
        slab = box(holder, (length, span * math.sqrt(1 + pitch * pitch), thickness), (0, 0, 0), mat, bevel=0.015)
        slab.location = (0, side * span / 2, rise - pitch * span / 2)
        slab.rotation_euler = (math.radians(-side * angle), 0, 0)
    box(holder, (length + 0.02, 0.1, 0.07), (0, 0, rise - 0.015), trim, bevel=0.015)
    return holder


def gable_house(parent, size, pos, wall, roof_mat, wall_h, rise, rot=0.0, base=None, overhang=0.14):
    """Walls, a filled gable and a roof with the ridge along local x. Returns the holder."""
    holder = group(parent, pos, rot)
    z = 0.0
    if base:
        box(holder, (size[0] + 0.1, size[1] + 0.1, 0.12), (0, 0, 0), base, bevel=0.02)
        z = 0.12
    box(holder, (size[0], size[1], wall_h), (0, 0, z), wall, bevel=0.012)
    prism(holder, (size[0], size[1], rise), (0, 0, z + wall_h - 0.005), wall, bevel=0.0)
    roof(holder, size, (0, 0, z + wall_h), roof_mat, rise, overhang=overhang)
    return holder


def door(parent, pos, rot=0.0, width=0.34, height=0.6, mat="timber_dark", frame="timber_light"):
    """A door on a wall whose outward normal is local +y after `rot`."""
    holder = group(parent, pos, rot)
    box(holder, (width + 0.08, 0.04, height + 0.05), (0, 0, 0), frame, bevel=0.01)
    box(holder, (width, 0.06, height), (0, 0.005, 0), mat, bevel=0.01)
    box(holder, (0.04, 0.08, 0.04), (width * 0.3, 0.01, height * 0.45), "brass", bevel=0.01)
    return holder


def window(parent, pos, rot=0.0, width=0.3, height=0.3, lit=True, frame="timber_light"):
    """A window on a wall whose outward normal is local +y after `rot`."""
    holder = group(parent, pos, rot)
    box(holder, (width + 0.08, 0.04, height + 0.08), (0, 0, -0.04), frame, bevel=0.01)
    glass = ("glass", "plain", 1.2) if lit else "glass_dark"
    box(holder, (width, 0.06, height), (0, 0.005, 0), glass, bevel=0.0)
    box(holder, (0.025, 0.07, height), (0, 0.008, 0), frame, bevel=0.0)
    box(holder, (width, 0.07, 0.025), (0, 0.008, height / 2 - 0.0125), frame, bevel=0.0)
    return holder


def chimney(parent, pos, height, radius=0.11, mat="iron", cap="iron_light"):
    holder = group(parent, pos)
    cyl(holder, radius, height, (0, 0, 0), mat)
    cyl(holder, radius * 1.25, 0.06, (0, 0, height - 0.02), cap)
    cyl(holder, radius * 0.8, 0.01, (0, 0, height + 0.041), "soot")
    return holder


def crate(parent, pos, size=0.26, rot=0.0, mat="timber_light"):
    holder = group(parent, pos, rot)
    box(holder, (size, size, size), (0, 0, 0), (mat, "planks_h"), bevel=0.012)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(holder, (0.035, 0.035, size + 0.01), (sx * size * 0.46, sy * size * 0.46, 0), "timber_dark", bevel=0.006)
    return holder


def barrel(parent, pos, radius=0.12, height=0.3):
    holder = group(parent, pos)
    cyl(holder, radius * 0.86, height * 0.5, (0, 0, 0), "timber", top=radius)
    cyl(holder, radius, height * 0.5, (0, 0, height * 0.5), "timber", top=radius * 0.86)
    for z in (0.14, 0.5, 0.86):
        cyl(holder, radius * (0.93 if z != 0.5 else 1.02), 0.025, (0, 0, height * z - 0.012), "iron")
    return holder


def board_stack(parent, pos, count=4, layers=3, length=0.9, rot=0.0, mat="timber_pale"):
    holder = group(parent, pos, rot)
    width = 0.11
    for layer in range(layers):
        for i in range(count):
            offset = (i - (count - 1) / 2) * (width + 0.012)
            jitter = 0.02 * math.sin(layer * 3.1 + i * 1.7)
            box(holder, (length, width, 0.045), (jitter, offset, layer * 0.052), mat, bevel=0.008)
    return holder


def log_pile(parent, pos, rows=(3, 2, 1), length=1.0, radius=0.1, rot=0.0):
    holder = group(parent, pos, rot)
    for layer, count in enumerate(rows):
        for i in range(count):
            offset = (i - (count - 1) / 2) * radius * 2.05
            log(holder, radius, length * (0.94 + 0.06 * math.sin(i * 2.3 + layer)), (0, offset, layer * radius * 1.74))
    return holder


def sawhorse(parent, pos, rot=0.0, width=0.6, height=0.3):
    holder = group(parent, pos, rot)
    box(holder, (width, 0.07, 0.06), (0, 0, height), "timber", bevel=0.01)
    for sx in (-1, 1):
        for sy in (-1, 1):
            leg = box(holder, (0.045, 0.045, height + 0.02), (sx * width * 0.38, sy * 0.09, 0), "timber_dark", bevel=0.008)
            leg.rotation_euler[0] = math.radians(sy * 16)
    return holder


def fence(parent, start, end, posts=4, height=0.28, mat="timber_gray"):
    sx, sy = start
    ex, ey = end
    length = math.hypot(ex - sx, ey - sy)
    angle = math.degrees(math.atan2(ey - sy, ex - sx))
    holder = group(parent, ((sx + ex) / 2, (sy + ey) / 2, 0), angle)
    for i in range(posts):
        x = -length / 2 + length * i / (posts - 1)
        box(holder, (0.06, 0.06, height), (x, 0, 0), mat, bevel=0.01)
    for z in (0.55, 0.9):
        box(holder, (length, 0.03, 0.045), (0, 0, height * z - 0.03), mat, bevel=0.008)
    return holder


def lamp_post(parent, pos, height=0.9):
    holder = group(parent, pos)
    cyl(holder, 0.03, height, (0, 0, 0), "iron")
    box(holder, (0.12, 0.12, 0.14), (0, 0, height), ("glass", "plain", 2.0), bevel=0.01)
    prism(holder, (0.16, 0.16, 0.07), (0, 0, height + 0.14), "iron", ridge=0.0)
    return holder


# --- Scene, camera and render ------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _materials.clear()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for device in prefs.devices:
            device.use = device.type == "METAL"
        scene.cycles.device = "GPU"
    except Exception:  # CPU rendering gives the same image, only slower.
        scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 3
    scene.cycles.diffuse_bounces = 2
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
    scene.cycles.filter_width = 1.3
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 30
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"

    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (0.62, 0.74, 0.9, 1)
    background.inputs["Strength"].default_value = 0.95
    scene.world = world

    camera_data = bpy.data.cameras.new("iso")
    camera_data.type = "ORTHO"
    camera = bpy.data.objects.new("iso", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    # A 2:1 dimetric view. The camera sits toward tile +x and +y, 30 degrees up.
    distance = 60.0
    elevation = math.radians(30)
    horizontal = distance * math.cos(elevation) / math.sqrt(2)
    camera.location = (horizontal, -horizontal, distance * math.sin(elevation))
    camera.rotation_euler = (math.radians(60), 0, math.radians(45))
    camera_data.clip_start = 1
    camera_data.clip_end = 200

    # The key light is fixed to the camera, so every facing is lit from screen left.
    key = bpy.data.lights.new("key", "SUN")
    key.energy = 3.1
    key.color = (1.0, 0.95, 0.86)
    key.angle = math.radians(7)
    key_obj = bpy.data.objects.new("key", key)
    scene.collection.objects.link(key_obj)
    direction = Vector((-0.34, -0.80, 1.05)).normalized()
    key_obj.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()

    fill = bpy.data.lights.new("fill", "SUN")
    fill.energy = 0.55
    fill.color = (0.86, 0.92, 1.0)
    fill.use_shadow = False
    fill_obj = bpy.data.objects.new("fill", fill)
    scene.collection.objects.link(fill_obj)
    fill_obj.rotation_euler = Vector((0.9, -0.25, 0.5)).normalized().to_track_quat("Z", "Y").to_euler()

    catcher_mesh = bpy.data.meshes.new("catcher")
    catcher_mesh.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
    catcher = bpy.data.objects.new("catcher", catcher_mesh)
    scene.collection.objects.link(catcher)
    catcher.is_shadow_catcher = True
    return scene


def set_frame(scene, width_px, height_px, origin_y_px):
    """Size the frame in pixels and put the asset origin `origin_y_px` from the top, centred in x."""
    camera = scene.camera
    scene.render.resolution_x = width_px
    scene.render.resolution_y = height_px
    scene.render.resolution_percentage = 100
    camera.data.ortho_scale = max(width_px, height_px) / PX_PER_UNIT
    # Shift is in units of the larger sensor dimension.
    camera.data.shift_x = 0.0
    camera.data.shift_y = (height_px / 2 - origin_y_px) / max(width_px, height_px) * -1.0


def set_visible(root, visible):
    stack = [root]
    while stack:
        obj = stack.pop()
        obj.hide_render = not visible
        stack.extend(obj.children)


def render(scene, root, facing_degrees, path, catcher=True):
    root.rotation_euler = (0, 0, -math.radians(facing_degrees))
    bpy.data.objects["catcher"].hide_render = not catcher
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
