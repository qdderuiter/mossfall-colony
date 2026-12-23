"""Rover, haul truck (#325) and depot (#326) in the house style. Front is -Y in Blender (+Z in Godot), ground is Z = 0.
Exported through export_glb.py: `--asset rover,truck,depot`.
"""
import math

import bpy

from building_models import AMBER, BRUSHED, CHARCOAL, CYAN, GLASS, IVORY, ORANGE, Kit

ACROSS = (0, math.pi / 2, 0)  # turns a cylinder's axis to X, the axle direction


class Palette:
    def __init__(self, k):
        self.hull = k.finish("veh_hull", IVORY)
        self.dark = k.finish("veh_dark", CHARCOAL)
        self.steel = k.finish("veh_steel", BRUSHED)
        self.trim = k.finish("paint_veh_trim", ORANGE)
        self.glass = k.mat("veh_glass", GLASS, 0.15, 0.3)
        self.tyre = k.mat("veh_tyre", (0.13, 0.14, 0.16), 0.9)
        self.head = k.mat("emit_headlight", (1.0, 0.93, 0.7), 0.3, emit=2.5)
        self.tail = k.mat("emit_tail", (0.95, 0.25, 0.12), 0.4, emit=1.2)
        self.glow = k.finish("emit_indicator", CYAN)
        self.amber = k.mat("veh_crate", AMBER, 0.6)


