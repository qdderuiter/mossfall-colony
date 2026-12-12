"""Colonist sprite generator (Blender 4.2+ / 5.x, Cycles).

Builds a detailed space-suited colonist from primitives in its own scene
("ColonistSprites"), then renders it from the game's fixed 3/4 top-down camera:
8 facing directions x (1 idle + 8 walk) frames, 256 px cells.

Two images per frame:
  color  - the shaded sprite. Suit parts are rendered in neutral light grey.
  mask   - flat colors saying which pixels may be recolored in game:
           R = suit, G = visor, B = accent trim and lights.
The game multiplies the grey parts by the chosen preset's suit/accent colors
(see scripts/player/colonist.gdshader), so one render serves every preset.

Usage inside Blender (e.g. from the Scripting tab or the MCP add-on):
    exec(open(r"<path>/colonist_sprites.py").read())
    build()
    render_preview(r"C:/out/preview.png")
    for d in range(8): render_direction(d, r"C:/out/frames")
Frames are written as frames/color_d{dir}_f{frame}.png and mask_d..._f....png;
tools/blender/pack_sheets.py turns them into the two sprite sheets.
Rendering uses half the CPU threads so the PC stays usable.
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler

SCENE = "ColonistSprites"
CELL = 256
DIRS = 8
WALK_FRAMES = 8
CAM_PITCH = 42.0  # degrees away from straight down
ORTHO = 2.35      # metres visible across a cell
SAMPLES = 96
MASK_SAMPLES = 16

MASK_SUIT = (1.0, 0.0, 0.0)
MASK_VISOR = (0.0, 1.0, 0.0)
MASK_ACCENT = (0.0, 0.0, 1.0)
MASK_NONE = (0.0, 0.0, 0.0)

S = {}  # live handles: scene, root, pivots, materials


# ---------------------------------------------------------------- materials

def _inp(node, *names):
    for n in names:
        if n in node.inputs:
            return node.inputs[n]
    return None


def _mat(name, base, rough, metal=0.0, coat=0.0, emit=0.0, bump=0.0, mask=MASK_NONE, bump_scale=60.0, grime=0.0):
    m = bpy.data.materials.get("col_" + name) or bpy.data.materials.new("col_" + name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (*base, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if coat:
        _inp(b, "Coat Weight", "Clearcoat").default_value = coat
        c = _inp(b, "Coat Roughness", "Clearcoat Roughness")
        if c:
            c.default_value = 0.08
    if emit:
        _inp(b, "Emission Color", "Emission").default_value = (*base, 1.0)
        _inp(b, "Emission Strength").default_value = emit
    if bump:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = bump_scale
        nz.inputs["Detail"].default_value = 6.0
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump
        bp.inputs["Distance"].default_value = 0.02
        nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    if grime:
        # Darken creases with ambient occlusion so folds and joints read as worn fabric.
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = 0.06
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["To Min"].default_value = 1.0 - grime
        nt.links.new(ao.outputs["AO"], mr.inputs["Value"])
        vm = nt.nodes.new("ShaderNodeVectorMath")
        vm.operation = "MULTIPLY"
        vm.inputs[0].default_value = base
        nt.links.new(mr.outputs["Result"], vm.inputs[1])
        nt.links.new(vm.outputs["Vector"], b.inputs["Base Color"])
    nt.links.new(b.outputs[0], out.inputs[0])
    m["mask"] = list(mask)
    return m


def _mask_mat(color):
    name = "colmask_%d%d%d" % tuple(int(c) for c in color)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = (*color, 1.0)
    e.inputs["Strength"].default_value = 1.0
    nt.links.new(e.outputs[0], out.inputs[0])
    return m


def _materials():
    grey = (0.78, 0.78, 0.78)
    return {
        "fabric": _mat("fabric", grey, 0.78, bump=0.25, mask=MASK_SUIT, grime=0.45),
        "seam": _mat("seam", (0.42, 0.42, 0.42), 0.8, bump=0.3, mask=MASK_SUIT, grime=0.4),
        "shell": _mat("shell", grey, 0.22, coat=0.8, mask=MASK_SUIT),
        "accent": _mat("accent", (0.8, 0.8, 0.8), 0.35, coat=0.3, mask=MASK_ACCENT),
        "glow": _mat("glow", (0.9, 0.9, 0.9), 0.3, emit=6.0, mask=MASK_ACCENT),
        "visor": _mat("visor", (0.62, 0.62, 0.62), 0.04, metal=1.0, mask=MASK_VISOR),
        "metal": _mat("metal", (0.62, 0.63, 0.66), 0.28, metal=1.0),
        "darkmetal": _mat("darkmetal", (0.2, 0.21, 0.23), 0.35, metal=1.0),
        "panel": _mat("panel", (0.06, 0.065, 0.075), 0.38),
        "rubber": _mat("rubber", (0.035, 0.035, 0.04), 0.65, bump=0.15, bump_scale=120.0),
        "boot": _mat("boot", (0.16, 0.16, 0.17), 0.55, bump=0.2),
        "gear": _mat("gear", (0.2, 0.19, 0.16), 0.75, bump=0.3),
        "lamp": _mat("lamp", (1.0, 0.95, 0.85), 0.2, emit=8.0),
        "screen": _mat("screen", (0.6, 0.6, 0.6), 0.1, emit=2.5, mask=MASK_ACCENT),
    }


# ---------------------------------------------------------------- mesh helpers

def _link(ob):
    S["scene"].collection.objects.link(ob)
    return ob


def _empty(name, parent, loc=(0, 0, 0)):
    e = _link(bpy.data.objects.new(name, None))
    e.empty_display_size = 0.05
    e.parent = parent
    e.location = loc
    return e


def _finish(name, bm, mat, parent, loc, rot, scale, subsurf=0, bevel=0.0, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(mat)
    ob = _link(bpy.data.objects.new(name, me))
    ob.parent = parent
    ob.location = loc
    ob.rotation_euler = rot
    ob.scale = scale
    if bevel:
        md = ob.modifiers.new("bevel", "BEVEL")
        md.width = bevel
        md.segments = 2
        md.limit_method = "NONE"
    if subsurf:
        md = ob.modifiers.new("subsurf", "SUBSURF")
        md.levels = subsurf
        md.render_levels = subsurf
    return ob


def box(name, size, mat, parent, loc=(0, 0, 0), rot=(0, 0, 0), round_=0.3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    bev = min(size) * round_ if round_ else 0.0
    return _finish(name, bm, mat, parent, loc, rot, (1, 1, 1), subsurf=2 if round_ else 0, bevel=bev, smooth=bool(round_))


def sphere(name, r, mat, parent, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), seg=32):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=r)
    return _finish(name, bm, mat, parent, loc, rot, scale)


def capsule(name, r, length, mat, parent, loc=(0, 0, 0), taper=1.0, rot=(0, 0, 0), squash=1.0):
    """Capsule hanging down from loc: top cap centre at loc, bottom at -length."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=r)
    for v in bm.verts:
        if v.co.z < 0:
            v.co.z -= length
            v.co.x *= taper
            v.co.y *= taper
        v.co.y *= squash
    return _finish(name, bm, mat, parent, loc, rot, (1, 1, 1))


