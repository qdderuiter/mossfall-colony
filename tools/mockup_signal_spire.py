"""Render the three #1201 design sheets. No model export or game changes.

powershell -NoProfile -File tools/local-compute.ps1 -Label "spire concepts" -Exe blender -ArgList "-b --python-exit-code 1 -P tools/mockup_signal_spire.py"
Each sheet reads left to right: wreck, repaired foundation, 16 parts and 33 parts.
"""
from math import cos, sin, pi, radians, tau
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/art-direction/mockups"
SOURCE = ROOT / "assets/models/buildings/signal_spire.glb"
sys.path.insert(0, str(ROOT / "tools/blender"))
from building_models import CYAN, Kit

PITCH = radians(48)  # CameraRig, looking from Blender -Y
SPACING = 5.35
WIDTH, HEIGHT = 2140, 665
CORNERS = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
LEVELS = [0.30, 1.50, 2.70, 3.80, 4.90]  # _signal_spire's joints
WRECK, BASE, HALF, FULL = -1, 0, 16, 33


def polar(r, angle, z):
    return Vector((r * cos(angle), r * sin(angle), z))


def mesh(name, geometry, material, bevel=0):
    data = bpy.data.meshes.new(name)
    if isinstance(geometry, bmesh.types.BMesh):
        geometry.to_mesh(data)
        geometry.free()
    else:
        verts, faces = geometry
        data.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    data.materials.append(material)
    if bevel:
        edge = obj.modifiers.new("Painted edges", "BEVEL")
        edge.width = bevel
        edge.segments = 3
        edge.harden_normals = True
        obj.modifiers.new("Flat faces", "WEIGHTED_NORMAL")
    return obj


def bar(a, b, width, material, depth=None):
    a, b = Vector(a), Vector(b)
    body = bmesh.new()
    bmesh.ops.create_cube(body, size=1)
    bmesh.ops.scale(body, vec=(width, depth or width, (b - a).length), verts=body.verts[:])
    obj = mesh("rail", body, material, min(width * .18, .026))
    obj.location = (a + b) / 2
    obj.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return obj


def pipe(a, b, r, material, sides=16, end=None):
    a, b = Vector(a), Vector(b)
    body = bmesh.new()
    bmesh.ops.create_cone(body, cap_ends=True, segments=sides, radius1=r, radius2=end or r, depth=(b - a).length)
    obj = mesh("sleeve", body, material, min(r * .17, .018))
    obj.location = (a + b) / 2
    obj.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return obj


def hub(lo, hi, r, material, end=None):
    return pipe((0, 0, lo), (0, 0, hi), r, material, 32, end)


def sector(inner, outer, start, stop, lo, hi, material, lean=0):
    """Solid curved armour. The top can rake inwards towards the mast."""
    steps = max(3, round((stop - start) * 12))
    vertices, faces = [], []
    for i in range(steps + 1):
        angle = start + (stop - start) * i / steps
        for r, z in ((inner, lo), (outer, lo), (outer - lean, hi), (inner - lean, hi)):
            vertices.append(polar(r, angle, z))
        if i:
            for j in range(4):
                a, b = 4 * (i - 1) + j, 4 * (i - 1) + (j + 1) % 4
                faces.append((a, a + 4, b + 4, b))
    faces.extend([(0, 1, 2, 3), tuple(range(4 * steps + 3, 4 * steps - 1, -1))])
    return mesh("cast segment", (vertices, faces), material, .016)


def cable(points, r, material):
    path = bpy.data.curves.new("torn lead", "CURVE")
    path.dimensions = "3D"
    path.bevel_depth = r
    path.bevel_resolution = 2
    path.resolution_u = 8
    path.use_fill_caps = True
    spline = path.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for knot, co in zip(spline.bezier_points, points):
        knot.co = co
        knot.handle_left_type = knot.handle_right_type = "AUTO"
    obj = bpy.data.objects.new("lead", path)
    bpy.context.collection.objects.link(obj)
    path.materials.append(material)


