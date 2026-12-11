"""Resource sprite generator (Blender 4.2+ / 5.x, Cycles).

Builds realistic ore deposits, minerals, a jungle plant and three kinds of
tree procedurally, then renders them with the same 3/4 camera, sun, rim and
fill lights as the colonist (tools/blender/colonist_sprites.py), so everything
on the map shares one look and one scale (256 px = 2.35 m in a render, drawn
at 0.4x in game).

Usage inside Blender (Scripting tab or the MCP add-on):
    g = {}; exec(open(r"<path>/resource_sprites.py").read(), g)
    g["setup"]()
    g["render_one"]("copper", 0, r"C:/out/frames")      # one variant
    g["render_preview"]("tree_jungle", 0, r"C:/out/p.png")
Frames are written as frames/<type>_v<variant>.png; pack_resources.py turns
them into assets/resources/deposits.png and trees.png.
Rendering uses half the CPU threads so the PC stays usable.
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler, noise

SCENE = "ResourceSprites"
PPM = 256 / 2.35          # render pixels per metre, same as the colonist
CAM_PITCH = 42.0          # degrees away from straight down
SAMPLES = 160
EXPOSURE = -0.6
VARIANTS = 3

# Cell size and where the ground point under the object lands (px).
# Deposits render at 2x (drawn at 0.2x in game) so surface detail survives.
DEPOSIT_PPM = PPM * 2
DEPOSIT_CELL = (448, 512)
DEPOSIT_ANCHOR = (224, 392)
TREE_CELL = (448, 640)
TREE_ANCHOR = (224, 560)

DEPOSIT_TYPES = ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal",
                 "gold", "titanium", "salt", "lithium", "uranium", "plant"]
TREE_TYPES = ["tree_jungle", "tree_palm", "tree_golden"]

S = {}


# ================================================================ node helpers

def _lin(c):
    """Colours in this file are written as sRGB (like a colour picker); Blender wants linear."""
    def f(x):
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return tuple(f(x) for x in c[:3]) + tuple(c[3:])


def _sock(sockets, ident):
    for s in sockets:
        if s.identifier == ident or s.name == ident:
            return s
    raise KeyError(ident)


class NT:
    """Tiny wrapper to build shader graphs with less noise."""

    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.out = self.n("ShaderNodeOutputMaterial")

    def n(self, kind, **props):
        node = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(node, k, v)
        return node

    def link(self, a, b):
        self.nt.links.new(a, b)

    def val(self, node, ident, v):
        _sock(node.inputs, ident).default_value = v

    def coord(self, seed, scale=(1, 1, 1)):
        tc = self.n("ShaderNodeTexCoord")
        mp = self.n("ShaderNodeMapping")
        mp.inputs["Location"].default_value = (seed * 7.31, seed * 3.17, seed * 5.53)
        mp.inputs["Scale"].default_value = scale
        self.link(tc.outputs["Object"], mp.inputs["Vector"])
        return mp.outputs["Vector"]

    def noise(self, vec, scale, detail=8.0, rough=0.6, distort=0.0):
        nz = self.n("ShaderNodeTexNoise")
        self.link(vec, nz.inputs["Vector"])
        nz.inputs["Scale"].default_value = scale
        nz.inputs["Detail"].default_value = detail
        nz.inputs["Roughness"].default_value = rough
        nz.inputs["Distortion"].default_value = distort
        return nz

    def voronoi(self, vec, scale, feature="F1"):
        vo = self.n("ShaderNodeTexVoronoi", feature=feature)
        self.link(vec, vo.inputs["Vector"])
        vo.inputs["Scale"].default_value = scale
        return vo

    def ramp(self, fac, stops):
        r = self.n("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        els[0].position, els[0].color = stops[0][0], (*_lin(stops[0][1]), 1)
        els[1].position, els[1].color = stops[-1][0], (*_lin(stops[-1][1]), 1)
        for pos, col in stops[1:-1]:
            e = els.new(pos)
            e.color = (*_lin(col), 1)
        self.link(fac, r.inputs["Fac"])
        return r.outputs["Color"]

    def maprange(self, v, a, b, c=0.0, d=1.0, clamp=True):
        m = self.n("ShaderNodeMapRange", clamp=clamp)
        self.link(v, m.inputs["Value"])
        m.inputs["From Min"].default_value = a
        m.inputs["From Max"].default_value = b
        m.inputs["To Min"].default_value = c
        m.inputs["To Max"].default_value = d
        return m.outputs["Result"]

    def mix(self, fac, a, b, blend="MIX"):
        m = self.n("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        for ident, v in (("Factor_Float", fac), ("A_Color", a), ("B_Color", b)):
            s = _sock(m.inputs, ident)
            if isinstance(v, (int, float)):
                s.default_value = v
            elif isinstance(v, tuple):
                s.default_value = (*_lin(v), 1) if len(v) == 3 else v
            else:
                self.link(v, s)
        return _sock(m.outputs, "Result_Color")

    def math(self, op, a, b=0.0):
        m = self.n("ShaderNodeMath", operation=op)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                m.inputs[i].default_value = v
            else:
                self.link(v, m.inputs[i])
        return m.outputs[0]

    def up_facing(self, lo=0.5, hi=0.95):
        g = self.n("ShaderNodeNewGeometry")
        sep = self.n("ShaderNodeSeparateXYZ")
        self.link(g.outputs["Normal"], sep.inputs[0])
        return self.maprange(sep.outputs["Z"], lo, hi)

    def ao(self, dist=0.12):
        a = self.n("ShaderNodeAmbientOcclusion")
        a.inputs["Distance"].default_value = dist
        return a.outputs["AO"]

    def bump(self, height, strength, dist=0.02, normal=None):
        b = self.n("ShaderNodeBump")
        b.inputs["Strength"].default_value = strength
        b.inputs["Distance"].default_value = dist
        self.link(height, b.inputs["Height"])
        if normal is not None:
            self.link(normal, b.inputs["Normal"])
        return b.outputs["Normal"]

    def principled(self, **kw):
        p = self.n("ShaderNodeBsdfPrincipled")
        for k, v in kw.items():
            s = _sock(p.inputs, k)
            if isinstance(v, (int, float)):
                s.default_value = v
            elif isinstance(v, tuple):
                s.default_value = (*_lin(v), 1) if len(v) == 3 and s.type == "RGBA" else v
            else:
                self.link(v, s)
        return p

    def output(self, shader):
        self.link(shader.outputs[0], self.out.inputs[0])


def _new_mat(name):
    m = bpy.data.materials.get("res_" + name)
    if m:
        bpy.data.materials.remove(m)
    return bpy.data.materials.new("res_" + name)


# ================================================================ materials

def mat_rock(name, c_dark, c_light, rough=0.82, dust=(0.62, 0.34, 0.22), dust_amt=0.55,
             seed=0.0, crack=1.0, ore=None, strata=0.0, gloss=None):
    """Weathered stone: two-tone noise, cracks, cavity darkening, settled dust on top.
    ore: dict(color, color2, scale, cover, metal, rough, emit) paints mineral patches."""
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(seed)
    big = t.noise(co, 2.2, 12, 0.62)
    base = t.ramp(big.outputs["Fac"], [(0.3, c_dark), (0.7, c_light)])
    if strata:
        # Sedimentary banding, warped so it does not look ruled.
        wco = t.coord(seed, (1, 1, 1))
        wave = t.n("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z")
        t.link(wco, wave.inputs["Vector"])
        wave.inputs["Scale"].default_value = 3.0
        wave.inputs["Distortion"].default_value = 6.0
        wave.inputs["Detail"].default_value = 4.0
        band = t.maprange(wave.outputs["Fac"], 0.2, 0.8, 1.0 - strata, 1.0)
        base = _mul(t, base, band)
    cracks = t.voronoi(t.coord(seed + 1.7), 5.0, "DISTANCE_TO_EDGE")
    crack_m = t.maprange(cracks.outputs["Distance"], 0.0, 0.045)
    base = _mul(t, base, t.maprange(crack_m, 0, 1, 1.0 - 0.55 * crack, 1.0))
    fine = t.noise(co, 55.0, 14, 0.7)
    # Lighter worn edges: makes fractured faces read crisp at small sizes.
    geo = t.n("ShaderNodeNewGeometry")
    edge = t.maprange(geo.outputs["Pointiness"], 0.52, 0.62, 0.0, 0.45)
    base = t.mix(edge, base, tuple(min(1.0, c * 1.35 + 0.08) for c in c_light))
    metal = 0.0
    roughness = rough
    if ore:
        on = t.noise(t.coord(seed + 3.3), ore.get("scale", 4.0), 8, 0.65, ore.get("distort", 0.4))
        cover = ore.get("cover", 0.5)
        om = t.maprange(on.outputs["Fac"], 1.0 - cover, 1.0 - cover + 0.05)
        ocol = t.ramp(t.noise(co, ore.get("detail_scale", 14.0), 6).outputs["Fac"],
                      [(0.35, ore["color"]), (0.65, ore.get("color2", ore["color"]))])
        base = t.mix(om, base, ocol)
        metal = t.math("MULTIPLY", om, ore.get("metal", 0.0))
        roughness = t.n("ShaderNodeMix", data_type="FLOAT")
        _sock(roughness.inputs, "A_Float").default_value = rough
        _sock(roughness.inputs, "B_Float").default_value = ore.get("rough", 0.4)
        t.link(om, _sock(roughness.inputs, "Factor_Float"))
        roughness = _sock(roughness.outputs, "Result_Float")
        if ore.get("emit"):
            S.setdefault("emit_masks", {})[name] = True
    if dust_amt:
        dn = t.noise(t.coord(seed + 9.1), 6.0, 6)
        dm = t.math("MULTIPLY", t.up_facing(0.45, 0.92), t.maprange(dn.outputs["Fac"], 0.35, 0.65, 0.3, dust_amt))
        base = t.mix(dm, base, dust)
    base = _mul(t, base, t.maprange(t.ao(0.15), 0.0, 1.0, 0.45, 1.0))
    height = t.math("ADD", t.math("MULTIPLY", fine.outputs["Fac"], 0.6), t.math("MULTIPLY", crack_m, 0.5 * crack))
    nrm = t.bump(height, 0.4, 0.012)
    kw = dict(**{"Base Color": base, "Roughness": roughness, "Metallic": metal, "Normal": nrm})
    if gloss:
        kw["Coat Weight"] = gloss
        kw["Coat Roughness"] = 0.25
    p = t.principled(**kw)
    if ore and ore.get("emit"):
        _sock(p.inputs, "Emission Color").default_value = (*_lin(ore["color2"]), 1)
        em = t.math("MULTIPLY", om, ore["emit"])
        t.link(em, _sock(p.inputs, "Emission Strength"))
    t.output(p)
    return m


def _mul(t, col, fac):
    return t.mix(1.0, col, fac, "MULTIPLY") if not isinstance(fac, (int, float)) else t.mix(1.0, col, (fac, fac, fac), "MULTIPLY")


def mat_crystal(name, color, transmission=0.45, emit=0.0, rough=0.06, ior=1.55, cloud=0.35):
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(len(name))
    n = t.noise(co, 9.0, 4)
    col = t.mix(t.maprange(n.outputs["Fac"], 0.4, 0.7, 0, cloud), color, tuple(min(1, c * 1.6 + 0.15) for c in color))
    g = t.n("ShaderNodeNewGeometry")
    p = t.principled(**{"Base Color": col, "Roughness": rough, "IOR": ior,
                        "Transmission Weight": transmission, "Coat Weight": 0.4, "Coat Roughness": 0.03,
                        "Subsurface Weight": 0.15, "Subsurface Radius": (0.4, 0.4, 0.4)})
    if emit:
        _sock(p.inputs, "Emission Color").default_value = (*_lin(color), 1)
        _sock(p.inputs, "Emission Strength").default_value = emit
    t.output(p)
    return m


def mat_simple(name, color, rough=0.5, metal=0.0, bump=0.2, scale=30.0, coat=0.0, emit=0.0, var=0.25):
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(len(name) * 0.37)
    n = t.noise(co, scale, 10, 0.65)
    col = t.mix(t.maprange(n.outputs["Fac"], 0.3, 0.7), tuple(c * (1 - var) for c in color), tuple(min(1, c * (1 + var)) for c in color))
    col = _mul(t, col, t.maprange(t.ao(0.06), 0, 1, 0.5, 1))
    kw = {"Base Color": col, "Roughness": rough, "Metallic": metal, "Normal": t.bump(n.outputs["Fac"], bump, 0.01)}
    if coat:
        kw["Coat Weight"] = coat
    p = t.principled(**kw)
    if emit:
        _sock(p.inputs, "Emission Color").default_value = (*_lin(color), 1)
        _sock(p.inputs, "Emission Strength").default_value = emit
    t.output(p)
    return m


def mat_bark(name, dark, light, stretch=6.0, seed=0.0, moss=None):
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(seed, (stretch, stretch, 1.0))
    n = t.noise(co, 3.0, 10, 0.65, 0.6)
    # Ridged noise: long, branching fissures instead of a cell pattern.
    rn = t.noise(co, 2.2, 6, 0.55, 1.2)
    groove = t.maprange(t.math("ABSOLUTE", t.math("SUBTRACT", rn.outputs["Fac"], 0.5)), 0.0, 0.07)
    col = t.ramp(n.outputs["Fac"], [(0.35, dark), (0.65, light)])
    col = _mul(t, col, t.maprange(groove, 0, 1, 0.35, 1))
    if moss:
        mn = t.noise(t.coord(seed + 4), 4.0, 8)
        mm = t.math("MULTIPLY", t.maprange(mn.outputs["Fac"], 0.5, 0.62), t.up_facing(-0.2, 0.6))
        col = t.mix(mm, col, moss)
    col = _mul(t, col, t.maprange(t.ao(0.1), 0, 1, 0.45, 1))
    h = t.math("ADD", groove, t.math("MULTIPLY", n.outputs["Fac"], 0.5))
    p = t.principled(**{"Base Color": col, "Roughness": 0.85, "Normal": t.bump(h, 0.8, 0.02)})
    t.output(p)
    return m


def mat_leaf(name, stops, translucency=0.35, rough=0.42, sheen=0.0):
    """Leaves: per-leaf colour from the 'leafrand' attribute, vein texture, light shining through."""
    m = _new_mat(name)
    t = NT(m)
    attr = t.n("ShaderNodeAttribute", attribute_name="leafrand", attribute_type="GEOMETRY")
    col = t.ramp(attr.outputs["Fac"], stops)
    uv = t.n("ShaderNodeAttribute", attribute_name="leafuv", attribute_type="GEOMETRY")
    sep = t.n("ShaderNodeSeparateXYZ")
    t.link(uv.outputs["Vector"], sep.inputs[0])
    # midrib and side veins from the leaf's own u (across) / v (along) coords
    mid = t.maprange(t.math("ABSOLUTE", sep.outputs["X"]), 0.0, 0.06, 1.0, 0.0)
    side = t.math("SINE", t.math("MULTIPLY", t.math("ADD", sep.outputs["Y"], t.math("MULTIPLY", t.math("ABSOLUTE", sep.outputs["X"]), -0.9)), 60.0))
    side = t.maprange(side, 0.9, 1.0, 0.0, 0.25)
    vein = t.math("MAXIMUM", mid, side)
    col_v = t.mix(t.math("MULTIPLY", vein, 0.22), col, tuple(1.0 for _ in range(3)), "SCREEN")
    col_v = _mul(t, col_v, t.maprange(t.ao(0.25), 0, 1, 0.35, 1))
    p = t.principled(**{"Base Color": col_v, "Roughness": rough, "Coat Weight": 0.1, "Coat Roughness": 0.3,
                        "Normal": t.bump(vein, 0.25, 0.004), "Sheen Weight": sheen})
    tr = t.n("ShaderNodeBsdfTranslucent")
    t.link(col, tr.inputs["Color"])
    mx = t.n("ShaderNodeMixShader")
    mx.inputs["Fac"].default_value = translucency
    t.link(p.outputs[0], mx.inputs[1])
    t.link(tr.outputs[0], mx.inputs[2])
    t.link(mx.outputs[0], t.out.inputs[0])
    return m


# ================================================================ geometry helpers

def _link(ob):
    S["scene"].collection.objects.link(ob)
    return ob


def _obj(name, bm, mats, smooth=True, attrs=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    for mt in mats:
        me.materials.append(mt)
    if attrs:
        for an, (dom, typ, data) in attrs.items():
            a = me.attributes.new(an, typ, dom)
            if typ == "FLOAT_VECTOR":
                a.data.foreach_set("vector", [c for v in data for c in v])
            else:
                a.data.foreach_set("value", data)
    ob = _link(bpy.data.objects.new(name, me))
    S["objs"].append(ob)
    return ob


def _fbm(p, octaves=5):
    return noise.fractal(p, 0.5, 2.0, octaves, noise_basis="PERLIN_NEW")


def rock_mesh(rng, size=(0.6, 0.5, 0.42), cuts=7, bumpy=0.22, sink=0.12, sub=7, flat_top=0.0):
    """Fractured boulder: noisy ellipsoid, sliced by random planes for crisp faces."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    off = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    planes = []
    for _ in range(cuts):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1.0))).normalized()
        planes.append((n, rng.uniform(0.55, 0.85)))
    if flat_top:
        planes.append((Vector((0, 0, 1)), flat_top))
    for v in bm.verts:
        d = v.co.normalized()
        r = 1.0 + bumpy * _fbm(d * 1.3 + off, 4)
        p = d * r
        for n, k in planes:
            e = p.dot(n) - k
            if e > 0:
                p = p - n * e * 0.96
        p += d * (0.02 * _fbm(d * 3.0 + off, 2) + 0.01 * _fbm(d * 11.0 + off, 2))
        p = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
        p.z = max(p.z, -sink * 0.5)
        v.co = p
    zmin = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= zmin + sink * 0.5
    return bm