def cyl(name, r, depth, mat, parent, loc=(0, 0, 0), rot=(0, 0, 0), seg=32, r2=None, bevel=0.004):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=depth)
    return _finish(name, bm, mat, parent, loc, rot, (1, 1, 1), bevel=bevel, smooth=True)


def torus(name, R, r, mat, parent, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), seg=40, ring=12):
    bm = bmesh.new()
    rows = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        row = []
        for j in range(ring):
            b = 2 * math.pi * j / ring
            rr = R + r * math.cos(b)
            row.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), r * math.sin(b))))
        rows.append(row)
    for i in range(seg):
        for j in range(ring):
            bm.faces.new((rows[i][j], rows[(i + 1) % seg][j], rows[(i + 1) % seg][(j + 1) % ring], rows[i][(j + 1) % ring]))
    return _finish(name, bm, mat, parent, loc, rot, scale)


def hose(name, pts, radius, mat, parent):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 4
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    cu.materials.append(mat)
    ob = _link(bpy.data.objects.new(name, cu))
    ob.parent = parent
    return ob


# ---------------------------------------------------------------- the colonist

def _build_colonist(M):
    root = _empty("Colonist", None)
    pelvis = _empty("pelvis", root, (0, 0, 0.95))
    torso = _empty("torso", pelvis)
    S.update(root=root, pelvis=pelvis, torso=torso)

    # Lower body: soft suit with bellows rings, belt and pouches.
    capsule("abdomen", 0.165, 0.12, M["fabric"], torso, (0, 0, 0.2), squash=0.78)
    for i, z in enumerate((0.07, 0.12, 0.17)):
        torus("bellows%d" % i, 0.162, 0.014, M["seam"], torso, (0, 0, z), scale=(1, 0.8, 1))
    box("hips", (0.36, 0.25, 0.2), M["fabric"], torso, (0, 0, -0.02), round_=0.35)
    torus("belt", 0.178, 0.028, M["darkmetal"], torso, (0, 0, 0.035), scale=(1, 0.8, 1.15))
    box("buckle", (0.075, 0.025, 0.05), M["metal"], torso, (0, -0.148, 0.035), round_=0.25)
    for sx in (-1, 1):
        box("pouch%d" % sx, (0.085, 0.06, 0.1), M["gear"], torso, (sx * 0.13, -0.11, -0.03), (0, 0, sx * 0.45), round_=0.25)
        box("pouchflap%d" % sx, (0.09, 0.065, 0.025), M["gear"], torso, (sx * 0.13, -0.112, 0.02), (0, 0, sx * 0.45), round_=0.3)

    # Hard upper torso with chest control unit.
    box("hut", (0.46, 0.31, 0.42), M["shell"], torso, (0, 0, 0.4), round_=0.32)
    box("hutband", (0.47, 0.32, 0.035), M["accent"], torso, (0, 0, 0.27), round_=0.4)
    box("dcm", (0.24, 0.075, 0.13), M["panel"], torso, (0, -0.17, 0.38), round_=0.2)
    box("dcm_screen", (0.08, 0.01, 0.045), M["screen"], torso, (0.055, -0.209, 0.4), round_=0)
    for i, (x, m) in enumerate(((-0.08, "glow"), (-0.045, "metal"), (-0.01, "metal"))):
        cyl("knob%d" % i, 0.013, 0.02, M[m], torso, (x, -0.212, 0.41), (math.pi / 2, 0, 0), seg=16, bevel=0.002)
    for i, x in enumerate((-0.08, -0.045, -0.01, 0.03, 0.08)):
        box("btn%d" % i, (0.022, 0.012, 0.014), M["metal"] if i % 2 else M["darkmetal"], torso, (x, -0.21, 0.345), round_=0)
    box("nameplate", (0.1, 0.012, 0.045), M["accent"], torso, (-0.14, -0.152, 0.52), (0.25, 0, 0), round_=0.3)
    box("flagpatch", (0.07, 0.012, 0.045), M["panel"], torso, (0.14, -0.152, 0.52), (0.25, 0, 0), round_=0.3)

    # Neck ring and helmet.
    torus("collar", 0.15, 0.028, M["metal"], torso, (0, 0, 0.61))
    cyl("neckflange", 0.165, 0.035, M["darkmetal"], torso, (0, 0, 0.635))
    head = _empty("head", torso, (0, 0, 0.8))
    S["head"] = head
    sphere("helmet", 0.2, M["shell"], head, scale=(1, 1.04, 1.02), seg=48)
    # Visor: the front band of a slightly larger sphere.
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=32, radius=0.207)
    drop = [f for f in bm.faces if not (f.calc_center_median().y < -0.06 and -0.12 < f.calc_center_median().z < 0.115)]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    visor = _finish("visor", bm, M["visor"], head, (0, -0.004, 0), (0, 0, 0), (1, 1.04, 1.02))
    sol = visor.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.006
    # Visor frame, top ridge, side pods with lamps.
    torus("visorframe", 0.205, 0.012, M["darkmetal"], head, (0, -0.02, 0.0), (math.radians(80), 0, 0), scale=(1.0, 1.0, 1.0), seg=48, ring=8)
    box("ridge", (0.035, 0.3, 0.03), M["accent"], head, (0, 0.01, 0.198), round_=0.4)
    for sx in (-1, 1):
        cyl("pod%d" % sx, 0.055, 0.045, M["panel"], head, (sx * 0.2, 0.01, 0.0), (0, math.pi / 2, 0), seg=24)
        cyl("podring%d" % sx, 0.06, 0.012, M["metal"], head, (sx * 0.183, 0.01, 0.0), (0, math.pi / 2, 0), seg=24)
        cyl("lamphouse%d" % sx, 0.022, 0.07, M["darkmetal"], head, (sx * 0.19, -0.06, 0.1), (math.pi / 2, 0, 0), seg=16)
        cyl("lamp%d" % sx, 0.016, 0.01, M["lamp"], head, (sx * 0.19, -0.097, 0.1), (math.pi / 2, 0, 0), seg=16, bevel=0)
        box("podlight%d" % sx, (0.012, 0.05, 0.012), M["glow"], head, (sx * 0.225, 0.01, 0.0), round_=0)

    # Life support backpack.
    box("pack", (0.42, 0.2, 0.52), M["shell"], torso, (0, 0.255, 0.37), round_=0.25)
    box("packlid", (0.38, 0.05, 0.42), M["fabric"], torso, (0, 0.36, 0.36), round_=0.3)
    box("packstripe", (0.05, 0.012, 0.36), M["accent"], torso, (0, 0.387, 0.36), round_=0)
    for i, z in enumerate((0.2, 0.24, 0.28)):
        box("vent%d" % i, (0.22, 0.01, 0.012), M["panel"], torso, (0, 0.387, z), round_=0)
    box("packtop", (0.32, 0.14, 0.05), M["darkmetal"], torso, (0, 0.26, 0.655), round_=0.3)
    for sx in (-1, 1):
        cyl("tank%d" % sx, 0.058, 0.4, M["metal"], torso, (sx * 0.2, 0.31, 0.34), seg=28, bevel=0.012)
        cyl("tankcap%d" % sx, 0.03, 0.04, M["darkmetal"], torso, (sx * 0.2, 0.31, 0.56), seg=16)
        for z in (0.22, 0.46):
            torus("strap%d_%d" % (sx, z * 100), 0.061, 0.008, M["darkmetal"], torso, (sx * 0.2, 0.31, z), seg=28, ring=6)
    cyl("antenna", 0.006, 0.26, M["darkmetal"], torso, (0.14, 0.3, 0.79), seg=8, bevel=0)
    sphere("antennatip", 0.014, M["glow"], torso, (0.14, 0.3, 0.925), seg=12)
    # Hoses from pack to chest unit.
    for sx in (-1, 1):
        hose("hose%d" % sx, [(sx * 0.17, 0.16, 0.24), (sx * 0.27, 0.0, 0.2), (sx * 0.22, -0.17, 0.27), (sx * 0.12, -0.2, 0.36)], 0.017, M["rubber"], torso)

    # Arms.
    S["shoulders"], S["elbows"] = [], []
    for sx in (-1, 1):
        sh = _empty("shoulder%d" % sx, torso, (sx * 0.285, 0, 0.5))
        sphere("shoulderpad%d" % sx, 0.088, M["shell"], sh, (sx * 0.012, 0, 0.0), scale=(1.0, 1.05, 0.72))
        torus("shoulderring%d" % sx, 0.075, 0.016, M["metal"], sh, (0, 0, -0.05))
        capsule("upperarm%d" % sx, 0.068, 0.22, M["fabric"], sh, (0, 0, -0.06), taper=0.92)
        torus("armband%d" % sx, 0.07, 0.013, M["accent"], sh, (0, 0, -0.14))
        el = _empty("elbow%d" % sx, sh, (0, 0, -0.31))
        torus("elbowseam%d" % sx, 0.062, 0.016, M["seam"], el, (0, 0, 0.0))
        capsule("forearm%d" % sx, 0.06, 0.19, M["fabric"], el, (0, 0, -0.02), taper=0.9)
        torus("wristring%d" % sx, 0.056, 0.016, M["metal"], el, (0, 0, -0.25))
        box("glove%d" % sx, (0.075, 0.09, 0.11), M["rubber"], el, (0, -0.005, -0.325), round_=0.45)
        capsule("thumb%d" % sx, 0.018, 0.04, M["rubber"], el, (-sx * 0.035, -0.035, -0.29), rot=(0.3, 0, 0))
        if sx < 0:  # wrist computer on the left arm
            box("wristpad", (0.07, 0.075, 0.1), M["panel"], el, (0, -0.045, -0.15), round_=0.25)
            box("wristscreen", (0.05, 0.008, 0.06), M["screen"], el, (0, -0.083, -0.15), round_=0)
        S["shoulders"].append(sh)
        S["elbows"].append(el)

    # Legs.
    S["hips"], S["knees"] = [], []
    for sx in (-1, 1):
        hp = _empty("hip%d" % sx, pelvis, (sx * 0.105, 0, -0.04))
        capsule("thigh%d" % sx, 0.088, 0.3, M["fabric"], hp, (0, 0, -0.02), taper=0.9)
        box("thighpocket%d" % sx, (0.03, 0.1, 0.12), M["gear"], hp, (sx * 0.09, 0, -0.2), round_=0.3)
        kn = _empty("knee%d" % sx, hp, (0, 0, -0.43))
        torus("kneeseam%d" % sx, 0.078, 0.015, M["seam"], kn, (0, 0, 0.0))
        sphere("kneepad%d" % sx, 0.07, M["shell"], kn, (0, -0.05, 0.0), scale=(0.95, 0.65, 1.05))
        capsule("shin%d" % sx, 0.078, 0.22, M["fabric"], kn, (0, 0, -0.03), taper=0.92)
        torus("bootring%d" % sx, 0.078, 0.017, M["metal"], kn, (0, 0, -0.3))
        capsule("bootshaft%d" % sx, 0.084, 0.06, M["boot"], kn, (0, 0, -0.33))
        box("foot%d" % sx, (0.15, 0.28, 0.1), M["boot"], kn, (0, -0.045, -0.425), round_=0.35)
        box("toecap%d" % sx, (0.14, 0.08, 0.07), M["darkmetal"], kn, (0, -0.16, -0.43), round_=0.45)
        box("sole%d" % sx, (0.16, 0.3, 0.03), M["rubber"], kn, (0, -0.045, -0.465), round_=0.2)
        S["hips"].append(hp)
        S["knees"].append(kn)
    return root