def prism(k, name, outline, width, mat, bevel=0.04, x=0.0):
    """A body panel: a side outline of (y, z) points extruded across the X axis."""
    n = len(outline)
    verts = [(x - width / 2, y, z) for y, z in outline] + [(x + width / 2, y, z) for y, z in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return k._finish(mat, name, bevel, None, smooth=False)


def wheel(k, p, tag, loc, r, w):
    axle = k.empty("anim_wheel_" + tag, loc)
    side = 1 if loc[0] > 0 else -1
    k.cyl("tyre_" + tag, r, w, (0, 0, 0), p.tyre, rot=ACROSS, seg=28, bevel=r * 0.14, parent=axle)
    for i in range(12):  # chunky tread blocks, readable while rolling
        a = math.tau * i / 12
        k.box("tread_" + tag, (w * 0.94, r * 0.22, r * 0.09), (0, math.sin(a) * r * 0.99, math.cos(a) * r * 0.99),
              p.tyre, rot=(-a, 0, 0), bevel=0.008, parent=axle)
    k.cyl("rim_" + tag, r * 0.56, 0.05, (side * w * 0.5, 0, 0), p.steel, rot=ACROSS, seg=20, parent=axle)
    k.cyl("hub_" + tag, r * 0.2, 0.08, (side * (w * 0.5 + 0.02), 0, 0), p.trim, rot=ACROSS, seg=12, parent=axle)
    for i in range(3):
        a = math.tau * i / 3
        k.box("spoke_" + tag, (0.03, r * 0.11, r * 0.46), (side * (w * 0.5 + 0.03), math.sin(a) * r * 0.3,
              math.cos(a) * r * 0.3), p.dark, rot=(-a, 0, 0), bevel=0.006, parent=axle)


def fender(k, p, x, y, z, r, w):
    outline = [(y - r - 0.09, z), (y - r * 0.62, z + r * 0.88), (y + r * 0.62, z + r * 0.88), (y + r + 0.09, z),
               (y + r - 0.02, z), (y + r * 0.52, z + r * 0.74), (y - r * 0.52, z + r * 0.74), (y - r + 0.02, z)]
    prism(k, "fender", [(a, b + 0.09) for a, b in outline], w, p.trim, 0.018, x)


def rover(k):
    p = Palette(k)
    r, w = 0.40, 0.30
    k.box("chassis", (1.34, 2.06, 0.2), (0, 0, 0.42), p.dark, bevel=0.05)
    for tag, x, y in (("fl", -0.93, -0.72), ("fr", 0.93, -0.72), ("rl", -0.93, 0.74), ("rr", 0.93, 0.74)):
        wheel(k, p, tag, (x, y, r), r, w)
        fender(k, p, x * 0.98, y, r, r, 0.36)
        k.beam("axle", (x * 0.62, y, r), (x * 0.86, y, r), 0.075, p.steel)
    # sloped nose, cockpit tub and flat rear deck
    prism(k, "nose", [(-1.12, 0.48), (-1.12, 0.70), (-0.86, 0.88), (-0.42, 0.94), (-0.42, 0.48)], 1.30, p.hull, 0.05)
    for x in (-0.6, 0.6):
        k.box("cockpit_side", (0.14, 0.82, 0.40), (x, -0.02, 0.70), p.hull, bevel=0.04)
        k.box("side_stripe", (0.03, 0.80, 0.09), (x * 1.13, -0.02, 0.70), p.trim, bevel=0.006)
    k.box("floor", (1.06, 0.82, 0.08), (0, -0.02, 0.54), p.dark)
    k.box("bulkhead", (1.34, 0.16, 0.50), (0, 0.46, 0.76), p.hull, bevel=0.04)
    for x in (-0.27, 0.27):
        k.box("seat", (0.36, 0.34, 0.12), (x, 0.14, 0.66), p.dark, bevel=0.04)
        k.box("seat_back", (0.36, 0.11, 0.46), (x, 0.34, 0.86), p.dark, bevel=0.045)
    k.box("dash", (1.06, 0.14, 0.16), (0, -0.40, 0.90), p.dark, bevel=0.04)
    k.box("screen", (0.26, 0.04, 0.09), (-0.27, -0.33, 0.93), p.glow, rot=(-0.4, 0, 0), bevel=0.006)
    k.cyl("steering", 0.13, 0.035, (-0.27, -0.24, 0.98), p.steel, rot=(math.radians(62), 0, 0), seg=20)
    prism(k, "windscreen", [(-0.50, 0.98), (-0.44, 0.98), (-0.29, 1.36), (-0.35, 1.36)], 1.06, p.glass, 0.008)
    # roll bar with a light bar over the cab
    for x in (-0.58, 0.58):
        k.beam("screen_post", (x, -0.47, 0.90), (x, -0.31, 1.40), 0.035, p.dark)
        k.beam("roll_post", (x, 0.46, 0.96), (x, 0.40, 1.50), 0.05, p.dark)
        k.beam("roof_rail", (x, -0.31, 1.40), (x, 0.40, 1.50), 0.04, p.dark)
    k.box("roof", (1.28, 0.66, 0.09), (0, 0.06, 1.51), p.trim, rot=(math.radians(8), 0, 0), bevel=0.035)
    k.box("roof_panel", (0.9, 0.40, 0.03), (0, 0.08, 1.56), p.dark, rot=(math.radians(8), 0, 0), bevel=0.01)
    # cargo bed with rails and load
    k.box("bed_floor", (1.30, 0.56, 0.08), (0, 0.80, 0.62), p.steel)
    for x in (-0.64, 0.64):
        k.box("bed_side", (0.09, 0.58, 0.26), (x, 0.80, 0.77), p.hull, bevel=0.025)
    k.box("tailgate", (1.36, 0.09, 0.26), (0, 1.09, 0.77), p.hull, bevel=0.025)
    k.box("crate", (0.46, 0.38, 0.30), (-0.27, 0.79, 0.81), p.amber, bevel=0.035)
    k.box("crate_band", (0.10, 0.40, 0.32), (-0.27, 0.79, 0.81), p.dark, bevel=0.01)
    k.cyl("canister", 0.14, 0.40, (0.33, 0.79, 0.86), p.trim, seg=20, bevel=0.03)
    k.cyl("canister_cap", 0.05, 0.07, (0.33, 0.79, 1.09), p.dark, seg=12)
    # lamps, bumper, antenna
    k.box("bumper", (1.40, 0.14, 0.16), (0, -1.14, 0.44), p.dark, bevel=0.045)
    for x in (-0.44, 0.44):
        k.box("lamp_housing", (0.30, 0.10, 0.19), (x, -1.12, 0.66), p.dark, bevel=0.035)
        k.box("headlight", (0.22, 0.04, 0.11), (x, -1.17, 0.66), p.head, bevel=0.012)
        k.box("tail_lamp", (0.15, 0.04, 0.09), (x, 1.14, 0.78), p.tail, bevel=0.01)
    k.beam("antenna", (0.58, 0.46, 1.0), (0.64, 0.62, 1.95), 0.014, p.steel)
    k.sphere("antenna_tip", 0.045, (0.64, 0.62, 1.96), p.glow, seg=12)
    k.empty("lamp_head", (0, -1.22, 0.66))


def truck(k):
    p = Palette(k)
    r, w = 0.21, 0.17
    k.box("chassis", (0.56, 1.84, 0.13), (0, 0, 0.29), p.dark, bevel=0.03)
    for tag, x, y in (("fl", -0.43, -0.60), ("fr", 0.43, -0.60), ("rl", -0.43, 0.56), ("rr", 0.43, 0.56)):
        wheel(k, p, tag, (x, y, r), r, w)
        fender(k, p, x, y, r, r, 0.21)
    prism(k, "cab", [(-0.93, 0.36), (-0.93, 0.66), (-0.82, 1.00), (-0.34, 1.02), (-0.34, 0.36)], 0.84, p.hull, 0.055)
    prism(k, "windscreen", [(-0.945, 0.68), (-0.92, 0.66), (-0.822, 0.955), (-0.847, 0.965)], 0.68, p.glass, 0.006)
    for x in (-0.425, 0.425):
        k.box("side_window", (0.025, 0.28, 0.22), (x, -0.58, 0.80), p.glass, bevel=0.008)
        k.box("cab_stripe", (0.025, 0.54, 0.075), (x, -0.62, 0.55), p.trim, bevel=0.006)
        k.beam("mirror_arm", (x, -0.88, 0.76), (x * 1.24, -0.91, 0.80), 0.014, p.dark)
        k.box("mirror", (0.05, 0.04, 0.14), (x * 1.26, -0.91, 0.81), p.dark, bevel=0.012)
    k.box("roof", (0.86, 0.46, 0.07), (0, -0.57, 1.05), p.trim, bevel=0.028)
    k.cyl("beacon", 0.065, 0.08, (0, -0.50, 1.12), p.amber, seg=16, bevel=0.02)
    k.box("bumper", (0.90, 0.11, 0.12), (0, -0.95, 0.33), p.dark, bevel=0.035)
    k.box("grille", (0.34, 0.03, 0.12), (0, -0.945, 0.50), p.dark, bevel=0.01)
    for x in (-0.30, 0.30):
        k.box("headlight", (0.13, 0.035, 0.09), (x, -0.945, 0.51), p.head, bevel=0.012)
        k.box("tail_lamp", (0.11, 0.035, 0.07), (x, 0.935, 0.36), p.tail, bevel=0.008)
    k.box("bed_floor", (0.92, 1.18, 0.09), (0, 0.33, 0.49), p.steel, bevel=0.02)
    k.box("headboard", (0.92, 0.08, 0.42), (0, -0.25, 0.73), p.dark, bevel=0.025)
    for x in (-0.44, 0.44):
        k.box("bed_side", (0.06, 1.14, 0.19), (x, 0.35, 0.62), p.hull, bevel=0.018)
        for y in (-0.05, 0.35, 0.75):
            k.box("stake", (0.085, 0.07, 0.25), (x, y, 0.64), p.dark, bevel=0.012)
    k.box("tailgate", (0.92, 0.06, 0.19), (0, 0.91, 0.62), p.hull, bevel=0.018)
    cargo = k.empty("cargo", (0, 0, 0))
    for size, at, mat in (((0.36, 0.44, 0.34), (-0.20, 0.00, 0.71), p.amber), ((0.36, 0.44, 0.26), (0.20, 0.00, 0.67), p.hull),
                          ((0.70, 0.46, 0.40), (0, 0.56, 0.74), p.trim)):
        k.box("crate", size, at, mat, bevel=0.035, parent=cargo)
        k.box("strap", (0.07, size[1] + 0.02, size[2] + 0.02), at, p.dark, bevel=0.008, parent=cargo)
    k.empty("lamp_head", (0, -1.0, 0.51))


def depot(k):
    p = Palette(k)
    paving = k.mat("depot_paving", (0.55, 0.53, 0.50), 0.85)
    k.box("plinth", (2.86, 2.86, 0.08), (0, 0, 0.04), p.dark, bevel=0.025)
    k.box("yard", (2.70, 2.70, 0.05), (0, 0, 0.095), paving, bevel=0.015)
    # loading hall with a shallow pitched roof, ridge running left to right
    k.box("hall", (2.40, 1.16, 1.02), (0, 0.70, 0.62), p.hull, bevel=0.05)
    prism(k, "gable", [(0.12, 1.12), (0.70, 1.46), (1.28, 1.12)], 2.40, p.hull, 0.02)
    for sign in (-1, 1):
        prism(k, "roof", [(0.70, 1.48), (0.70, 1.56), (0.70 + sign * 0.70, 1.17), (0.70 + sign * 0.70, 1.09)],
              2.52, p.hull, 0.02)
        for x in (-1.28, 1.28):
            prism(k, "verge", [(0.70, 1.49), (0.70, 1.58), (0.70 + sign * 0.72, 1.18), (0.70 + sign * 0.72, 1.09)],
                  0.09, p.dark, 0.015, x)
        for x in (-0.82, 0.0, 0.82):
            k.box("skylight", (0.46, 0.30, 0.035), (x, 0.70 + sign * 0.33, 1.385), p.glass,
                  rot=(-sign * math.atan2(0.39, 0.70), 0, 0), bevel=0.01)
    k.cyl("ridge", 0.055, 2.62, (0, 0.70, 1.55), p.trim, rot=ACROSS, seg=12)
    for x in (-1.21, 1.21):
        for y in (0.14, 1.27):
            k.box("corner", (0.13, 0.13, 1.08), (x, y, 0.64), p.dark, bevel=0.03)
    # two roller doors at a raised dock
    k.box("dock", (2.30, 0.34, 0.20), (0, -0.02, 0.22), p.steel, bevel=0.025)
    for x in (-0.60, 0.60):
        k.box("door_frame", (0.94, 0.07, 0.86), (x, 0.11, 0.74), p.dark, bevel=0.022)
        for i in range(7):
            k.box("slat", (0.80, 0.045, 0.085), (x, 0.065, 0.385 + i * 0.104), p.steel, bevel=0.014)
        k.box("door_lamp", (0.26, 0.07, 0.07), (x, 0.07, 1.22), p.glow, bevel=0.018)
        for bx in (-0.30, 0.30):
            k.box("bumper", (0.11, 0.09, 0.19), (x + bx, -0.21, 0.23), p.tyre, bevel=0.025)
    prism(k, "awning", [(0.14, 1.40), (0.14, 1.34), (-0.30, 1.25), (-0.30, 1.31)], 2.30, p.trim, 0.018)
    for x in (-1.12, 0.0, 1.12):
        k.beam("awning_brace", (x, 0.13, 1.12), (x, -0.24, 1.26), 0.022, p.dark)
    # roof vent, side window, wall pipe
    k.cyl("vent", 0.14, 0.30, (0.92, 1.02, 1.42), p.steel, seg=20)
    k.cyl("vent_hat", 0.19, 0.07, (0.92, 1.02, 1.60), p.dark, seg=20, bevel=0.02)
    for x in (-1.205, 1.205):
        k.box("window_frame", (0.05, 0.44, 0.34), (x, 0.70, 0.82), p.dark, bevel=0.015)
        k.box("window", (0.06, 0.36, 0.26), (x, 0.70, 0.82), p.glass, bevel=0.008)
    # yard: lane markings, bollards, stacked goods, lamp mast
    for x in (-1.14, -0.06, 0.06, 1.14):
        k.box("lane", (0.05, 0.92, 0.012), (x, -0.74, 0.126), p.trim, bevel=0)
    for x in (-1.27, 1.27):
        k.cyl("bollard", 0.07, 0.40, (x, -1.25, 0.32), p.trim, seg=16, bevel=0.025)
        k.cyl("bollard_cap", 0.078, 0.07, (x, -1.25, 0.50), p.dark, seg=16, bevel=0.015)
    k.box("pallet", (0.54, 0.44, 0.07), (-0.90, -0.78, 0.16), p.dark, bevel=0.012)
    k.box("goods", (0.46, 0.38, 0.30), (-0.90, -0.78, 0.35), p.amber, bevel=0.035)
    k.box("goods_top", (0.30, 0.28, 0.22), (-0.95, -0.76, 0.61), p.hull, bevel=0.03)
    k.cyl("drum", 0.15, 0.36, (0.90, -0.68, 0.30), p.trim, seg=20, bevel=0.03)
    k.cyl("drum", 0.15, 0.36, (1.05, -0.96, 0.30), p.steel, seg=20, bevel=0.03)
    k.empty("lamp_yard", (0, -0.45, 1.2))


def merge(k):
    """One mesh per (moving part, material), so a model costs a few draw calls instead of a hundred."""
    groups = {}
    for o in [o for o in k.objs if o.type == "MESH"]:
        groups.setdefault((o.parent, o.data.materials[0].name), []).append(o)
    for parts in groups.values():
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            for md in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=md.name)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        for o in parts[1:]:
            k.objs.remove(o)


BUILDERS = {"rover": rover, "truck": truck, "depot": depot}


def export(name, path, export_fn):
    kit = Kit()
    BUILDERS[name](kit)
    merge(kit)
    export_fn(kit.objs, path)