def add_rock(name, mat, rng, loc=(0, 0, 0), rot_z=None, **kw):
    bm = rock_mesh(rng, **kw)
    ob = _obj(name, bm, [mat])
    ob.location = loc
    ob.rotation_euler.z = rng.uniform(0, math.tau) if rot_z is None else rot_z
    return ob


def crystal_bm(bm, base, axis, length, radius, sides=6, tip=0.35, rng=None, taper=0.9):
    """Adds one prismatic crystal (hexagonal prism with pointed termination) into bm."""
    axis = axis.normalized()
    q = axis.to_track_quat("Z", "Y")
    rot = q.to_matrix()
    ring_a, ring_b = [], []
    jit = [1.0 + (rng.uniform(-0.18, 0.18) if rng else 0.0) for _ in range(sides)]
    tip_len = length * tip
    body = length - tip_len
    for i in range(sides):
        a = math.tau * i / sides
        lv = Vector((math.cos(a) * radius * jit[i], math.sin(a) * radius * jit[i], 0))
        ring_a.append(bm.verts.new(base + rot @ (lv - Vector((0, 0, radius)))))
        ring_b.append(bm.verts.new(base + rot @ (lv * taper + Vector((0, 0, body)))))
    off = Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0)) * radius if rng else Vector()
    apex = bm.verts.new(base + rot @ (Vector((0, 0, length)) + off))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((ring_a[i], ring_a[j], ring_b[j], ring_b[i]))
        bm.faces.new((ring_b[i], ring_b[j], apex))
    bm.faces.new(list(reversed(ring_a)))


def crystal_cluster(name, mat, rng, center, count, length, radius, spread=0.25, tilt=0.55, sides=6, tip=0.35, up_bias=Vector((0, 0, 1))):
    bm = bmesh.new()
    for i in range(count):
        a = rng.uniform(0, math.tau)
        rr = spread * math.sqrt(rng.random())
        base = Vector(center) + Vector((math.cos(a) * rr, math.sin(a) * rr, 0))
        dirv = (up_bias + Vector((math.cos(a), math.sin(a), 0)) * (rr / max(spread, 1e-4)) * tilt
                + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0))).normalized()
        k = rng.uniform(0.45, 1.0) * (1.0 - 0.45 * rr / max(spread, 1e-4))
        crystal_bm(bm, base, dirv, length * k, radius * rng.uniform(0.6, 1.15) * (0.6 + 0.4 * k), sides, tip, rng)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = _obj(name, bm, [mat], smooth=False)
    md = ob.modifiers.new("bevel", "BEVEL")
    md.width = radius * 0.06
    md.segments = 2
    md.limit_method = "ANGLE"
    md.harden_normals = False
    return ob