def joint(index, height):
    x, y = CORNERS[index % 4]
    # The asset's legs converge from a 2.70 m square to the 0.64 m lens platform.
    half = 1.35 - 1.03 * (height - LEVELS[0]) / (LEVELS[-1] - LEVELS[0])
    return Vector((x * half, y * half, height))


def original(name):
    source = bpy.data.objects[name]
    obj = source.copy()
    obj.parent = None
    obj.matrix_world = source.matrix_world
    bpy.context.collection.objects.link(obj)
    return obj


def foundation(option, broken):
    original("plinth")
    original("plinth_top")
    for i, (x, y) in enumerate(CORNERS):
        foot = Vector((1.47 * x, 1.47 * y, 0))
        pipe(foot, foot + Vector((0, 0, .21)), .37, dark, 8)
        original("foot%d" % i)
        cap = original("foot_cap%d" % i)
        if broken and i in (0, 2):
            # The GLB bakes each foot's offset into its vertices. Tilt around the cap itself.
            pivot = foot + Vector((0, 0, .63))
            tilt = Euler((x * .27, -.33, y * .44)).to_matrix().to_4x4()
            displaced = pivot + Vector((.08, 0, .04))
            cap.matrix_world = Matrix.Translation(displaced) @ tilt @ Matrix.Translation(-pivot) @ cap.matrix_world
        else:
            bolt = foot + Vector((x * .15, y * .15, .66))
            pipe(bolt, bolt + Vector((0, 0, .04)), .055, dark, 6)
        socket = joint(i, .66)
        pipe(socket, joint(i, .76), .165, dark, 8)
        pipe(joint(i, .755), joint(i, .775), .106, steel if not broken else rubber, 8)
        angle = i * pi / 2
        for side in (-1, 1):
            a = angle + side * .49
            pipe(polar(1.93, a, .15), polar(1.93, a, .21), .062, steel, 6)
        sector(1.79, 2.025, angle - .37, angle + .37, .154, .22, steel)
        sector(1.84, 1.97, angle - .16, angle + .16, .218, .24, orange)
    hub(.225, .35, .71, steel)
    hub(.345, .40, .59, rubber)
    if option == "fallen-halo":
        for i in range(8):
            a = i * pi / 4
            if broken and i in (2, 7):
                continue
            hatch = sector(.78, 1.64, a - .36, a + .36, .235, .31, ivory if i % 2 else steel)
            if broken and i == 5:
                hatch.rotation_euler = (-.14, .09, -.13)
            if not i % 2:
                for offset in (-.15, -.05, .05, .15):
                    sector(1.05, 1.48, a + offset - .024, a + offset + .024, .305, .332, dark)
    elif option == "split-gantry":
        for x in (-1, 1):
            for y in (-1, 1):
                bar((x * .32, y * .21, .29), (x * 1.39, y * 1.36, .29), .28, steel, .14)
                p = Vector((x * 1.29, y * 1.29, .72))
                axle = Vector((.24, 0, 0))
                pipe(p - axle, p + axle, .165, steel)
                for side in (-1, 1):
                    pin = axle * side
                    pipe(p + pin, p + pin * 1.19, .115, orange, 8)
                    pipe(p + pin * 1.18, p + pin * 1.30, .06, dark, 6)
                bar((x * .97, y * .94, .36), p, .23, ivory)
                bar((x * .54, y * .41, .36), (x * .87, y * .77, .36), .16, dark, .055)
            for i in range(5):
                bar((x * 1.07, i * .15 - .3, .26), (x * 1.51, i * .15 - .3, .26), .09, steel)
        for angle in (-pi / 2, pi / 2):
            sector(1.34, 1.67, angle - .51, angle + .51, .23, .30, steel)
            sector(1.39, 1.62, angle - .41, angle + .41, .294, .32, dark)
            for step in range(-2, 3):
                a = angle + .14 * step
                bar(polar(1.41, a, .327), polar(1.61, a + .047, .327), .072, orange)
    else:
        for i in range(12):
            a = i * pi / 6
            if broken and i in (1, 2, 7):
                continue
            plate = sector(1.20, 1.68, a - .24, a + .24, .24, .42, ivory, .13)
            if broken:
                plate.rotation_euler = (.09 * cos(3 * a), -.11 * sin(2 * a), .05)
                plate.location.z += .08
            elif i % 3 == 0:
                sector(1.17, 1.46, a - .12, a + .12, .413, .445, steel)
                pipe(polar(1.31, a, .44), polar(1.31, a, .475), .075, dark, 6)
        sector(.82, 1.0, 0, tau - .01, .24, .35, orange)