def _build_pick(M):
    """Two-handed rock pick held in the right glove. Hidden except for mining renders."""
    hand = S["elbows"][0]  # -x side = the colonist's right hand
    wrist = _empty("wrist", hand, (0, -0.005, -0.325))
    S["wrist"] = wrist
    parts = [
        cyl("pick_handle", 0.022, 0.62, M["darkmetal"], wrist, (0, 0, -0.25), seg=16),
        cyl("pick_grip1", 0.027, 0.12, M["rubber"], wrist, (0, 0, 0.0), seg=16),
        cyl("pick_grip2", 0.027, 0.1, M["rubber"], wrist, (0, 0, -0.2), seg=16),
        cyl("pick_band", 0.026, 0.03, M["accent"], wrist, (0, 0, -0.39), seg=16, bevel=0.002),
        cyl("pick_pommel", 0.032, 0.04, M["metal"], wrist, (0, 0, 0.075), seg=16),
        box("pick_collar", (0.075, 0.11, 0.13), M["metal"], wrist, (0, 0, -0.54), round_=0.25),
        box("pick_light", (0.078, 0.035, 0.025), M["glow"], wrist, (0, 0, -0.52), round_=0),
        # Spike: the leading edge in the swing (+Y in the wrist frame).
        cyl("pick_spike", 0.04, 0.3, M["metal"], wrist, (0, 0.2, -0.55), (math.pi / 2, 0, 0), seg=14, r2=0.005, bevel=0),
        # Flat adze on the back.
        box("pick_adze", (0.09, 0.16, 0.028), M["metal"], wrist, (0, -0.12, -0.545), (-0.25, 0, 0), round_=0.2),
    ]
    S["pick"] = parts
    show_pick(False)