def scatter_on(target, rng, count, make, normal_min=0.3):
    """Calls make(location, normal) for random points on the evaluated surface of target."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = target.evaluated_get(dg)
    me = ev.to_mesh()
    mw = target.matrix_world
    faces = [p for p in me.polygons if (mw.to_3x3() @ p.normal).normalized().z > normal_min]
    out = []
    if not faces:
        ev.to_mesh_clear()
        return out
    weights = [f.area for f in faces]
    picks = rng.choices(faces, weights=weights, k=count)
    for f in picks:
        out.append((mw @ f.center, (mw.to_3x3() @ f.normal).normalized()))
    ev.to_mesh_clear()
    for loc, nrm in out:
        make(loc, nrm)
    return out


def blob_bm(bm, center, r, rng, squash=0.8, lumpy=0.25, sub=2):
    geo = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    off = Vector((rng.uniform(-9, 9), rng.uniform(-9, 9), rng.uniform(-9, 9)))
    for v in geo["verts"]:
        d = v.co.normalized()
        v.co = d * r * (1 + lumpy * _fbm(d * 2.0 + off, 3))
        v.co.z *= squash
        v.co += Vector(center)


def cube_bm(bm, center, size, rot):
    geo = bmesh.ops.create_cube(bm, size=size)
    m = Euler(rot).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(center)) @ m, verts=geo["verts"])


# ---------------------------------------------------------------- foliage helpers

def tube_bm(bm, pts, radii, sides=14, radial=None):
    """Tapered tube along pts. radial(t, angle) -> radius multiplier (for buttresses, rings)."""
    rings = []
    n = len(pts)
    prev_side = None
    for i, p in enumerate(pts):
        tdir = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = prev_side if prev_side is not None else (Vector((1, 0, 0)) if abs(tdir.x) < 0.9 else Vector((0, 1, 0)))
        side = (ref - tdir * ref.dot(tdir)).normalized()
        prev_side = side
        up = tdir.cross(side)
        ring = []
        t = i / (n - 1)
        for k in range(sides):
            a = math.tau * k / sides
            r = radii[i] * (radial(t, a) if radial else 1.0)
            ring.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
    tip = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * 0.5)
    for k in range(sides):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))


def bezier_pts(p0, p1, p2, p3, n):
    out = []
    for i in range(n):
        t = i / (n - 1)
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t * t
        d = t ** 3
        out.append(p0 * a + p1 * b + p2 * c + p3 * d)
    return out


class LeafSet:
    """Collects many leaves into one mesh, with per-leaf random value and leaf uv."""

    def __init__(self):
        self.bm = bmesh.new()
        self.rand = []   # per vertex
        self.uv = []     # per vertex (u across, v along, 0)

    def leaf(self, base, direction, normal, length, width, rnd, droop=0.25, fold=0.2,
             shape="ellipse", segs=7, heart=0.0, curl=0.0):
        d = direction.normalized()
        nrm = (normal - d * normal.dot(d)).normalized()
        side = d.cross(nrm).normalized()
        cols = (-1.0, -0.5, 0.0, 0.5, 1.0)
        grid = []
        for i in range(segs + 1):
            v = i / segs
            if shape == "ellipse":
                w = math.sin(math.pi * min(1.0, v * 0.95 + 0.05)) ** 0.75
            elif shape == "lance":
                w = math.sin(math.pi * v) ** 0.6 * (1 - 0.35 * v)
            elif shape == "heart":
                w = (math.sin(math.pi * (0.15 + 0.85 * v)) ** 0.7) * (1.0 + heart * max(0.0, 0.35 - v) * 2.5)
            else:
                w = 1.0 - v
            row = []
            for u in cols:
                x = u * width * 0.5 * w
                z = -fold * abs(u) * width * 0.5 - droop * length * v * v + curl * width * u * u * v
                along = v * length
                if shape == "heart" and v < 0.12:
                    along -= heart * abs(u) * length * 0.12  # lobes reaching back past the stem
                pos = base + d * along + side * x + nrm * z
                row.append(self.bm.verts.new(pos))
                self.rand.append(rnd)
                self.uv.append((u * 0.5, v, 0.0))
            grid.append(row)
        for i in range(segs):
            for k in range(len(cols) - 1):
                self.bm.faces.new((grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]))

    def finish(self, name, mat):
        bm = self.bm
        bm.verts.index_update()
        return _obj(name, bm, [mat], attrs={
            "leafrand": ("POINT", "FLOAT", self.rand),
            "leafuv": ("POINT", "FLOAT_VECTOR", self.uv),
        })


def _rand_dir(rng):
    z = rng.uniform(-1, 1)
    a = rng.uniform(0, math.tau)
    s = math.sqrt(1 - z * z)
    return Vector((s * math.cos(a), s * math.sin(a), z))


def leaf_cloud(leaves, rng, center, radii, count, size, shape="ellipse", up=0.55, droop=0.3, rnd_bias=0.0):
    """Leaves scattered in an ellipsoid shell, facing outward and up like a real crown."""
    c = Vector(center)
    for _ in range(count):
        d = _rand_dir(rng)
        if d.z < -0.55:
            d.z = -d.z * 0.5
        shell = rng.uniform(0.55, 1.0) ** 0.5
        p = c + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * shell
        out = (d + Vector((0, 0, up))).normalized()
        tang = (out.cross(Vector((0, 0, 1))) if abs(out.z) < 0.95 else Vector((1, 0, 0)))
        tang.rotate(Euler((0, 0, 0)))
        a = rng.uniform(0, math.tau)
        direction = (tang * math.cos(a) + out.cross(tang).normalized() * math.sin(a) + d * 0.5).normalized()
        L = size * rng.uniform(0.75, 1.25)
        leaves.leaf(p, direction, out, L, L * 0.5, min(1.0, max(0.0, rng.random() * 0.8 + rnd_bias + 0.2 * shell - 0.1)),
                    droop=droop, fold=0.25, shape=shape, segs=5)



# ================================================================ realistic rock toolkit (v2)
# Layered geometry (stacked fractured slabs + rubble), a 4-layer weathering material,
# and a baked soil/grass mound so every deposit is embedded in the ground.

SOIL = (0.30, 0.24, 0.18)       # same as resource_sprite.gdshader / terrain patch
MOSS = (0.36, 0.50, 0.26)
SAGE = (0.55, 0.62, 0.48)


def _softmax0(e, k):
    """Smooth max(e, 0): rounds the edges where two cut planes meet."""
    return 0.5 * (e + math.sqrt(e * e + k * k))


def rock_mesh2(rng, size=(0.6, 0.5, 0.42), cuts=7, bumpy=0.2, sink=0.3, sub=7, flat_top=0.0,
               ridge=0.12, fracture=0.03, round_k=0.03):
    """Boulder with ridged large relief, voronoi fracture faces and softened cut edges."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    off = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    planes = []
    for _ in range(cuts):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1.0))).normalized()
        planes.append((n, rng.uniform(0.55, 0.85)))
    if flat_top:
        planes.append((Vector((0, 0, 1)), flat_top))
    for v in bm.verts:
        d = v.co.normalized()
        r = 1.0 + bumpy * _fbm(d * 1.3 + off, 3)
        # ridged multifractal: sharp crests give a chiselled, not blobby, surface
        rd = 1.0 - abs(_fbm(d * 2.6 + off * 0.7, 4) * 2.0)
        r += ridge * rd
        p = d * r
        for n, k in planes:
            e = p.dot(n) - k
            p = p - n * _softmax0(e, round_k) * 0.96
        # fracture faces: step in height across voronoi cell borders
        dist, pts = noise.voronoi(p * 2.0 + off)
        edge = dist[1] - dist[0]
        p -= d * fracture * (1.0 - min(1.0, edge * 6.0)) * 0.6
        p += d * (0.012 * _fbm(d * 9.0 + off, 3))
        p = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
        p.z = max(p.z, -sink * 0.5)
        v.co = p
    zmin = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= zmin + sink * 0.5
    return bm


def add_rock2(name, mat, rng, loc=(0, 0, 0), rot_z=None, **kw):
    ob = _obj(name, rock_mesh2(rng, **kw), [mat])
    ob.location = loc
    ob.rotation_euler.z = rng.uniform(0, math.tau) if rot_z is None else rot_z
    return ob


def rock_stack(name, mat, rng, base=(0.5, 0.44, 0.34), pieces=3, sub=7, rubble=14, rubble_ring=(0.45, 0.8),
               rubble_size=0.05, **kw):
    """One dominant fractured boulder, 1-3 satellites leaning against it, and a gravel apron."""
    objs = [add_rock2(name + "_main", mat, rng, size=base, sub=sub, **kw)]
    for i in range(pieces - 1):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.38, 0.55) * base[0] / 0.5
        sc = rng.uniform(0.35, 0.6)
        objs.append(add_rock2("%s_s%d" % (name, i), mat, rng, loc=(math.cos(a) * r, math.sin(a) * r * 0.85, 0),
                              size=(base[0] * sc, base[1] * sc, base[2] * sc * rng.uniform(0.8, 1.2)),
                              cuts=max(4, kw.get("cuts", 7) - 2), sub=max(5, sub - 1), sink=0.25))
    for i in range(rubble):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(*rubble_ring)
        sz = rubble_size * rng.uniform(0.4, 1.3)
        objs.append(add_rock2("%s_g%d" % (name, i), mat, rng, loc=(math.cos(a) * r, math.sin(a) * r * 0.82, 0),
                              size=(sz, sz * 0.85, sz * 0.65), cuts=3, sub=4, sink=0.04, bumpy=0.25))
    return objs