def receiver(option):
    original("core")
    original("door")
    original("core_lamp")
    hub(.39, .49, .47, ivory, .38)
    hub(1.12, 1.23, .36, dark)
    hub(1.22, 1.31, .315, orange)
    hub(1.30, 1.325, .215, rubber)
    hub(1.324, 1.35, .158, steel)
    hub(1.349, 1.36, .116, dark)
    for side in (-1, 1):
        a = side * pi / 2 - pi / 2
        sector(.28, .40, a - .63, a + .63, .49, 1.09, ivory)
        sector(.40, .426, a - .52, a + .52, .86, .945, cyan)
    if option == "split-gantry":
        for x in (-1, 1):
            cable([(x * .32, 0, .7), (x * .65, .12, .37), (x * 1.17, .85, .39),
                   (x * 1.30, 1.28, .58)], .055, rubber)
    if option == "iris":
        for i in range(6):
            a = i * pi / 3
            sector(.67, .92, a - .43, a + .43, .34, .84, steel, .21)
            sector(.69, .94, a - .43, a + .43, .50, .79, ivory, .145)


def construction(option, parts):
    """The three installation orders leave different outlines at part 16."""
    if parts == BASE:
        return
    heights = {"fallen-halo": [2.7] * 4, "split-gantry": [1.5, 1.5, 3.8, 3.8], "iris": [1.5] * 4}
    tops = heights[option] if parts == HALF else [4.9] * 4
    if parts == FULL:
        for obj in source_meshes:
            if obj.name.startswith(("leg", "brace", "frame", "mast", "ring", "lens", "platform", "cradle")):
                original(obj.name)
    else:
        mast = {"fallen-halo": 2.86, "split-gantry": 2.35, "iris": 4.0}[option]
        hub(1.25, mast, .10, steel)
        hub(mast - .17, mast, .15, orange)
        hub(mast, mast + .025, .09, dark)
        for i, top in enumerate(tops):
            pipe(joint(i, .67), joint(i, top), .07, steel)
            for lo, hi in zip(LEVELS, LEVELS[1:]):
                if hi <= min(top, tops[(i + 1) % 4]):
                    pipe(joint(i, hi), joint(i + 1, hi), .045, steel)
                    pipe(joint(i, lo), joint(i + 1, hi), .036, dark)
        if option == "split-gantry":
            for i in (0, 1):
                bar(joint(i, 1.5), joint(3 - i, 2.7), .085, steel)
    for i, top in enumerate(tops):
        for level in LEVELS[1:-1]:
            if level <= top:
                pipe(joint(i, level - .115), joint(i, level + .065), .115, orange, 8)
                pipe(joint(i, level + .06), joint(i, level + .105), .10, dark, 8)
        if option == "split-gantry":
            bar(joint(i, .81), joint(i, 1.33), .19, ivory)
    if option == "iris":
        hub(1.31, 2.08, .235, ivory, .185)
        hub(2.07, 2.24, .235, dark)
        hub(2.23, 3.21, .16, steel)
        hub(3.12, 3.26, .19, orange)
        for i in range(4):
            bar(joint(i, 1.5), polar(.18, (i - 1.5) * pi / 2, 2.15), .10, steel)


def torn_tube(start, bend, tip):
    """Kinked box section with a split lip and a hollow, dark cut end."""
    start, bend, tip = map(Vector, (start, bend, tip))
    bar(start, bend, .16, steel)
    axis = (tip - bend).normalized()
    bar(bend - axis * .05, tip, .16, steel)
    pipe(bend - axis * .085, bend + axis * .075, .14, dark, 8)
    pipe(bend + axis * .04, bend + axis * .095, .145, orange, 8)
    cross = axis.to_track_quat("Z", "Y")
    for x, y, length in ((1, 0, .20), (-1, 0, .08), (0, 1, .14)):
        offset = cross @ Vector((x * .066, y * .066, 0))
        bar(tip + offset, tip + offset * 1.65 + length * axis, .042, steel, .095)
    pipe(tip, tip + .012 * axis, .076, rubber, 8)