def show_pick(on):
    for ob in S.get("pick", []):
        ob.hide_render = not on
        ob.hide_viewport = not on


# Swing keyframes: shoulder, elbow, handle angle (about X; negative = forward/up),
# torso lean, pelvis drop, crouch (hip flex + knee bend), head nod.
MINE_KEYS = [
    (-0.5, -0.55, -1.35, 0.06, 0.0, 0.0, 0.1),   # 0 ready, pick across the body
    (-1.5, -0.9, -2.6, 0.0, 0.0, 0.0, 0.0),      # 1 lift
    (-2.0, -1.1, -3.7, -0.1, 0.0, 0.0, -0.08),   # 2 overhead
    (-2.2, -1.2, -4.4, -0.14, 0.0, 0.0, -0.1),   # 3 wound up, pick behind the head
    (-1.8, -0.4, -2.6, 0.06, 0.02, 0.4, 0.05),   # 4 swing
    (-1.0, -0.1, -0.75, 0.32, 0.07, 1.0, 0.25),  # 5 impact
    (-0.9, -0.15, -0.7, 0.3, 0.07, 1.0, 0.25),   # 6 dig in
    (-0.7, -0.35, -1.0, 0.16, 0.03, 0.5, 0.18),  # 7 recover
]
MINE_FRAMES = len(MINE_KEYS)
MINE_DIRS = (0, 2, 4, 6)  # down, right, up, left: mining always faces a grid cell
MINE_CELL_H = 320  # taller cells: the raised pick needs headroom