def mat_rock2(name, c_dark, c_light, rough=0.8, seed=0.0, strata=0.0, strata_scale=3.0, streak=None,
              streak_amt=0.5, dust=(0.62, 0.40, 0.28), dust_amt=0.4, moss=0.0, lichen=0.0,
              lichen_cols=((0.58, 0.64, 0.50), (0.78, 0.54, 0.26)), gloss=0.0, metal=0.0, flake=None,
              wet=0.0, grain=0.5, bump=0.55, vein=None, patch=None):
    """4 layers: (1) 3-scale base colour (+strata), (2) strata/streaks, (3) weathering
    (worn edges, cavity AO, rain streaks, dust, moss, lichen), (4) micro relief + varied gloss."""
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(seed)
    big = t.noise(co, 1.6, 6, 0.55)
    mid = t.noise(t.coord(seed + 2.2), 5.5, 8, 0.6)
    fine = t.noise(t.coord(seed + 4.1), 48.0, 12, 0.7)
    base = t.ramp(big.outputs["Fac"], [(0.28, c_dark), (0.72, c_light)])
    dark2 = tuple(c * 0.7 for c in c_dark)
    base = t.mix(t.maprange(mid.outputs["Fac"], 0.35, 0.7, 0.0, 0.5), base, dark2)
    base = _mul(t, base, t.maprange(fine.outputs["Fac"], 0.3, 0.7, 1.0 - 0.35 * grain, 1.0 + 0.1 * grain))
    if strata:
        wave = t.n("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z")
        t.link(t.coord(seed + 0.4), wave.inputs["Vector"])
        wave.inputs["Scale"].default_value = strata_scale
        wave.inputs["Distortion"].default_value = 5.0
        wave.inputs["Detail"].default_value = 5.0
        wave.inputs["Detail Scale"].default_value = 2.0
        band = t.maprange(wave.outputs["Fac"], 0.15, 0.85, 1.0 - strata, 1.0 + strata * 0.4)
        base = _mul(t, base, band)
    cr = t.voronoi(t.coord(seed + 1.7), 4.5, "DISTANCE_TO_EDGE")
    crack = t.maprange(cr.outputs["Distance"], 0.0, 0.05)
    base = _mul(t, base, t.maprange(crack, 0, 1, 0.55, 1.0))
    geo = t.n("ShaderNodeNewGeometry")
    # rain / oxide streaks: noise stretched along Z so the pattern runs down the faces
    if streak:
        sco = t.coord(seed + 5.5, (3.2, 3.2, 0.35))
        sn = t.noise(sco, 3.0, 4, 0.5, 0.3)
        sm = t.math("MULTIPLY", t.maprange(sn.outputs["Fac"], 0.5, 0.68, 0.0, streak_amt),
                    t.maprange(t.up_facing(0.0, 1.0), 0, 1, 1.0, 0.25))
        base = t.mix(sm, base, streak)
    # lighter, worn edges
    edge = t.maprange(geo.outputs["Pointiness"], 0.52, 0.62, 0.0, 0.4)
    base = t.mix(edge, base, tuple(min(1.0, c * 1.3 + 0.07) for c in c_light))
    ao = t.maprange(t.ao(0.2), 0.0, 1.0, 0.0, 1.0)
    up = t.up_facing(0.4, 0.92)
    if dust_amt:
        dn = t.noise(t.coord(seed + 9.1), 6.0, 6)
        dm = t.math("MULTIPLY", up, t.maprange(dn.outputs["Fac"], 0.35, 0.65, 0.2, dust_amt))
        base = t.mix(dm, base, dust)
    if moss:
        mn = t.noise(t.coord(seed + 7.7), 7.0, 8)
        crev = t.maprange(ao, 0.0, 1.0, 1.0, 0.0)
        mm = t.math("MULTIPLY", t.math("MULTIPLY", up, t.maprange(mn.outputs["Fac"], 0.45, 0.62, 0.0, 1.0)),
                    t.maprange(crev, 0.05, 0.45, 0.25, 1.0))
        mm = t.math("MULTIPLY", mm, moss)
        mcol = t.ramp(mn.outputs["Fac"], [(0.3, (0.24, 0.36, 0.17)), (0.8, MOSS)])
        base = t.mix(mm, base, mcol)
    if lichen:
        lv = t.voronoi(t.coord(seed + 8.3), 9.0, "F1")
        ln = t.noise(t.coord(seed + 8.9), 4.0, 4)
        spot = t.math("MULTIPLY", t.maprange(lv.outputs["Distance"], 0.55, 0.25), t.maprange(ln.outputs["Fac"], 0.55, 0.7))
        spot = t.math("MULTIPLY", spot, t.math("MULTIPLY", t.maprange(t.up_facing(-0.2, 0.5), 0, 1, 0.5, 1.0), lichen))
        lcol = t.mix(t.maprange(ln.outputs["Fac"], 0.45, 0.8), lichen_cols[0], lichen_cols[1])
        base = t.mix(spot, base, lcol)
    base = _mul(t, base, t.maprange(ao, 0.0, 1.0, 0.5, 1.0))
    roughness = rough
    metal_v = metal
    if flake:
        # shiny flecks (mica, pyrite, metallic chips)
        fl = t.voronoi(t.coord(seed + 3.9), flake.get("scale", 60.0), "F1")
        fm = t.maprange(fl.outputs["Distance"], flake.get("size", 0.22), 0.0)
        base = t.mix(fm, base, flake["color"])
        metal_v = t.math("MULTIPLY", fm, flake.get("metal", 1.0))
        rv = t.n("ShaderNodeMix", data_type="FLOAT")
        _sock(rv.inputs, "A_Float").default_value = rough
        _sock(rv.inputs, "B_Float").default_value = flake.get("rough", 0.25)
        t.link(fm, _sock(rv.inputs, "Factor_Float"))
        roughness = _sock(rv.outputs, "Result_Float")
    emit_mask = None
    if vein:
        # thin metallic veins following warped fracture lines (quartz + gold)
        wv = t.noise(t.coord(seed + 6.1), 3.0, 4, 0.5, 0.6)
        wco = t.n("ShaderNodeMix", data_type="VECTOR")
        t.link(t.coord(seed + 6.6), _sock(wco.inputs, "A_Vector"))
        t.link(wv.outputs["Color"], _sock(wco.inputs, "B_Vector"))
        _sock(wco.inputs, "Factor_Float").default_value = vein.get("warp", 0.35)
        vo = t.voronoi(_sock(wco.outputs, "Result_Vector"), vein.get("scale", 3.5), "DISTANCE_TO_EDGE")
        vm = t.maprange(vo.outputs["Distance"], vein.get("width", 0.05), 0.0, 0.0, 1.0)
        vn = t.noise(t.coord(seed + 6.9), 5.0, 3)
        vm = t.math("MULTIPLY", vm, t.maprange(vn.outputs["Fac"], 0.3, 0.55))
        base = t.mix(vm, base, vein["color"])
        metal_v = t.math("MAXIMUM", metal_v, t.math("MULTIPLY", vm, vein.get("metal", 1.0))) if not isinstance(metal_v, (int, float)) \
            else t.math("MULTIPLY", vm, vein.get("metal", 1.0))
        rv2 = t.n("ShaderNodeMix", data_type="FLOAT")
        _sock(rv2.inputs, "A_Float").default_value = rough if isinstance(roughness, (int, float)) else 0.5
        _sock(rv2.inputs, "B_Float").default_value = vein.get("rough", 0.25)
        t.link(vm, _sock(rv2.inputs, "Factor_Float"))
        roughness = _sock(rv2.outputs, "Result_Float")
    if patch:
        # flaking mineral crust patches (optionally glowing softly)
        pn = t.noise(t.coord(seed + 3.3), patch.get("scale", 4.0), 8, 0.65, patch.get("distort", 0.8))
        cover = patch.get("cover", 0.4)
        pm = t.maprange(pn.outputs["Fac"], 1.0 - cover, 1.0 - cover + 0.06)
        pcol = t.ramp(t.noise(t.coord(seed + 3.9), 16.0, 6).outputs["Fac"], [(0.3, patch["color"]), (0.7, patch["color2"])])
        base = t.mix(pm, base, pcol)
        emit_mask = pm
    h = t.math("ADD", t.math("MULTIPLY", fine.outputs["Fac"], 0.55),
               t.math("ADD", t.math("MULTIPLY", mid.outputs["Fac"], 0.35), t.math("MULTIPLY", crack, 0.5)))
    nrm = t.bump(h, bump, 0.014)
    kw = {"Base Color": base, "Roughness": roughness, "Metallic": metal_v, "Normal": nrm}
    if gloss:
        kw["Coat Weight"] = gloss
        kw["Coat Roughness"] = 0.3
    pr = t.principled(**kw)
    if patch and patch.get("emit"):
        _sock(pr.inputs, "Emission Color").default_value = (*_lin(patch["color2"]), 1)
        t.link(t.math("MULTIPLY", emit_mask, patch["emit"]), _sock(pr.inputs, "Emission Strength"))
    t.output(pr)
    return m


def mat_gem(name, color, tip=None, transmission=0.9, rough=0.05, ior=1.55, emit=0.0, cloud=0.25, seed=0.0):
    """Translucent crystal: glassy transmission, cloudy inclusions, paler tips (object height ramp)."""
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(seed + len(name))
    n = t.noise(co, 7.0, 5)
    base = t.mix(t.maprange(n.outputs["Fac"], 0.4, 0.75, 0.0, cloud), color, tuple(min(1.0, c * 1.5 + 0.12) for c in color))
    if tip:
        g = t.n("ShaderNodeTexCoord")
        sep = t.n("ShaderNodeSeparateXYZ")
        t.link(g.outputs["Object"], sep.inputs[0])
        base = t.mix(t.maprange(sep.outputs["Z"], 0.3, 0.9), base, tip)
    p = t.principled(**{"Base Color": base, "Roughness": rough, "IOR": ior, "Transmission Weight": transmission,
                        "Coat Weight": 0.5, "Coat Roughness": 0.02, "Subsurface Weight": 0.1,
                        "Subsurface Radius": (0.3, 0.3, 0.3), "Normal": t.bump(n.outputs["Fac"], 0.08, 0.004)})
    if emit:
        _sock(p.inputs, "Emission Color").default_value = (*_lin(color), 1)
        _sock(p.inputs, "Emission Strength").default_value = emit
    t.output(p)
    return m