def hoop(centre, angles, start, stop):
    """A salvaged length of the orange rotor with its ferrules and snapped spokes."""
    rotation = Euler(angles).to_matrix()

    def point(r, a):
        return Vector(centre) + rotation @ polar(r, a, 0)

    count = round((stop - start) * 4)
    cable([point(.95, start + (stop - start) * i / count) for i in range(count + 1)], .078, orange)
    for angle in (start, stop):
        pipe(point(.95, angle - .053), point(.95, angle + .053), .092, dark, 12)
    for i in range(4):
        a = i * pi / 2
        if start < a < stop:
            pipe(point(.95, a - .097), point(.95, a + .097), .125, ivory, 12)
            bar(point(.95, a), point(.45, a + .11), .066, dark)


def fallen_halo():
    # A bent lower bay carries the weight of the fallen rotor.
    torn_tube(joint(0, .66), (-1.18, -.82, 1.26), (-.34, -.48, .85))
    torn_tube(joint(1, .66), (.79, -1.14, .51), (.15, -1.36, .44))
    torn_tube(joint(2, .66), (1.11, 1.04, 1.54), (1.56, .56, 1.77))
    torn_tube(joint(3, .66), (-1.07, 1.35, 1.26), (-1.43, 1.54, 1.59))
    truss([(-1.22, -.8, 1.2), (-.23, -.41, .61), (1.24, .26, .44)],
          [(-1.07, 1.35, 1.26), (-.1, .81, .92), (1.12, 1.04, 1.52)])
    cable([(-1.07, 1.3, 1.23), (-1.51, .38, .56), (-.89, -.41, .50), (.1, -.4, .44)], .05, rubber)
    hoop((.13, -.03, 1.20), (.54, .24, -.25), -.54, 4.05)
    hoop((.14, -.19, .54), (-.04, -.12, -.46), 4.43, 5.41)
    pipe((.06, .12, .39), (.64, -.42, .65), .29, dark, 12, .22)
    pipe((.61, -.39, .64), (.76, -.54, .69), .27, steel, 8)
    pipe((.74, -.51, .68), (1.19, -.94, .46), .24, glass, 6, .042)


def truss(lower, upper):
    for a, b in zip(lower, upper):
        bar(a, b, .077, dark)
    for i in range(len(lower) - 1):
        for rail in (lower, upper):
            bar(rail[i], rail[i + 1], .126, steel)
        bar(lower[i], upper[i + 1], .08, dark)


def split_gantry():
    truss([joint(3, .70), (-1.5, 1.08, 1.83), (-1.93, .76, 2.71)],
          [joint(0, .70), (-1.46, -.81, 1.64), (-1.72, -.49, 2.48)])
    torn_tube((-1.93, .76, 2.71), (-1.04, .8, 2.66), (-.78, .65, 2.08))
    torn_tube((-1.72, -.49, 2.48), (-1.06, -.46, 2.26), (-.55, -.67, 2.4))
    torn_tube(joint(2, .68), (1.46, .78, .95), (1.19, .11, .52))
    torn_tube(joint(1, .68), (1.66, -.91, 1.11), (1.69, -.24, .71))
    for x, z in ((-.79, 2.16), (-1.16, 2.64)):
        cable([(x, .72, z), (x + .42, .51, .91), (.34, .27, .49), (.47, -.52, .45)], .045, rubber)
    cable([(-.56, -.67, 2.4), (-.25, -.59, 1.76), (.28, -.66, 1.61), (.47, -.72, 1.21)], .036, orange)
    for foot, knee in ((joint(0, .7), Vector((-1.46, -.81, 1.64))),
                       (joint(3, .7), Vector((-1.5, 1.08, 1.83)))):
        bar(foot.lerp(knee, .11), foot.lerp(knee, .6), .19, ivory)
        pipe(foot.lerp(knee, .62), foot.lerp(knee, .74), .134, orange, 8)
    hoop((.66, -.13, .66), (.28, .04, .07), -1.49, 2.54)
    hoop((-.35, .01, .82), (-.16, .60, .12), 2.74, 4.57)
    pipe((0, 0, .36), (.52, -.53, .83), .35, ivory, 12, .26)
    pipe((.52, -.53, .83), (.59, -.60, .90), .30, dark, 12)
    pipe((.59, -.60, .90), (.63, -.64, .94), .186, rubber, 12)