def mine_pose(frame):
    sh, el, handle, lean, drop, crouch, nod = MINE_KEYS[frame]
    for i, side in enumerate((-1, 1)):
        reach = max(0.0, math.sin(-sh))  # converge hands when the arms point forward...
        up = max(0.0, -math.cos(-sh))     # ...and when they are raised overhead
        S["shoulders"][i].rotation_euler = (sh + (0.12 if i == 1 else 0.0), -side * 0.25 * up, -side * (0.42 * reach + 0.1))
        S["elbows"][i].rotation_euler = (el, 0, 0)
    # Handle angle is absolute in the swing plane; the wrist makes up the difference.
    S["wrist"].rotation_euler = (handle - sh - el - lean, 0, 0)
    # Staggered stance: left foot forward, right foot back, knees bend on impact.
    for i, base in enumerate((0.16, -0.22)):
        S["hips"][i].rotation_euler = (base - 0.25 * crouch, 0, 0)
        S["knees"][i].rotation_euler = (0.12 + 0.4 * crouch, 0, 0)
    S["pelvis"].location.z = 0.95 - 0.03 - drop
    S["torso"].rotation_euler = (lean, 0, 0.12)
    S["head"].rotation_euler = (nod, 0, -0.1)


def pose(frame):
    """frame -1 = idle; 0..WALK_FRAMES-1 = walk cycle."""
    walking = frame >= 0
    ph = 2 * math.pi * frame / WALK_FRAMES if walking else 0.0
    s, c = math.sin(ph), math.cos(ph)
    stride = 0.4 if walking else 0.0
    # Legs: index 0 is the -x side (character's right when facing camera).
    for i, sgn in enumerate((1, -1)):
        hip = -sgn * stride * s
        swing = max(0.0, sgn * c) if walking else 0.0
        S["hips"][i].rotation_euler = (hip, 0, 0)
        S["knees"][i].rotation_euler = ((0.08 + 0.7 * swing ** 1.3) if walking else 0.04, 0, 0)
    for i, sgn in enumerate((1, -1)):
        side = -1 if i == 0 else 1
        arm = sgn * 0.35 * s if walking else 0.0
        S["shoulders"][i].rotation_euler = (arm, side * -0.13, 0)
        S["elbows"][i].rotation_euler = (-0.3 - (0.15 * max(0.0, -arm) * 2 if walking else 0.0), 0, 0)
    S["pelvis"].location.z = 0.95 - (0.055 * s * s if walking else 0.0)
    S["torso"].rotation_euler = (0.07 if walking else 0.02, 0, 0.07 * s)
    S["head"].rotation_euler = (-0.05 if walking else 0.0, 0, -0.04 * s)