def mat_malachite(name, seed=0.0):
    """Concentric banded green crust (malachite), glossy."""
    m = _new_mat(name)
    t = NT(m)
    co = t.coord(seed)
    wave = t.n("ShaderNodeTexWave", wave_type="RINGS")
    t.link(co, wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 14.0
    wave.inputs["Distortion"].default_value = 5.0
    wave.inputs["Detail"].default_value = 3.0
    col = t.ramp(wave.outputs["Fac"], [(0.15, (0.02, 0.22, 0.12)), (0.5, (0.07, 0.48, 0.30)), (0.85, (0.30, 0.72, 0.48))])
    col = _mul(t, col, t.maprange(t.ao(0.05), 0, 1, 0.5, 1))
    p = t.principled(**{"Base Color": col, "Roughness": 0.3, "Coat Weight": 0.4, "Coat Roughness": 0.15,
                        "Normal": t.bump(wave.outputs["Fac"], 0.25, 0.006)})
    t.output(p)
    return m


def _grass_material():
    m = _new_mat("grass_blade")
    t = NT(m)
    attr = t.n("ShaderNodeAttribute", attribute_name="leafrand", attribute_type="GEOMETRY")
    col = t.ramp(attr.outputs["Fac"], [(0.0, (0.14, 0.26, 0.10)), (0.5, (0.27, 0.41, 0.17)), (1.0, (0.45, 0.52, 0.22))])
    p = t.principled(**{"Base Color": col, "Roughness": 0.6})
    tr = t.n("ShaderNodeBsdfTranslucent")
    t.link(col, tr.inputs["Color"])
    mx = t.n("ShaderNodeMixShader")
    mx.inputs["Fac"].default_value = 0.35
    t.link(p.outputs[0], mx.inputs[1])
    t.link(tr.outputs[0], mx.inputs[2])
    t.link(mx.outputs[0], t.out.inputs[0])
    return m


def add_mound(rng, soil=SOIL, radius=0.92, rim=0.7, grass=240, grass_ring=(0.28, 0.75), pebbles=18,
              footprint=0.5, soil2=None):
    """Baked ground contact: a raised, soft-edged soil mound with grass tufts and pebbles.
    The object sits 30% sunk in it; the mound's alpha fades to 0 at its rim."""
    soil2 = soil2 or tuple(min(1, c * 1.12) for c in soil)
    n = 90
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=n, y_segments=n, size=radius)
    off = Vector((rng.uniform(-9, 9), rng.uniform(-9, 9), 0))
    for v in bm.verts:
        r = math.hypot(v.co.x, v.co.y) / radius
        hump = max(0.0, 1.0 - r / rim) ** 1.3 * 0.07
        v.co.z = hump + 0.025 * _fbm(Vector((v.co.x * 5, v.co.y * 5, 0)) + off, 4) * (1.0 - min(1.0, r))
    m = _new_mat("mound")
    t = NT(m)
    co = t.coord(rng.uniform(0, 9))
    sn = t.noise(co, 9.0, 8, 0.6)
    soil_c = t.ramp(sn.outputs["Fac"], [(0.3, soil), (0.7, soil2)])
    gn = t.noise(t.coord(rng.uniform(0, 9) + 3), 6.0, 6, 0.55)
    # grass-tinted ground outward, bare soil near the object
    pos = t.n("ShaderNodeTexCoord")
    sep = t.n("ShaderNodeSeparateXYZ")
    t.link(pos.outputs["Object"], sep.inputs[0])
    rr = t.math("POWER", t.math("ADD", t.math("MULTIPLY", sep.outputs["X"], sep.outputs["X"]),
                                t.math("MULTIPLY", sep.outputs["Y"], sep.outputs["Y"])), 0.5)
    ground = t.mix(t.maprange(gn.outputs["Fac"], 0.35, 0.65, 0.25, 0.9), soil_c, (0.42, 0.54, 0.30))
    ground = t.mix(t.maprange(rr, footprint * 0.7, radius * 0.9, 0.15, 0.75), soil_c, ground)
    ground = _mul(t, ground, t.maprange(t.ao(0.25), 0, 1, 0.45, 1.0))
    p = t.principled(**{"Base Color": ground, "Roughness": 0.95,
                        "Normal": t.bump(sn.outputs["Fac"], 0.5, 0.01)})
    tr = t.n("ShaderNodeBsdfTransparent")
    mix = t.n("ShaderNodeMixShader")
    t.link(t.maprange(rr, radius * rim, radius * 0.97, 0.0, 1.0), mix.inputs["Fac"])
    t.link(p.outputs[0], mix.inputs[1])
    t.link(tr.outputs[0], mix.inputs[2])
    t.link(mix.outputs[0], t.out.inputs[0])
    ob = _obj("res_mound", bm, [m])
    # grass tufts: curved blades in clumps, denser near the footprint and the rim
    leaves = LeafSet()
    clumps = max(1, grass // 2)
    for _ in range(clumps):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(*grass_ring) * radius / 0.9 + footprint * 0.1
        cx, cy = math.cos(a) * r, math.sin(a) * r * 0.9
        cz = max(0.0, 1.0 - r / (radius * rim)) ** 1.3 * 0.07
        crnd = rng.random()
        for _b in range(rng.randint(4, 8)):
            ba = rng.uniform(0, math.tau)
            lean = Vector((math.cos(ba), math.sin(ba), 0)) * rng.uniform(0.25, 0.75)
            d = (Vector((0, 0, 1)) + lean).normalized()
            L = rng.uniform(0.04, 0.12)
            leaves.leaf(Vector((cx + rng.uniform(-0.02, 0.02), cy + rng.uniform(-0.02, 0.02), cz)), d,
                        lean.normalized() * 0.5 + Vector((0, 0, 0.5)), L, 0.014,
                        min(1.0, max(0.0, crnd * 0.6 + rng.random() * 0.4)),
                        droop=0.5, fold=0.1, shape="lance", segs=3)
    gm = _grass_material()
    leaves.finish("res_grass", gm)
    peb = mat_rock2("pebble", (0.30, 0.26, 0.22), (0.56, 0.50, 0.42), seed=rng.uniform(0, 9), dust_amt=0.2)
    for i in range(pebbles):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.35, 0.8)
        sz = rng.uniform(0.012, 0.03)
        add_rock2("res_peb%d" % i, peb, rng, loc=(math.cos(a) * r, math.sin(a) * r * 0.85, 0.01),
                  size=(sz, sz * 0.85, sz * 0.6), cuts=3, sub=3, sink=0.3, bumpy=0.2)
    return ob


# ================================================================ builders: deposits

def _host(rng, name, mat, **kw):
    kw.setdefault("size", (0.5, 0.44, 0.34))
    return add_rock(name, mat, rng, **kw)


# Soil colour of the baked mound per deposit (stain of the mineral in the ground).
MOUND_SOIL = {
    "rock": (0.36, 0.25, 0.18), "iron": (0.32, 0.20, 0.14), "coal": (0.13, 0.12, 0.11),
    "bauxite": (0.42, 0.24, 0.14), "copper": (0.30, 0.26, 0.20), "sulfur": (0.55, 0.48, 0.20),
    "salt": (0.52, 0.48, 0.42), "uranium": (0.20, 0.22, 0.14), "gold": (0.34, 0.28, 0.20),
}


def build_rock(rng, v):
    """Weathered red sandstone / laterite: bedding bands, ochre dust, lichen and moss."""
    m = mat_rock2("rock", (0.24, 0.11, 0.07), (0.56, 0.30, 0.19), rough=0.88, seed=v * 3.1, strata=0.3, strata_scale=4.0,
                  dust=(0.66, 0.42, 0.26), dust_amt=0.3, moss=1.0, lichen=0.55, streak=(0.20, 0.10, 0.07), streak_amt=0.45)
    rock_stack("rock", m, rng, base=(0.55, 0.47, 0.38), pieces=3, cuts=7, flat_top=0.8, rubble=14)


def build_iron(rng, v):
    """Banded iron / hematite boulder: dark grey with rust streaks and bright metallic chips."""
    m = mat_rock2("iron", (0.08, 0.075, 0.08), (0.30, 0.27, 0.27), rough=0.6, seed=v * 2.3, strata=0.45, strata_scale=5.0,
                  dust=(0.52, 0.24, 0.12), dust_amt=0.5, moss=0.25, lichen=0.3, streak=(0.55, 0.20, 0.08), streak_amt=0.8,
                  gloss=0.1, flake={"color": (0.62, 0.62, 0.66), "scale": 55.0, "size": 0.2, "metal": 1.0, "rough": 0.25})
    rock_stack("iron", m, rng, base=(0.5, 0.45, 0.46), pieces=3, cuts=10, bumpy=0.14, ridge=0.1, rubble=12)
    metal = mat_simple("iron_metal", (0.40, 0.41, 0.45), rough=0.26, metal=1.0, bump=0.35, scale=40, var=0.2)
    for i in range(4):
        add_rock2("iron_chunk%d" % i, metal, rng, loc=(rng.uniform(-0.35, 0.45), rng.uniform(-0.5, -0.22), 0),
                  size=(0.08, 0.07, 0.06), cuts=6, sub=5, sink=0.2)


def build_copper(rng, v):
    """Dark host rock crusted with banded green malachite bulges, blue azurite pockets, copper flecks."""
    host = mat_rock2("copper", (0.16, 0.12, 0.10), (0.40, 0.32, 0.27), rough=0.8, seed=v * 1.9, dust=(0.55, 0.36, 0.24),
                     dust_amt=0.3, moss=0.5, lichen=0.4, streak=(0.10, 0.38, 0.24), streak_amt=0.55,
                     flake={"color": (0.85, 0.45, 0.24), "scale": 50.0, "size": 0.18, "metal": 1.0, "rough": 0.28})
    objs = rock_stack("cu", host, rng, base=(0.55, 0.48, 0.36), pieces=3, cuts=8, rubble=10)
    mal = mat_malachite("malachite", seed=v * 2.7)
    azur = mat_simple("azurite", (0.09, 0.22, 0.40), rough=0.35, coat=0.3, bump=0.4, scale=60)  # deep teal-blue, not a bright blue dot
    bm, ba = bmesh.new(), bmesh.new()

    def put(loc, nrm):
        if rng.random() < 0.9:
            # botryoidal cluster: a few overlapping beads
            c0 = loc + nrm * 0.015
            r0 = rng.uniform(0.022, 0.04)
            for _ in range(rng.randint(5, 9)):
                blob_bm(bm, c0 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.6))) * r0,
                        r0 * rng.uniform(0.5, 0.9), rng, squash=0.8, lumpy=0.1, sub=2)
        else:
            blob_bm(ba, loc + nrm * 0.01, rng.uniform(0.015, 0.03), rng, squash=0.6, lumpy=0.3)
    scatter_on(objs[0], rng, 30, put, 0.3)
    scatter_on(objs[1], rng, 10, put, 0.3)
    _obj("malachite", bm, [mal])
    _obj("azurite", ba, [azur])