def iris():
    # The mast has punched through its segmented seat, lifting three petals clear.
    hub(.38, .51, .65, dark)
    hub(.51, .54, .46, rubber)
    for i, tilt in enumerate((.52, .80, 1.22, .62, .28, .36, .90, .32)):
        a = i * pi / 4
        rotation = Euler((0, -tilt, a)).to_matrix()
        hinge = polar(.90, a, .46)
        for start, stop, lo, hi, mat in ((0, .74, 0, .16, steel), (.1, .56, .14, .23, ivory),
                                         (.56, .69, .14, .22, orange)):
            panel = sector(.67 + start, .67 + stop, -.265, .265, lo, hi, mat)
            panel.rotation_euler = rotation.to_euler()
            panel.location = hinge - rotation @ Vector((.67, 0, 0))
    torn_tube(joint(3, .67), (-1.45, .78, .58), (-1.79, .29, .79))
    torn_tube(joint(1, .67), (.99, -1.41, .94), (.76, -1.64, .66))
    torn_tube((0, 0, .51), (-.31, .03, 1.27), (-.65, -.19, 1.42))
    hoop((.12, .04, 1.16), (.08, -.38, .21), -.75, 1.41)
    bar((.99, .28, 1.50), (.53, .32, .76), .08, dark)
    hoop((-.22, .02, .77), (-.42, .2, -.24), 3.61, 5.24)
    cable([(.12, -.13, .53), (.23, .63, 1.19), (.71, .59, 1.35), (1.08, .27, .84)], .054, rubber)


def studio(scene, path):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 20
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = str(path)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("daylight")
    scene.world.color = (.88, 1.02, 1.24)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, -.006))
    bpy.context.object.data.materials.append(kit.mat("studio", (.89, .92, .95), .94))
    bpy.ops.object.light_add(type="SUN", rotation=(.49, -.30, -.10))
    sun = bpy.context.object.data
    sun.energy = 3.25
    sun.angle = radians(24)
    sun.color = (1, .92, .81)
    bpy.ops.object.camera_add(rotation=(pi / 2 - PITCH, 0, 0))
    scene.camera = camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = SPACING * 4
    camera.location = (0, -40 * cos(PITCH), 1.76 + 40 * sin(PITCH))


def sheet(option, wreck):
    for column, parts in enumerate((WRECK, BASE, HALF, FULL)):
        before = set(bpy.context.scene.objects)
        foundation(option, parts == WRECK)
        if parts == WRECK:
            wreck()
        else:
            receiver(option)
            construction(option, parts)
        for obj in set(bpy.context.scene.objects) - before:
            obj.location.x += (column - 1.5) * SPACING
    studio(bpy.context.scene, OUT / f"1201-{option}.png")
    bpy.ops.render.render(write_still=True)


for option, wreck in (("fallen-halo", fallen_halo), ("split-gantry", split_gantry), ("iris", iris)):
    kit = Kit()
    bpy.ops.import_scene.gltf(filepath=str(SOURCE))
    source_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    # Keep the actual exported meshes as templates, including the ring's parent transform.
    for obj in source_meshes:
        for collection in obj.users_collection:
            collection.objects.unlink(obj)
    ivory, dark, steel, orange = [bpy.data.materials[name] for name in
                                  ("spire_hull", "spire_dark", "spire_steel", "paint_spire_trim")]
    rubber = kit.mat("cut ends", (.14, .18, .22), .8)
    glass = kit.mat("unlit lens", (.67, .38, .13), .24)
    cyan = kit.finish("powered", CYAN)
    sheet(option, wreck)