def set_direction(d):
    S["root"].rotation_euler = (0, 0, math.radians(45 * d))


# ---------------------------------------------------------------- scene, camera, light

def _world(scene):
    w = bpy.data.worlds.get("col_world") or bpy.data.worlds.new("col_world")
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position = 0.35
    els[0].color = (0.32, 0.14, 0.07, 1)   # red dust ground
    els[1].position = 0.75
    els[1].color = (0.35, 0.5, 0.75, 1)    # sky
    mid = els.new(0.52)
    mid.color = (1.0, 0.85, 0.6, 1)        # bright golden horizon
    mapr = nt.nodes.new("ShaderNodeMapRange")
    mapr.inputs["From Min"].default_value = -1.0
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    # Generated coords on the world are the view direction; use Z for elevation.
    nt.links.new(sep.outputs["Z"], mapr.inputs["Value"])
    nt.links.new(mapr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.55
    nt.links.new(bg.outputs[0], out.inputs[0])
    scene.world = w


def _lights_camera(scene):
    cam_data = bpy.data.cameras.new("col_cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ORTHO
    cam_data.sensor_fit = "HORIZONTAL"  # ortho scale = width, so taller cells add headroom
    cam = _link(bpy.data.objects.new("col_cam", cam_data))
    pitch = math.radians(CAM_PITCH)
    target = Vector((0, 0, 0.88))
    cam.rotation_euler = Euler((pitch, 0, 0))
    fwd = cam.rotation_euler.to_matrix() @ Vector((0, 0, -1))
    cam.location = target - fwd * 10
    scene.camera = cam

    def light(name, kind, energy, color, direction=None, loc=None, size=None, shadow=True):
        ld = bpy.data.lights.new(name, kind)
        ld.use_shadow = shadow  # only the key light drops a shadow on the ground
        ld.energy = energy
        ld.color = color
        if size is not None:
            if kind == "SUN":
                ld.angle = size
            else:
                ld.size = size
        ob = _link(bpy.data.objects.new(name, ld))
        if loc:
            ob.location = loc
        d = Vector(direction).normalized()
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        return ob

    light("col_key", "SUN", 3.6, (1.0, 0.94, 0.86), direction=(0.32, 0.22, -1.0), size=math.radians(4))
    light("col_rim", "AREA", 260.0, (0.6, 0.78, 1.0), direction=(-1.2, -1.6, -0.9), loc=(1.2, 1.6, 2.6), size=1.5, shadow=False)
    light("col_fill", "AREA", 90.0, (1.0, 0.8, 0.6), direction=(1.5, -0.6, -0.4), loc=(-1.6, -1.2, 1.4), size=2.0, shadow=False)

    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=3.0)
    me = bpy.data.meshes.new("col_ground")
    bm.to_mesh(me)
    bm.free()
    ground = _link(bpy.data.objects.new("col_ground", me))
    ground.is_shadow_catcher = True
    S["ground"] = ground
    S["camera"] = cam


def _render_settings(scene):
    r = scene.render
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    r.threads_mode = "FIXED"
    r.threads = max(1, (os.cpu_count() or 2) // 2)
    r.resolution_x = r.resolution_y = CELL
    r.resolution_percentage = 100
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    r.image_settings.color_depth = "8"
    scene.cycles.use_adaptive_sampling = True
    _pass_settings(scene, False)


def _pass_settings(scene, mask):
    scene.cycles.samples = MASK_SAMPLES if mask else SAMPLES
    scene.cycles.use_denoising = not mask
    scene.cycles.max_bounces = 2 if mask else 6
    vs = scene.view_settings
    if mask:
        vs.view_transform = "Standard"
        vs.look = "None"
    else:
        try:
            vs.view_transform = "AgX"
            vs.look = "AgX - Medium High Contrast"
        except TypeError:
            vs.view_transform = "Filmic"
    vs.exposure = 0.0
    vs.gamma = 1.0


def build():
    old = bpy.data.scenes.get(SCENE)
    if old:
        for ob in list(old.collection.all_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.scenes.remove(old)
    scene = bpy.data.scenes.new(SCENE)
    S.clear()
    S["scene"] = scene
    if bpy.context.window:
        bpy.context.window.scene = scene
    M = _materials()
    S["mats"] = M
    _build_colonist(M)
    _build_pick(M)
    _lights_camera(scene)
    _world(scene)
    _render_settings(scene)
    pose(-1)
    set_direction(1)
    return feet_pixel()


def feet_pixel():
    from bpy_extras.object_utils import world_to_camera_view
    scene = S["scene"]
    bpy.context.view_layer.update()
    co = world_to_camera_view(scene, S["camera"], Vector((0, 0, 0)))
    return {"x": co.x * scene.render.resolution_x, "y": (1 - co.y) * scene.render.resolution_y}


# ---------------------------------------------------------------- rendering

def _render(path):
    scene = S["scene"]
    scene.render.filepath = path
    if bpy.context.window:
        bpy.context.window.scene = scene
    bpy.ops.render.render(write_still=True, scene=scene.name)


def _swap_to_mask(on):
    scene = S["scene"]
    for ob in scene.collection.all_objects:
        if ob.type not in ("MESH", "CURVE") or not ob.data.materials:
            continue
        if on:
            ob["orig_mat"] = ob.data.materials[0].name
            ob.data.materials[0] = _mask_mat(tuple(ob.data.materials[0]["mask"]))
        elif "orig_mat" in ob:
            ob.data.materials[0] = bpy.data.materials[ob["orig_mat"]]
    S["ground"].hide_render = on
    for ob in scene.collection.all_objects:
        if ob.type == "LIGHT":
            ob.hide_render = on
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0 if on else 0.55
    _pass_settings(scene, on)


def _render_frames(d, out_dir, frames, mining):
    os.makedirs(out_dir, exist_ok=True)
    set_direction(d)
    show_pick(mining)
    apply_pose = mine_pose if mining else pose
    prefix = "mine_" if mining else ""
    scene = S["scene"]
    scene.render.resolution_y = MINE_CELL_H if mining else CELL
    try:
        for kind in ("color", "mask"):
            _swap_to_mask(kind == "mask")
            for frame in frames:
                apply_pose(frame)
                # The idle walk pose (-1) occupies column zero.
                column = frame if mining else frame + 1
                _render(os.path.join(out_dir, f"{prefix}{kind}_d{d}_f{column}.png"))
        if mining:
            return feet_pixel()
    finally:
        _swap_to_mask(False)
        scene.render.resolution_y = CELL
        show_pick(False)
        pose(-1)


def render_direction(d, out_dir, frames=None):
    frames = range(-1, WALK_FRAMES) if frames is None else tuple(frames)
    _render_frames(d, out_dir, frames, mining=False)


def render_mine_direction(d, out_dir):
    return _render_frames(d, out_dir, range(MINE_FRAMES), mining=True)


def render_preview(path, d=1, frame=-1, size=768, mine=None):
    """frame: walk frame (-1 idle); mine: swing frame instead (shows the pick)."""
    scene = S["scene"]
    set_direction(d)
    show_pick(mine is not None)
    if mine is None:
        pose(frame)
    else:
        mine_pose(mine)
    _render_settings(scene)
    scene.render.resolution_x = scene.render.resolution_y = size
    _render(path)
    scene.render.resolution_x = scene.render.resolution_y = CELL
    show_pick(False)
    pose(-1)