def build_coal(rng, v):
    """Bituminous coal: stacked glossy black plates, dull weathered tops, tiny pyrite flecks."""
    m = mat_rock2("coal", (0.015, 0.015, 0.018), (0.075, 0.072, 0.08), rough=0.5, seed=v * 4.7, strata=0.5, strata_scale=9.0,
                  dust=(0.30, 0.26, 0.22), dust_amt=0.45, moss=0.15, gloss=0.25, grain=0.2, bump=0.25,
                  flake={"color": (0.78, 0.70, 0.45), "scale": 70.0, "size": 0.12, "metal": 1.0, "rough": 0.3})
    rock_stack("coal", m, rng, base=(0.55, 0.45, 0.3), pieces=4, cuts=11, bumpy=0.1, ridge=0.08, flat_top=0.75,
               round_k=0.012, rubble=18, rubble_size=0.055)


def build_bauxite(rng, v):
    """Pisolitic bauxite: rough orange-cream mass studded with hundreds of pea-sized nodules."""
    m = mat_rock2("bauxite", (0.40, 0.17, 0.08), (0.80, 0.50, 0.30), rough=0.92, seed=v * 2.9, strata=0.15,
                  dust=(0.86, 0.64, 0.44), dust_amt=0.45, moss=0.45, lichen=0.5, grain=0.8)
    objs = rock_stack("bx", m, rng, base=(0.52, 0.46, 0.3), pieces=3, cuts=5, bumpy=0.26, ridge=0.08, rubble=8)
    pis = mat_simple("pisolite", (0.60, 0.34, 0.19), rough=0.75, bump=0.4, scale=80, var=0.3)
    bm = bmesh.new()
    scatter_on(objs[0], rng, 220, lambda l, n: blob_bm(bm, l + n * 0.006, rng.uniform(0.011, 0.026), rng, squash=0.85, lumpy=0.1, sub=2), 0.0)
    for o in objs[1:3]:
        scatter_on(o, rng, 60, lambda l, n: blob_bm(bm, l + n * 0.006, rng.uniform(0.012, 0.028), rng, squash=0.85, lumpy=0.1, sub=2), 0.0)
    for i in range(40):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.4, 0.72)
        blob_bm(bm, (math.cos(a) * r, math.sin(a) * r * 0.85, 0.01), rng.uniform(0.015, 0.04), rng, squash=0.8, lumpy=0.12)
    _obj("pisolites", bm, [pis])


def build_sulfur(rng, v):
    """Native sulfur crust around a fumarole: waxy lemon yellow, burnt edges, needle crystal clusters."""
    host = mat_rock2("sulfur_host", (0.58, 0.42, 0.02), (0.90, 0.74, 0.08), rough=0.5, seed=v * 3.7, strata=0.1,
                     dust=(0.92, 0.84, 0.35), dust_amt=0.2, moss=0.0, lichen=0.0, streak=(0.30, 0.16, 0.04), streak_amt=0.7,
                     gloss=0.2, grain=0.6, bump=0.5)
    objs = rock_stack("sulf", host, rng, base=(0.58, 0.5, 0.28), pieces=3, cuts=4, bumpy=0.32, round_k=0.07, rubble=12, rubble_size=0.04)
    xtal = mat_gem("sulfur_x", (1.0, 0.85, 0.08), tip=(1.0, 0.97, 0.6), transmission=0.35, rough=0.2, cloud=0.2, seed=v)
    bm = bmesh.new()

    def put(loc, nrm):
        for _ in range(rng.randint(3, 6)):
            d = (nrm + Vector((rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), rng.uniform(0, 0.4)))).normalized()
            crystal_bm(bm, loc, d, rng.uniform(0.05, 0.13), rng.uniform(0.007, 0.015), 4, 0.5, rng)
    scatter_on(objs[0], rng, 24, put, 0.35)
    scatter_on(objs[1], rng, 8, put, 0.35)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _obj("sulfur_needles", bm, [xtal], smooth=False)


def build_crystal(rng, v):
    """Amber / citrine quartz cluster: translucent hexagonal prisms with paler tips on a rock base."""
    host = mat_rock2("crystal_host", (0.22, 0.15, 0.08), (0.52, 0.40, 0.25), rough=0.82, seed=v * 5.1,
                     dust=(0.75, 0.58, 0.34), dust_amt=0.35, moss=0.6, lichen=0.4)
    rock_stack("cr", host, rng, base=(0.5, 0.44, 0.3), pieces=3, cuts=4, bumpy=0.3, round_k=0.07, rubble=10)
    xm = mat_gem("citrine", (0.72, 0.44, 0.12), tip=(0.92, 0.76, 0.40), transmission=0.9, emit=0.08, cloud=0.4, seed=v)
    crystal_cluster("citrine_main", xm, rng, (0.02, 0.0, 0.1), 14, 0.95, 0.075, spread=0.22, tilt=0.6)
    crystal_cluster("citrine_side", xm, rng, (0.34, -0.18, 0.05), 6, 0.42, 0.05, spread=0.1, tilt=0.8, up_bias=Vector((0.4, -0.2, 1)))
    crystal_cluster("citrine_side2", xm, rng, (-0.32, -0.12, 0.05), 5, 0.36, 0.045, spread=0.1, tilt=0.8, up_bias=Vector((-0.4, -0.2, 1)))


def build_gold(rng, v):
    """Milky quartz boulder laced with thin native-gold veins and a few nuggets."""
    quartz = mat_rock2("gold_quartz", (0.58, 0.55, 0.50), (0.93, 0.91, 0.87), rough=0.42, seed=v * 1.3, strata=0.0,
                       dust=(0.80, 0.62, 0.42), dust_amt=0.25, moss=0.5, lichen=0.3, gloss=0.3, grain=0.3,
                       streak=(0.52, 0.46, 0.40), streak_amt=0.5,
                       vein={"color": (1.0, 0.74, 0.22), "scale": 3.2, "width": 0.06, "metal": 1.0, "rough": 0.2})
    objs = rock_stack("au", quartz, rng, base=(0.5, 0.44, 0.38), pieces=3, cuts=9, bumpy=0.16, rubble=12)
    gold = mat_simple("gold", (1.0, 0.76, 0.30), rough=0.2, metal=1.0, bump=0.6, scale=70, var=0.15)
    bm = bmesh.new()
    scatter_on(objs[0], rng, 24, lambda l, n: blob_bm(bm, l + n * 0.005, rng.uniform(0.03, 0.06), rng, squash=0.6, lumpy=0.6), 0.2)
    for i in range(5):
        a = rng.uniform(0, math.tau)
        blob_bm(bm, (math.cos(a) * 0.6, math.sin(a) * 0.5, 0.03), rng.uniform(0.045, 0.07), rng, squash=0.7, lumpy=0.5)
    _obj("au_nuggets", bm, [gold])


def build_titanium(rng, v):
    """Dark ilmenite / rutile blocks with a cool silvery metallic sheen and bright edges."""
    m = mat_rock2("ilmenite", (0.05, 0.055, 0.075), (0.26, 0.28, 0.36), rough=0.3, seed=v * 6.1, strata=0.15,
                  dust=(0.45, 0.40, 0.34), dust_amt=0.2, moss=0.15, gloss=0.25, grain=0.3, metal=0.7, bump=0.4,
                  flake={"color": (0.78, 0.84, 0.95), "scale": 30.0, "size": 0.34, "metal": 1.0, "rough": 0.18})
    rock_stack("ti", m, rng, base=(0.55, 0.5, 0.6), pieces=3, cuts=12, bumpy=0.08, ridge=0.07, round_k=0.014, rubble=12)


def build_salt(rng, v):
    """Off-white salt crust with glassy cubic and stepped halite crystals, some pink."""
    crust = mat_rock2("salt_crust", (0.46, 0.43, 0.40), (0.80, 0.77, 0.72), rough=0.8, seed=v * 2.2,
                      dust=(0.95, 0.9, 0.85), dust_amt=0.5, moss=0.0, lichen=0.0, grain=0.9, bump=0.6,
                      streak=(0.72, 0.60, 0.54), streak_amt=0.4)
    rock_stack("salt", crust, rng, base=(0.56, 0.5, 0.12), pieces=3, cuts=4, bumpy=0.25, sink=0.12, rubble=14, rubble_size=0.04)
    xm = mat_gem("halite", (0.90, 0.88, 0.82), transmission=0.8, rough=0.12, cloud=0.3, seed=v)
    pink = mat_gem("halite_pink", (0.94, 0.68, 0.64), transmission=0.8, rough=0.12, cloud=0.3, seed=v + 3)
    for mat, n, tag in ((xm, 18, "w"), (pink, 8, "p")):
        bm = bmesh.new()
        for i in range(n):
            a = rng.uniform(0, math.tau)
            r = 0.42 * math.sqrt(rng.random())
            s_ = rng.uniform(0.09, 0.24) * (1 - 0.6 * r)
            cube_bm(bm, (math.cos(a) * r, math.sin(a) * r * 0.9, 0.05 + s_ * 0.35), s_,
                    (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0, math.tau)))
        ob = _obj("halite_" + tag, bm, [mat], smooth=False)
        md = ob.modifiers.new("bevel", "BEVEL")
        md.width = 0.008
        md.segments = 2


def build_lithium(rng, v):
    """Pegmatite: coarse speckled granite with silvery mica and slender lilac lepidolite crystals."""
    host = mat_rock2("pegmatite", (0.60, 0.55, 0.52), (0.90, 0.86, 0.82), rough=0.6, seed=v * 4.4, grain=1.0,
                     dust=(0.82, 0.66, 0.52), dust_amt=0.3, moss=0.5, lichen=0.5, bump=0.5,
                     flake={"color": (0.10, 0.09, 0.10), "scale": 38.0, "size": 0.3, "metal": 0.0, "rough": 0.45})
    objs = rock_stack("li", host, rng, base=(0.52, 0.45, 0.26), pieces=3, cuts=7, rubble=10)
    xm = mat_gem("spodumene", (0.58, 0.26, 0.78), tip=(0.86, 0.62, 0.96), transmission=0.6, emit=0.15, cloud=0.6, rough=0.1, seed=v)
    crystal_cluster("spod_a", xm, rng, (0.05, 0.05, 0.12), 13, 0.85, 0.075, spread=0.22, tilt=0.8, sides=6, tip=0.25)
    crystal_cluster("spod_c", xm, rng, (0.3, 0.15, 0.08), 6, 0.5, 0.06, spread=0.12, tilt=0.9, sides=6, tip=0.25, up_bias=Vector((0.5, 0.2, 1)))
    crystal_cluster("spod_b", xm, rng, (-0.3, -0.2, 0.05), 6, 0.5, 0.055, spread=0.1, tilt=1.0, sides=6, tip=0.25, up_bias=Vector((-0.5, -0.3, 1)))
    mica = mat_simple("mica", (0.75, 0.74, 0.78), rough=0.2, metal=1.0, bump=0.3, scale=60)
    bm = bmesh.new()
    scatter_on(objs[0], rng, 10, lambda l, n: blob_bm(bm, l + n * 0.004, rng.uniform(0.02, 0.04), rng, squash=0.15, lumpy=0.3), 0.3)
    _obj("mica_books", bm, [mica])


def build_uranium(rng, v):
    """Pitchblende: near-black glossy rock with flaking yellow-green autunite crust that glows softly."""
    m = mat_rock2("pitchblende", (0.02, 0.022, 0.02), (0.11, 0.105, 0.09), rough=0.38, seed=v * 7.3, strata=0.1,
                  dust=(0.45, 0.40, 0.28), dust_amt=0.25, moss=0.3, lichen=0.0, gloss=0.4, grain=0.3, bump=0.4,
                  patch={"color": (0.50, 0.78, 0.06), "color2": (0.80, 1.0, 0.22), "scale": 4.0, "cover": 0.26, "emit": 1.3, "distort": 1.2})
    objs = rock_stack("u", m, rng, base=(0.5, 0.45, 0.4), pieces=3, cuts=8, bumpy=0.22, rubble=10)
    glow = mat_gem("autunite", (0.6, 1.0, 0.15), transmission=0.2, emit=2.2, rough=0.3, cloud=0.2, seed=v)
    bm = bmesh.new()

    def put(loc, nrm):
        q = nrm.to_track_quat("Z", "Y").to_matrix()
        for _ in range(rng.randint(2, 4)):
            off = q @ Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0))
            s_ = rng.uniform(0.015, 0.03)
            geo = bmesh.ops.create_cube(bm, size=1.0)
            mtx = Matrix.Translation(loc + off) @ q.to_4x4() @ Euler((0, 0, rng.uniform(0, 3))).to_matrix().to_4x4() @ Matrix.Diagonal((s_, s_, s_ * 0.25, 1))
            bmesh.ops.transform(bm, matrix=mtx, verts=geo["verts"])
    scatter_on(objs[0], rng, 24, put, 0.15)
    _obj("autunite_plates", bm, [glow], smooth=False)


def build_plant(rng, v):
    """Biomass: an elephant-ear jungle plant with a few fern fronds and seed pods."""
    leaf_m = mat_leaf("plant_leaf", [(0.0, (0.02, 0.16, 0.05)), (0.5, (0.05, 0.32, 0.08)), (1.0, (0.2, 0.5, 0.1))], translucency=0.4)
    stem_m = mat_simple("plant_stem", (0.18, 0.3, 0.08), rough=0.5, bump=0.1, scale=20)
    leaves = LeafSet()
    stems = bmesh.new()
    n = rng.randint(9, 12)
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.25, 0.25)
        out = Vector((math.cos(a), math.sin(a), 0))
        h = rng.uniform(0.35, 0.75)
        reach = rng.uniform(0.15, 0.32)
        top = out * reach + Vector((0, 0, h))
        pts = bezier_pts(Vector((0, 0, 0)), Vector((0, 0, h * 0.5)), out * reach * 0.5 + Vector((0, 0, h)), top, 8)
        tube_bm(stems, pts, [0.018 - 0.008 * k / 7 for k in range(8)], sides=8)
        ldir = (out + Vector((0, 0, rng.uniform(-0.2, 0.35)))).normalized()
        L = rng.uniform(0.38, 0.55) * (0.7 + 0.3 * h / 0.75)
        leaves.leaf(top, ldir, Vector((0, 0, 1)) - out * 0.3, L, L * 0.7, rng.random(), droop=0.35, fold=0.18,
                    shape="heart", segs=9, heart=0.5)
    for i in range(6):
        a = rng.uniform(0, math.tau)
        out = Vector((math.cos(a), math.sin(a), 0))
        base = out * 0.08
        L = rng.uniform(0.4, 0.6)
        # fern frond: rachis plus leaflets
        rach = [base + out * L * t + Vector((0, 0, 0.25 * L * math.sin(math.pi * t * 0.8) + 0.02)) for t in [k / 10 for k in range(11)]]
        tube_bm(stems, rach, [0.006] * 11, sides=5)
        for k in range(1, 10):
            t = k / 10
            p = rach[k]
            sideways = out.cross(Vector((0, 0, 1)))
            for s in (-1, 1):
                leaves.leaf(p, (sideways * s + out * 0.5).normalized(), Vector((0, 0, 1)), 0.11 * (1 - t * 0.7), 0.035,
                            0.3 + 0.4 * rng.random(), droop=0.3, fold=0.1, shape="lance", segs=3)
    _obj("plant_stems", stems, [stem_m])
    leaves.finish("plant_leaves", leaf_m)
    pod = mat_simple("plant_pod", (0.95, 0.35, 0.08), rough=0.35, coat=0.6, emit=0.4, scale=40)
    bm = bmesh.new()
    for i in range(rng.randint(3, 5)):
        a = rng.uniform(0, math.tau)
        blob_bm(bm, (math.cos(a) * 0.06, math.sin(a) * 0.06, rng.uniform(0.12, 0.25)), rng.uniform(0.03, 0.045), rng, squash=1.3, lumpy=0.1)
    _obj("plant_pods", bm, [pod])


# ================================================================ builders: trees

def _branch_tree(rng, height, trunk_r, bark, leaf_m, crown, buttress=0.0, leaves_per=350, leaf_size=0.22,
                 shape="ellipse", lean=0.15, branches=6, branch_lo=0.45, sub_crowns=True, sub_scale=(0.45, 0.65), sub_flat=0.8):
    trunk = bmesh.new()
    bend = Vector((rng.uniform(-lean, lean), rng.uniform(-lean, lean), 0))
    pts = [Vector((0, 0, -0.05))] + [Vector((0, 0, 0)) + bend * (t * t) * height + Vector((0, 0, t * height)) for t in [k / 14 for k in range(1, 15)]]
    radii = [trunk_r * (1 - 0.6 * (k / 14)) for k in range(15)]

    def radial(t, a):
        flare = 1.0 + 0.6 * math.exp(-t * 14)
        if buttress:
            flare += buttress * math.exp(-t * 7) * max(0.0, math.cos(5 * a + 0.4)) ** 4
        return flare
    tube_bm(trunk, pts, radii, sides=20, radial=radial)
    leaves = LeafSet()
    top = pts[-1]
    crowns = [(top + Vector((0, 0, crown[2] * 0.35)), crown)]
    for i in range(branches):
        t = rng.uniform(branch_lo, 0.9)
        k = int(t * 14)
        base = pts[k]
        a = math.tau * i / branches + rng.uniform(-0.4, 0.4)
        out = Vector((math.cos(a), math.sin(a), 0))
        L = height * rng.uniform(0.25, 0.38) * (1.1 - t * 0.4)
        end = base + out * L + Vector((0, 0, L * rng.uniform(0.45, 0.8)))
        bp = bezier_pts(base, base + out * L * 0.3 + Vector((0, 0, L * 0.1)), end - out * L * 0.2, end, 8)
        r0 = radii[k] * 0.45
        tube_bm(trunk, bp, [r0 * (1 - 0.75 * j / 7) for j in range(8)], sides=10)
        if sub_crowns:
            s = rng.uniform(*sub_scale)
            crowns.append((end + Vector((0, 0, crown[2] * 0.2 * s)), (crown[0] * s, crown[1] * s, crown[2] * s * sub_flat)))
    for c, rads in crowns:
        vol = rads[0] * rads[1] * rads[2] / (crown[0] * crown[1] * crown[2])
        leaf_cloud(leaves, rng, c, rads, int(leaves_per * (0.35 + 0.65 * vol)), leaf_size, shape=shape,
                   rnd_bias=rng.uniform(-0.25, 0.2))
    _obj("trunk", trunk, [bark])
    leaves.finish("leaves", leaf_m)
    return pts


def build_tree_jungle(rng, v):
    bark = mat_bark("bark_jungle", (0.12, 0.09, 0.07), (0.38, 0.33, 0.27), stretch=3.0, seed=v, moss=(0.12, 0.3, 0.06))
    leaf = mat_leaf("leaf_jungle", [(0.0, (0.015, 0.12, 0.03)), (0.45, (0.04, 0.28, 0.06)), (0.8, (0.12, 0.42, 0.06)), (1.0, (0.3, 0.5, 0.08))],
                    translucency=0.35)
    _branch_tree(rng, height=rng.uniform(3.4, 4.0), trunk_r=0.2, bark=bark, leaf_m=leaf, crown=(0.75, 0.75, 0.42),
                 buttress=1.4, leaves_per=700, leaf_size=0.17, branches=7, branch_lo=0.55, sub_scale=(0.8, 1.1), sub_flat=0.55)


def build_tree_golden(rng, v):
    bark = mat_bark("bark_golden", (0.2, 0.16, 0.13), (0.72, 0.66, 0.58), stretch=1.5, seed=v)
    leaf = mat_leaf("leaf_golden", [(0.0, (0.42, 0.14, 0.02)), (0.45, (0.78, 0.40, 0.03)), (0.85, (0.95, 0.66, 0.10)), (1.0, (1.0, 0.82, 0.3))],
                    translucency=0.45, rough=0.4)
    h = rng.uniform(3.6, 4.3)
    trunk = bmesh.new()
    pts = [Vector((0, 0, -0.05))] + [Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), t * h)) for t in [k / 14 for k in range(1, 15)]]
    tube_bm(trunk, pts, [0.14 * (1 - 0.8 * k / 14) for k in range(15)], sides=16, radial=lambda t, a: 1 + 0.5 * math.exp(-t * 14))
    leaves = LeafSet()
    # tiered, upward-sweeping crown: shorter branches higher up, like a spire
    tiers = 7
    for ti in range(tiers):
        t = 0.4 + 0.55 * ti / (tiers - 1)
        z = t * h
        rad = 1.05 * (1 - t) + 0.25
        for b in range(5):
            a = math.tau * (b / 5) + ti * 0.9 + rng.uniform(-0.3, 0.3)
            out = Vector((math.cos(a), math.sin(a), 0))
            base = Vector((0, 0, z))
            end = base + out * rad + Vector((0, 0, rad * 0.35))
            bp = bezier_pts(base, base + out * rad * 0.4, end - out * rad * 0.2 - Vector((0, 0, 0.05)), end, 6)
            tube_bm(trunk, bp, [0.03 * (1 - 0.7 * j / 5) for j in range(6)], sides=6)
            leaf_cloud(leaves, rng, end - out * rad * 0.2 + Vector((0, 0, 0.05)), (rad * 0.4, rad * 0.4, 0.2), int(75 * (rad + 0.3)), 0.12,
                       shape="ellipse", up=0.9, droop=0.15)
    leaf_cloud(leaves, rng, (0, 0, h + 0.1), (0.25, 0.25, 0.35), 80, 0.11, up=0.9)
    _obj("trunk", trunk, [bark])
    leaves.finish("leaves", leaf)


def build_tree_palm(rng, v):
    bark = mat_bark("bark_palm", (0.22, 0.17, 0.12), (0.52, 0.44, 0.33), stretch=1.0, seed=v)
    leaf = mat_leaf("leaf_palm", [(0.0, (0.05, 0.2, 0.05)), (0.5, (0.12, 0.38, 0.08)), (1.0, (0.35, 0.5, 0.12))], translucency=0.4, rough=0.35)
    h = rng.uniform(3.4, 4.1)
    a = rng.uniform(0, math.tau)
    lean = Vector((math.cos(a), math.sin(a), 0)) * h * rng.uniform(0.15, 0.25)
    pts = bezier_pts(Vector((0, 0, -0.05)), Vector((0, 0, h * 0.4)), lean * 0.6 + Vector((0, 0, h * 0.8)), lean + Vector((0, 0, h)), 30)
    trunk = bmesh.new()
    tube_bm(trunk, pts, [0.15 * (1 - 0.35 * k / 29) for k in range(30)], sides=18,
            radial=lambda t, ang: (1 + 0.5 * math.exp(-t * 18)) * (1 + 0.07 * max(0.0, math.sin(t * 80)) ** 3))
    top = pts[-1]
    leaves = LeafSet()
    fronds = rng.randint(11, 14)
    for i in range(fronds):
        fa = math.tau * i / fronds + rng.uniform(-0.15, 0.15)
        out = Vector((math.cos(fa), math.sin(fa), 0))
        L = rng.uniform(1.5, 2.0)
        rise = rng.uniform(0.2, 0.75)
        rach = [top + out * L * t + Vector((0, 0, L * (rise * t - (rise + 0.55) * t * t))) for t in [k / 16 for k in range(17)]]
        tube_bm(trunk, rach, [0.022 * (1 - 0.8 * k / 16) for k in range(17)], sides=6)
        side = out.cross(Vector((0, 0, 1)))
        for k in range(1, 16):
            t = k / 16
            p = rach[k]
            tang = (rach[k + 1] - rach[k - 1]).normalized()
            for s in (-1, 1):
                d = (side * s * 0.9 + tang * 0.6 - Vector((0, 0, 0.35))).normalized()
                leaves.leaf(p, d, Vector((0, 0, 1)), 0.62 * math.sin(math.pi * (0.15 + 0.8 * t)) + 0.05, 0.065,
                            min(1, t * 0.6 + rng.random() * 0.4), droop=0.35, fold=0.35, shape="lance", segs=5)
    _obj("trunk", trunk, [bark])
    leaves.finish("leaves", leaf)
    fruit = mat_simple("palm_fruit", (0.9, 0.38, 0.06), rough=0.3, coat=0.7, emit=0.3, scale=30)
    bm = bmesh.new()
    for i in range(rng.randint(5, 8)):
        fa = rng.uniform(0, math.tau)
        blob_bm(bm, top + Vector((math.cos(fa) * 0.12, math.sin(fa) * 0.12, -0.12 - rng.uniform(0, 0.08))), 0.07, rng, squash=1.15, lumpy=0.08)
    _obj("fruit", bm, [fruit])


BUILDERS = {name: globals()["build_" + name] for name in DEPOSIT_TYPES + TREE_TYPES}


# ================================================================ scene, camera, light

def _world(scene):
    w = bpy.data.worlds.get("res_world") or bpy.data.worlds.new("res_world")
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
    els[0].color = (0.20, 0.27, 0.09, 1)  # green-gold bounce from the vegetation
    els[1].position = 0.75
    els[1].color = (0.35, 0.5, 0.75, 1)
    mid = els.new(0.52)
    mid.color = (1.0, 0.85, 0.6, 1)
    mapr = nt.nodes.new("ShaderNodeMapRange")
    mapr.inputs["From Min"].default_value = -1.0
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mapr.inputs["Value"])
    nt.links.new(mapr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.55
    nt.links.new(bg.outputs[0], out.inputs[0])
    scene.world = w


def _lights(scene, scale):
    """Same key/rim/fill as the colonist; rim and fill move out with the object's size."""
    def light(name, kind, energy, color, direction, loc=None, size=None):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = color
        if kind == "SUN":
            ld.angle = size
        else:
            ld.size = size
            ld.use_shadow = False
        ob = _link(bpy.data.objects.new(name, ld))
        if loc:
            ob.location = loc
        ob.rotation_euler = Vector(direction).normalized().to_track_quat("-Z", "Y").to_euler()
        return ob
    k = scale
    light("res_key", "SUN", 3.6, (1.0, 0.94, 0.86), (0.32, 0.22, -1.0), size=math.radians(4))
    light("res_rim", "AREA", 260.0 * k * k, (0.6, 0.78, 1.0), (-1.2, -1.6, -0.9), loc=(1.2 * k, 1.6 * k, 2.6 * k), size=1.5 * k)
    light("res_fill", "AREA", 90.0 * k * k, (1.0, 0.8, 0.6), (1.5, -0.6, -0.4), loc=(-1.6 * k, -1.2 * k, 1.4 * k), size=2.0 * k)


def _camera(scene, cell, anchor, ppm=PPM):
    cd = bpy.data.cameras.new("res_cam")
    cd.type = "ORTHO"
    cd.sensor_fit = "HORIZONTAL"
    cd.ortho_scale = cell[0] / ppm
    cam = _link(bpy.data.objects.new("res_cam", cd))
    cam.rotation_euler = Euler((math.radians(CAM_PITCH), 0, 0))
    rot = cam.rotation_euler.to_matrix()
    fwd = rot @ Vector((0, 0, -1))
    up = rot @ Vector((0, 1, 0))
    right = rot @ Vector((1, 0, 0))
    # Put the origin at the anchor pixel: shift the view centre away from it.
    dx = (cell[0] / 2 - anchor[0]) / ppm
    dy = (anchor[1] - cell[1] / 2) / ppm
    centre = right * dx + up * dy
    cam.location = centre - fwd * 20
    cd.clip_end = 60
    scene.camera = cam
    return cam


def _render_settings(scene, cell):
    r = scene.render
    r.engine = "CYCLES"
    scene.cycles.device = "CPU"
    r.threads_mode = "FIXED"
    r.threads = max(1, int((os.cpu_count() or 2) * 0.6))  # about 60% of the PC
    r.resolution_x, r.resolution_y = cell
    r.resolution_percentage = 100
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    r.image_settings.color_depth = "8"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.max_bounces = 8
    scene.cycles.transmission_bounces = 8
    vs = scene.view_settings
    try:
        vs.view_transform = "AgX"
        try:
            vs.look = "AgX - Base Contrast"
        except TypeError:
            pass
    except TypeError:
        vs.view_transform = "Filmic"
    # Deposits sit on unlit painted ground, so expose a bit darker than the
    # colonist (whose grey suit is tinted afterwards) to keep their real colours.
    vs.exposure = EXPOSURE
    r.filter_size = 1.2


def setup():
    """Fresh scene with nothing in it yet."""
    old = bpy.data.scenes.get(SCENE)
    if old:
        for ob in list(old.collection.all_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.scenes.remove(old)
    scene = bpy.data.scenes.new(SCENE)
    S.clear()
    S["scene"] = scene
    S["objs"] = []
    if bpy.context.window:
        bpy.context.window.scene = scene
    _world(scene)
    return scene


def _clear():
    scene = S["scene"]
    for ob in list(scene.collection.all_objects):
        data = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if data is not None and data.users == 0:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Light):
                bpy.data.lights.remove(data)
            elif isinstance(data, bpy.types.Camera):
                bpy.data.cameras.remove(data)
    S["objs"] = []


def build(kind, variant):
    """Builds one resource variant with its own camera and lights."""
    if "scene" not in S or S["scene"].name not in bpy.data.scenes:
        setup()
    _clear()
    scene = S["scene"]
    tree = kind.startswith("tree_")
    cell, anchor = (TREE_CELL, TREE_ANCHOR) if tree else (DEPOSIT_CELL, DEPOSIT_ANCHOR)
    rng = random.Random("%s-%d" % (kind, variant))
    BUILDERS[kind](rng, variant)
    if not tree:
        add_mound(rng, soil=MOUND_SOIL.get(kind, SOIL), grass=60 if kind == "plant" else 240)
    _lights(scene, 2.2 if tree else 1.0)
    _camera(scene, cell, anchor, PPM if tree else DEPOSIT_PPM)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=12.0 if tree else 4.0)
    ground = _obj("res_ground", bm, [])
    ground.is_shadow_catcher = True
    _render_settings(scene, cell)
    return {"objects": len(S["objs"]), "verts": sum(len(o.data.vertices) for o in S["objs"] if o.type == "MESH")}


def _render(path):
    scene = S["scene"]
    scene.render.filepath = path
    if bpy.context.window:
        bpy.context.window.scene = scene
    bpy.ops.render.render(write_still=True, scene=scene.name)


def render_one(kind, variant, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    info = build(kind, variant)
    _render(os.path.join(out_dir, "%s_v%d.png" % (kind, variant)))
    return info


def render_preview(kind, variant, path, zoom=2):
    """Bigger render of one variant for checking detail."""
    info = build(kind, variant)
    r = S["scene"].render
    r.resolution_x *= zoom
    r.resolution_y *= zoom
    _render(path)
    return info
