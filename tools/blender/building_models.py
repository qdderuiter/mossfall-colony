"""Original low-poly models for the buildings and the drone, built from bevelled primitives (bpy, headless).

Used by export_glb.py. Footprint is about one grid cell (1.47 m); Blender Z is up and the front of every
model faces -Y, which becomes +Z (toward the camera) in the glb. Part names carry hints for the game:
- `anim_*`  node the game rotates or moves (drill bit, fan, rotors, solar tracker).
- `lamp_*`  empty where the game puts an OmniLight3D.
- `emit_*`  material that glows; the game raises its emission at night or when the machine runs.
"""
import bpy
import math

# sRGB palette shared by all buildings: warm off-white hull, slate trim, one accent per machine.
HULL = (0.84, 0.85, 0.82)
SLATE = (0.20, 0.23, 0.26)
STEEL = (0.52, 0.55, 0.58)
RUBBER = (0.08, 0.08, 0.09)
WOOD = (0.62, 0.45, 0.28)
GLASS = (0.30, 0.68, 0.82)
AMBER = (0.95, 0.66, 0.20)
HAZARD = (0.92, 0.72, 0.12)
GREEN = (0.30, 0.55, 0.38)


def _lin(c):
	return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


class Kit:
	"""Collects the objects of one model and creates materials on demand."""

	def __init__(self):
		bpy.ops.wm.read_factory_settings(use_empty=True)
		self.objs = []
		self._mats = {}

	def mat(self, name, col, rough=0.5, metal=0.0, emit=0.0, alpha=1.0):
		key = (name, col, rough, metal, emit, alpha)
		if key in self._mats:
			return self._mats[key]
		m = bpy.data.materials.new(name)
		m.use_nodes = True
		b = m.node_tree.nodes["Principled BSDF"]
		b.inputs["Base Color"].default_value = (*_lin(col), 1.0)
		b.inputs["Roughness"].default_value = rough
		b.inputs["Metallic"].default_value = metal
		if emit:
			b.inputs["Emission Color"].default_value = (*_lin(col), 1.0)
			b.inputs["Emission Strength"].default_value = emit
		if alpha < 1.0:
			b.inputs["Alpha"].default_value = alpha
		self._mats[key] = m
		return m

	def _finish(self, mat, name, bevel, parent, smooth=True):
		o = bpy.context.active_object
		o.name = name
		o.data.materials.append(mat)
		if bevel:
			md = o.modifiers.new("bevel", "BEVEL")
			md.width = bevel
			md.segments = 3
			md.limit_method = "ANGLE"
		if smooth:
			bpy.ops.object.shade_smooth()
		if parent is not None:
			o.parent = parent
		self.objs.append(o)
		return o

	def box(self, name, size, loc, mat, rot=(0, 0, 0), bevel=0.02, parent=None):
		bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
		bpy.context.active_object.scale = size
		bpy.ops.object.transform_apply(scale=True)
		return self._finish(mat, name, bevel, parent, smooth=False)

	def cyl(self, name, r, depth, loc, mat, rot=(0, 0, 0), seg=32, r2=None, bevel=0.015, parent=None):
		if r2 is None:
			bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=seg)
		else:
			bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=seg)
		return self._finish(mat, name, bevel, parent)

	def sphere(self, name, r, loc, mat, scale=(1, 1, 1), parent=None, seg=32):
		bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
		bpy.context.active_object.scale = scale
		bpy.ops.object.transform_apply(scale=True)
		return self._finish(mat, name, 0.0, parent)

	def dome(self, name, r, loc, mat, height_scale=1.0, parent=None, seg=40):
		"""Upper half of a sphere (open at the bottom), r wide and r * height_scale tall."""
		import bmesh
		bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
		o = bpy.context.active_object
		bm = bmesh.new()
		bm.from_mesh(o.data)
		bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -1e-4], context="VERTS")
		bm.to_mesh(o.data)
		bm.free()
		o.scale = (1, 1, height_scale)
		bpy.ops.object.transform_apply(scale=True)
		return self._finish(mat, name, 0.0, parent)

	def beam(self, name, p0, p1, thick, mat, parent=None):
		"""A round strut from point p0 to p1."""
		import mathutils
		a, b = mathutils.Vector(p0), mathutils.Vector(p1)
		d = b - a
		rot = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
		return self.cyl(name, thick, d.length, tuple((a + b) / 2), mat, rot=tuple(rot), seg=10, bevel=0.0, parent=parent)

	def torus(self, name, major, minor, loc, mat, rot=(0, 0, 0), parent=None):
		bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc, rotation=rot,
			major_segments=40, minor_segments=12)
		return self._finish(mat, name, 0.0, parent)

	def empty(self, name, loc, parent=None):
		o = bpy.data.objects.new(name, None)
		bpy.context.scene.collection.objects.link(o)
		o.location = loc
		if parent is not None:
			o.parent = parent
		self.objs.append(o)
		return o


def _plinth(k, w, d, h=0.08, col=SLATE):
	return k.box("plinth", (w, d, h), (0, 0, h / 2), k.mat("plinth", col, 0.7), bevel=0.02)


def _crate(k):
	wood = k.mat("crate_panel", WOOD, 0.7)
	trim = k.mat("crate_trim", SLATE, 0.45, 0.5)
	k.box("body", (1.04, 1.04, 0.74), (0, 0, 0.47), wood, bevel=0.03)
	k.box("lid", (1.1, 1.1, 0.07), (0, 0, 0.88), k.mat("crate_lid", (0.70, 0.54, 0.34), 0.6), bevel=0.025)
	for sx in (-1, 1):
		for sy in (-1, 1):
			k.box("post", (0.09, 0.09, 0.8), (sx * 0.49, sy * 0.49, 0.47), trim, bevel=0.015)
	for z in (0.3, 0.62):  # horizontal planks seams read as dark bands
		k.box("band", (1.07, 1.07, 0.035), (0, 0, z), k.mat("crate_band", (0.45, 0.32, 0.20), 0.8), bevel=0.0)
	k.box("label", (0.34, 0.02, 0.2), (0, -0.54, 0.5), k.mat("crate_label", GREEN, 0.5), bevel=0.0)
	k.box("handle", (0.3, 0.05, 0.05), (0, -0.55, 0.7), trim, bevel=0.01)
	_plinth(k, 1.2, 1.2, 0.05)


def _finish(k, name, linear_rgb, rough=0.5, metal=0.1):
	"""Material from a linear RGB colour. Kit.mat expects sRGB and converts it back to linear for the shader."""
	srgb = tuple(1.055 * channel ** (1 / 2.4) - 0.055 for channel in linear_rgb)
	return k.mat(name, srgb, rough, metal)


def _smelter(k):
	body = _finish(k, "smelter_shell", (0.87, 0.82, 0.67))  # same ivory as the drill head
	band = _finish(k, "smelter_band", (0.98, 0.20, 0.024))
	graphite = _finish(k, "smelter_graphite", (0.05, 0.05, 0.055), 0.6, 0.3)
	dark = k.mat("smelter_dark", SLATE, 0.6, 0.4)
	glow = k.mat("emit_furnace", (1.0, 0.45, 0.12), 0.4, emit=3.0)
	_plinth(k, 1.25, 1.25)
	k.cyl("furnace", 0.5, 0.95, (0, 0.05, 0.58), body)
	k.cyl("furnace_cap", 0.46, 0.1, (0, 0.05, 1.1), dark, bevel=0.03)
	k.torus("furnace_band", 0.51, 0.025, (0, 0.05, 0.4), band)
	k.torus("furnace_band2", 0.51, 0.025, (0, 0.05, 0.8), band)
	k.box("mouth_frame", (0.5, 0.12, 0.42), (0, -0.46, 0.5), graphite, bevel=0.03)
	k.box("mouth_glow", (0.36, 0.06, 0.26), (0, -0.53, 0.5), glow, bevel=0.0)
	k.empty("lamp_furnace", (0, -0.7, 0.55))
	k.cyl("chimney", 0.13, 0.75, (0.22, 0.32, 1.35), dark, seg=20)
	k.cyl("chimney_lip", 0.17, 0.06, (0.22, 0.32, 1.72), body, seg=20, bevel=0.01)
	k.box("hopper", (0.36, 0.3, 0.22), (-0.3, 0.38, 1.0), k.mat("smelter_hopper", HAZARD, 0.5, 0.2), rot=(0.25, 0, 0))
	k.cyl("pipe", 0.05, 0.5, (-0.46, 0.0, 0.3), k.mat("pipe", STEEL, 0.35, 0.8), rot=(0, math.pi / 2, 0), seg=14)


def _drill(k):
	ivory = _finish(k, "drill_ivory", (0.87, 0.82, 0.67))
	orange = _finish(k, "drill_orange", (0.98, 0.20, 0.024))
	steel = k.mat("drill_steel", STEEL, 0.3, 0.9)
	dark = k.mat("drill_dark", SLATE, 0.55, 0.5)
	_plinth(k, 1.3, 1.3, 0.08)
	k.box("motor", (0.62, 0.52, 0.4), (0, 0.1, 0.32), orange, bevel=0.04)
	k.box("stripe", (0.64, 0.54, 0.07), (0, 0.1, 0.25), k.mat("hazard_black", RUBBER, 0.6), bevel=0.0)
	for sx in (-1, 1):
		k.box("rail", (0.08, 0.1, 1.45), (sx * 0.36, 0.3, 0.8), dark, bevel=0.015)
	k.box("head", (0.84, 0.3, 0.2), (0, 0.3, 1.42), ivory, bevel=0.03)
	k.cyl("gear_housing", 0.2, 0.28, (0, 0.18, 1.2), steel, rot=(math.pi / 2, 0, 0), seg=24)
	bit = k.empty("anim_drill_bit", (0, -0.1, 0.9))  # rotates around its local Z, bobs down in work
	k.cyl("bit_shaft", 0.07, 0.5, (0, 0, 0.0), steel, seg=16, parent=bit)
	k.cyl("bit_cone", 0.14, 0.62, (0, 0, -0.5), steel, seg=16, r2=0.015, parent=bit)
	for i in range(3):  # spiral flutes as tilted fins
		a = i * math.tau / 3
		k.box("flute", (0.04, 0.2, 0.28), (math.cos(a) * 0.1, math.sin(a) * 0.1, -0.35), steel, rot=(0.3, 0, a), bevel=0.0, parent=bit)
	k.box("hopper", (0.3, 0.3, 0.26), (0.4, -0.25, 0.28), k.mat("drill_bin", (0.45, 0.50, 0.55), 0.5, 0.4), bevel=0.03)
	k.empty("lamp_drill", (0.0, -0.4, 1.55))
	k.sphere("beacon", 0.05, (0.0, -0.4, 1.55), k.mat("emit_beacon", (1.0, 0.35, 0.2), 0.3, emit=2.5))


def _drone_hub(k):
	hull = k.mat("hub_hull", HULL, 0.4, 0.2)
	dark = k.mat("hub_dark", SLATE, 0.5, 0.5)
	blue = k.mat("emit_hub", (0.35, 0.8, 1.0), 0.3, emit=2.5)
	_plinth(k, 1.3, 1.3, 0.06)
	k.cyl("pad", 0.62, 0.1, (0, 0, 0.11), dark, seg=40)
	k.torus("pad_ring", 0.5, 0.025, (0, 0, 0.17), blue)
	k.cyl("tower", 0.2, 1.0, (0, 0.3, 0.7), hull, seg=28, r2=0.15)
	k.cyl("tower_band", 0.21, 0.07, (0, 0.3, 0.95), dark, seg=28, bevel=0.01)
	k.sphere("tower_top", 0.22, (0, 0.3, 1.25), hull, scale=(1, 1, 0.7))
	k.sphere("eye", 0.07, (0, 0.1, 1.28), blue, seg=16)
	k.cyl("mast", 0.015, 0.55, (0, 0.3, 1.6), dark, seg=8)
	k.empty("lamp_hub", (0, 0.1, 1.4))
	for i, a in enumerate((0.9, 2.2, 3.5, 4.8)):  # four marker lights on the pad
		k.sphere("pad_light%d" % i, 0.04, (math.cos(a) * 0.5, math.sin(a) * 0.5 - 0.1, 0.18), blue, seg=8)
	dish = k.cyl("dish", 0.2, 0.05, (0.0, 0.3, 1.5), hull, rot=(0.7, 0, 0), seg=24, r2=0.05)


def _solar(k):
	cell = k.mat("solar_cell", (0.10, 0.17, 0.42), 0.25, 0.3)
	frame = k.mat("solar_frame", (0.72, 0.74, 0.76), 0.35, 0.8)
	dark = k.mat("solar_post", SLATE, 0.5, 0.5)
	_plinth(k, 1.2, 1.0, 0.07)
	k.box("post", (0.12, 0.12, 0.55), (0, 0.1, 0.35), dark, bevel=0.015)
	tracker = k.empty("anim_panel", (0, 0.1, 0.65))  # tilts toward the sun
	tracker.rotation_euler = (-0.5, 0, 0)
	k.box("panel", (1.25, 0.82, 0.05), (0, 0, 0.0), frame, bevel=0.015, parent=tracker)
	k.box("cells", (1.15, 0.72, 0.012), (0, 0, 0.03), cell, bevel=0.0, parent=tracker)
	for i in range(-2, 3):  # grid lines
		k.box("gridv", (0.012, 0.72, 0.014), (i * 0.23, 0, 0.034), frame, bevel=0.0, parent=tracker)
	for j in (-1, 0, 1):
		k.box("gridh", (1.15, 0.012, 0.014), (0, j * 0.18, 0.034), frame, bevel=0.0, parent=tracker)
	k.box("inverter", (0.26, 0.2, 0.22), (0.46, 0.3, 0.17), k.mat("solar_box", HULL, 0.5, 0.2), bevel=0.02)


def _battery(k):
	cell_glass = k.mat("battery_glass", AMBER, 0.15, 0.0, alpha=1.0)
	glow = k.mat("emit_battery", (1.0, 0.72, 0.25), 0.2, emit=1.6)
	dark = k.mat("battery_dark", SLATE, 0.45, 0.6)
	_plinth(k, 1.25, 1.1, 0.08)
	k.box("rack", (1.1, 0.85, 0.14), (0, 0, 0.15), dark, bevel=0.03)
	for i, x in enumerate((-0.36, 0.0, 0.36)):
		k.cyl("cell_core%d" % i, 0.14, 0.78, (x, 0.0, 0.65), glow, seg=24, bevel=0.0)
		k.cyl("cell_glass%d" % i, 0.18, 0.84, (x, 0.0, 0.65), cell_glass, seg=24, bevel=0.02)
		k.cyl("cell_cap%d" % i, 0.19, 0.07, (x, 0.0, 1.1), dark, seg=24, bevel=0.01)
		k.cyl("cell_foot%d" % i, 0.19, 0.07, (x, 0.0, 0.25), dark, seg=24, bevel=0.01)
	k.box("bus", (1.0, 0.08, 0.08), (0, 0.0, 1.17), k.mat("bus", STEEL, 0.3, 0.9), bevel=0.01)
	k.box("meter", (0.36, 0.05, 0.16), (0, -0.46, 0.3), k.mat("battery_meter", HULL, 0.5), bevel=0.01)
	k.box("meter_led", (0.26, 0.02, 0.05), (0, -0.49, 0.3), k.mat("emit_led", (0.4, 1.0, 0.5), 0.3, emit=2.0), bevel=0.0)
	k.empty("lamp_battery", (0, -0.55, 0.9))


def _oxygen_gen(k):
	hull = k.mat("o2_hull", HULL, 0.38, 0.2)
	dark = k.mat("o2_dark", SLATE, 0.5, 0.5)
	cyan = k.mat("emit_o2", (0.4, 0.9, 1.0), 0.25, emit=2.2)
	_plinth(k, 1.3, 1.2)
	k.cyl("tank", 0.38, 1.0, (-0.24, 0.12, 0.68), hull, seg=32)
	k.sphere("tank_top", 0.38, (-0.24, 0.12, 1.18), hull, scale=(1, 1, 0.45))
	k.torus("tank_band", 0.385, 0.03, (-0.24, 0.12, 0.5), dark)
	k.torus("tank_band2", 0.385, 0.03, (-0.24, 0.12, 0.9), dark)
	k.box("machine", (0.55, 0.65, 0.62), (0.38, -0.05, 0.4), k.mat("o2_machine", (0.50, 0.72, 0.78), 0.45, 0.3), bevel=0.04)
	k.box("window", (0.3, 0.03, 0.2), (0.38, -0.39, 0.46), cyan, bevel=0.0)
	k.empty("lamp_o2", (0.38, -0.6, 0.55))
	fan = k.empty("anim_fan", (0.38, -0.05, 0.74))  # spins around Z
	k.cyl("fan_hub", 0.05, 0.05, (0, 0, 0), dark, seg=12, parent=fan)
	for i in range(4):
		a = i * math.pi / 2
		k.box("fan_blade", (0.2, 0.06, 0.012), (math.cos(a) * 0.11, math.sin(a) * 0.11, 0), dark, rot=(0, 0.25, a), bevel=0.0, parent=fan)
	k.torus("fan_ring", 0.17, 0.015, (0.38, -0.05, 0.74), hull)
	k.cyl("pipe_a", 0.05, 0.5, (0.05, 0.12, 0.35), k.mat("o2_pipe", STEEL, 0.3, 0.85), rot=(0, math.pi / 2, 0), seg=14)
	k.cyl("vent", 0.06, 0.25, (0.5, 0.18, 0.84), dark, seg=14)


def _crash_pod(k):
	hull = k.mat("pod_hull", (0.88, 0.88, 0.90), 0.35, 0.3)
	scorch = k.mat("pod_scorch", (0.22, 0.20, 0.20), 0.7, 0.3)
	glass = k.mat("emit_pod_window", (0.35, 0.8, 0.95), 0.1, emit=1.0)
	trim = k.mat("pod_trim", (0.78, 0.40, 0.18), 0.45, 0.3)
	k.cyl("scorch", 1.0, 0.04, (0, 0.1, 0.02), k.mat("pod_scorch_ground", (0.18, 0.14, 0.11), 0.95), seg=48, bevel=0.0)
	k.sphere("hull", 0.85, (0, 0.1, 0.66), hull, scale=(1, 1.15, 0.78), seg=48)
	k.sphere("nose_scorch", 0.5, (0, 0.45, 0.52), scorch, scale=(1.0, 0.7, 0.8))
	k.torus("hull_ring", 0.82, 0.04, (0, 0.0, 0.66), trim, rot=(math.radians(8), 0, 0))
	k.sphere("window", 0.3, (0.15, -0.72, 0.9), glass, scale=(1.0, 0.35, 0.8))
	k.torus("window_rim", 0.3, 0.035, (0.15, -0.76, 0.9), trim, rot=(math.pi / 2 - 0.2, 0, 0))
	k.box("hatch", (0.5, 0.05, 0.42), (-0.35, -0.8, 0.55), trim, rot=(0, 0, 0.35), bevel=0.02)
	k.cyl("antenna", 0.02, 0.7, (-0.4, 0.2, 1.3), k.mat("pod_ant", STEEL, 0.3, 0.8), seg=8)
	k.sphere("antenna_tip", 0.05, (-0.4, 0.2, 1.67), k.mat("emit_pod_tip", (1.0, 0.4, 0.3), 0.3, emit=2.5), seg=10)
	k.empty("lamp_pod", (0.15, -0.9, 0.95))


def _drone(k):
	hull = k.mat("drone_hull", HULL, 0.35, 0.2)
	dark = k.mat("drone_dark", SLATE, 0.5, 0.5)
	eye = k.mat("emit_drone_eye", (0.3, 0.85, 1.0), 0.2, emit=3.0)
	k.sphere("body", 0.16, (0, 0, 0.0), hull, scale=(1.0, 1.1, 0.8), seg=24)
	k.sphere("eye", 0.07, (0, -0.15, 0.02), eye, scale=(1.0, 0.5, 1.0), seg=12)
	k.torus("belly_ring", 0.13, 0.015, (0, 0, -0.1), dark)
	k.box("claw_mount", (0.1, 0.1, 0.05), (0, 0, -0.17), dark, bevel=0.01)
	for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
		x, y = sx * 0.28, sy * 0.28
		a = math.atan2(sy, sx)
		k.box("arm%d" % i, (0.3, 0.035, 0.03), (x / 2, y / 2, 0.06), dark, rot=(0, 0, a), bevel=0.005)
		rotor = k.empty("anim_rotor_%d" % i, (x, y, 0.1))
		k.cyl("rotor_hub", 0.025, 0.04, (0, 0, 0), dark, seg=10, parent=rotor)
		k.box("rotor_blade", (0.24, 0.035, 0.008), (0, 0, 0.025), k.mat("rotor_blade", (0.7, 0.8, 0.9), 0.3), bevel=0.0, parent=rotor)
	k.empty("lamp_drone", (0, -0.2, 0.0))


def _shore_pump(k):
	hull = k.mat("pump_hull", (0.26, 0.45, 0.50), 0.5, 0.35)
	dark = k.mat("pump_dark", SLATE, 0.55, 0.5)
	steel = k.mat("pump_steel", STEEL, 0.3, 0.85)
	glass = k.mat("emit_level", (0.25, 0.80, 0.78), 0.1, emit=1.4)
	trim = k.mat("pump_trim", STEEL, 0.4, 0.5)
	_plinth(k, 1.2, 1.1, 0.06)
	for sx in (-1, 1):  # four short legs
		for sy in (-1, 1):
			k.box("leg", (0.09, 0.09, 0.3), (sx * 0.3, sy * 0.24, 0.2), dark, bevel=0.012)
	k.box("housing", (0.84, 0.66, 0.46), (0, 0.04, 0.57), hull, bevel=0.05)
	k.box("housing_lid", (0.9, 0.72, 0.06), (0, 0.04, 0.83), trim, bevel=0.02)
	k.box("motor", (0.34, 0.3, 0.26), (-0.18, 0.08, 1.0), k.mat("pump_motor", HAZARD, 0.5, 0.15), bevel=0.04)
	k.cyl("motor_cap", 0.1, 0.08, (-0.18, 0.08, 1.16), dark, seg=16, bevel=0.01)
	k.cyl("outlet", 0.08, 0.5, (0.18, 0.2, 1.0), steel, seg=16)  # pipe stub up and out the back
	k.cyl("sight_back", 0.1, 0.5, (0.2, -0.3, 0.6), dark, seg=16, bevel=0.01)
	k.cyl("sight_tube", 0.07, 0.44, (0.2, -0.3, 0.6), glass, seg=16, bevel=0.0)
	k.cyl("sight_cap_top", 0.105, 0.05, (0.2, -0.3, 0.86), steel, seg=16, bevel=0.008)
	k.cyl("sight_cap_bot", 0.105, 0.05, (0.2, -0.3, 0.34), steel, seg=16, bevel=0.008)
	k.empty("lamp_pump", (0.2, -0.45, 0.9))
	k.cyl("intake", 0.07, 0.5, (0, -0.5, 0.35), steel, rot=(-0.64, 0, 0), seg=16)  # angled down out of the front
	k.cyl("intake_mouth", 0.11, 0.1, (0, -0.64, 0.17), dark, rot=(-0.64, 0, 0), seg=16, r2=0.07)
	k.torus("intake_flange", 0.075, 0.018, (0, -0.37, 0.6), dark, rot=(-0.64, 0, 0))
	wheel = k.empty("anim_wheel", (0.52, 0.04, 0.62))  # flywheel on the side, spins around its local Z
	wheel.rotation_euler = (0, math.pi / 2, 0)
	k.torus("wheel_rim", 0.2, 0.03, (0, 0, 0), dark, parent=wheel)
	k.cyl("wheel_hub", 0.06, 0.07, (0, 0, 0), steel, seg=14, parent=wheel)
	for i in range(3):
		a = i * math.pi / 3
		k.box("wheel_spoke", (0.38, 0.03, 0.03), (0, 0, 0), dark, rot=(0, 0, a), bevel=0.0, parent=wheel)


def _silo(k):
	hull = k.mat("silo_hull", HULL, 0.45, 0.2)
	dark = k.mat("silo_dark", SLATE, 0.5, 0.5)
	steel = k.mat("silo_steel", STEEL, 0.3, 0.85)
	green = k.mat("silo_band", GREEN, 0.5, 0.15)
	glow = k.mat("emit_fill", (0.55, 0.95, 0.60), 0.2, emit=1.6)
	blue = k.mat("emit_pad", (0.35, 0.8, 1.0), 0.3, emit=2.2)
	k.cyl("plinth", 1.26, 0.1, (0, 0, 0.05), k.mat("plinth", SLATE, 0.7), seg=48, bevel=0.02)
	k.cyl("body", 1.0, 2.4, (0, 0, 1.3), hull, seg=48, bevel=0.02)
	for z in (0.45, 0.85, 1.65, 2.05, 2.4):  # ribs
		k.torus("rib", 1.0, 0.035, (0, 0, z), dark)
	k.cyl("band", 1.03, 0.3, (0, 0, 1.25), green, seg=48, bevel=0.01)
	k.cyl("cap", 1.0, 0.5, (0, 0, 2.75), hull, seg=48, r2=0.5)
	k.cyl("cap_ring", 0.52, 0.06, (0, 0, 3.02), dark, seg=40, bevel=0.01)
	k.cyl("pad", 0.46, 0.05, (0, 0, 3.07), dark, seg=40, bevel=0.01)
	k.torus("pad_ring", 0.36, 0.02, (0, 0, 3.11), blue)
	k.empty("lamp_pad", (0, 0, 3.3))
	for sx in (-1, 1):  # ladder up the front
		k.box("ladder_rail", (0.05, 0.05, 2.5), (sx * 0.2, -1.03, 1.3), steel, bevel=0.008)
	for i in range(11):
		k.box("ladder_rung", (0.4, 0.04, 0.04), (0, -1.03, 0.3 + i * 0.22), steel, bevel=0.0)
	k.box("hatch_frame", (0.62, 0.1, 0.72), (0.62, -0.88, 0.58), dark, bevel=0.03)
	k.box("hatch", (0.5, 0.06, 0.6), (0.62, -0.94, 0.58), k.mat("silo_hatch", (0.62, 0.64, 0.62), 0.45, 0.3), bevel=0.02)
	k.cyl("hatch_wheel", 0.08, 0.04, (0.62, -0.99, 0.58), steel, rot=(math.pi / 2, 0, 0), seg=16)
	k.box("fill_frame", (0.2, 0.08, 1.1), (-0.55, -0.9, 1.5), dark, rot=(0, 0, -0.5), bevel=0.02)
	k.box("fill_window", (0.12, 0.05, 0.96), (-0.54, -0.93, 1.5), glow, rot=(0, 0, -0.5), bevel=0.0)


def _burner_gen(k):
	hull = k.mat("burner_hull", (0.40, 0.37, 0.36), 0.55, 0.45)
	dark = k.mat("burner_dark", SLATE, 0.55, 0.5)
	steel = k.mat("burner_steel", STEEL, 0.3, 0.85)
	fire = k.mat("emit_fire", AMBER, 0.4, emit=3.2)
	hopper_c = k.mat("burner_hopper", (0.55, 0.30, 0.18), 0.5, 0.3)
	_plinth(k, 2.6, 1.2, 0.07)
	k.box("firebox", (1.4, 0.95, 0.78), (-0.5, 0.0, 0.46), hull, bevel=0.05)
	k.box("firebox_top", (1.5, 1.02, 0.07), (-0.5, 0.0, 0.88), dark, bevel=0.02)
	k.box("grate_frame", (0.96, 0.08, 0.4), (-0.5, -0.5, 0.45), dark, bevel=0.03)
	k.box("grate_glow", (0.8, 0.05, 0.26), (-0.5, -0.54, 0.45), fire, bevel=0.0)
	for i in range(5):  # grate bars
		k.box("grate_bar", (0.025, 0.06, 0.28), (-0.82 + i * 0.16, -0.56, 0.45), dark, bevel=0.0)
	k.empty("lamp_fire", (-0.5, -0.8, 0.5))
	k.cyl("stack", 0.13, 0.8, (-0.85, 0.15, 1.3), dark, seg=20)
	k.cyl("stack_lip", 0.17, 0.05, (-0.85, 0.15, 1.52), steel, seg=20, bevel=0.01)
	cap = k.empty("anim_cap", (-0.85, 0.15, 1.62))  # spinning heat cap
	k.cyl("cap_dome", 0.1, 0.1, (0, 0, 0), steel, seg=16, r2=0.02, bevel=0.005, parent=cap)
	for i in range(4):
		a = i * math.pi / 2
		k.box("cap_fin", (0.2, 0.025, 0.07), (math.cos(a) * 0.1, math.sin(a) * 0.1, -0.02), steel, rot=(0, 0.3, a), bevel=0.0, parent=cap)
	k.box("fuel_body", (0.7, 0.85, 0.6), (0.85, 0.0, 0.38), hull, bevel=0.04)
	k.cyl("hopper", 0.4, 0.55, (0.85, 0.05, 1.0), hopper_c, seg=24, r2=0.14)
	k.torus("hopper_lip", 0.4, 0.03, (0.85, 0.05, 1.27), dark)
	k.cyl("hopper_lid", 0.2, 0.05, (0.85, 0.05, 1.3), dark, rot=(0.0, 0.3, 0), seg=16, bevel=0.01)
	k.cyl("feed_pipe", 0.06, 0.55, (0.3, 0.0, 0.52), steel, rot=(0, math.pi / 2, 0), seg=14)
	reel = k.cyl("cable_reel", 0.24, 0.26, (1.0, -0.62, 0.36), dark, rot=(math.pi / 2, 0, 0), seg=24)
	k.cyl("cable_coil", 0.2, 0.2, (1.0, -0.62, 0.36), k.mat("burner_cable", (0.10, 0.10, 0.11), 0.7), rot=(math.pi / 2, 0, 0), seg=24, bevel=0.0)
	k.cyl("reel_hub", 0.07, 0.34, (1.0, -0.62, 0.36), steel, rot=(math.pi / 2, 0, 0), seg=12, bevel=0.0)
	k.box("reel_stand", (0.5, 0.08, 0.1), (1.0, -0.62, 0.1), dark, bevel=0.01)


def _refinery(k):
	"""2x2 footprint (about 2.6 m wide): two tanks, a column, pipe bridges and an open stirring vat."""
	hull = k.mat("ref_hull", HULL, 0.4, 0.2)
	dark = k.mat("ref_dark", SLATE, 0.5, 0.5)
	pipe = k.mat("ref_pipe", STEEL, 0.3, 0.85)
	sulfur = k.mat("ref_band", (0.92, 0.80, 0.18), 0.45, 0.2)
	glass = k.mat("emit_glass", (0.70, 0.92, 0.25), 0.2, emit=1.6)
	_plinth(k, 2.7, 2.5, 0.1)
	for i, x in enumerate((-0.75, 0.2)):  # two upright tanks
		k.cyl("tank%d" % i, 0.42, 1.9, (x, 0.55, 1.05), hull, seg=32)
		k.sphere("tank_top%d" % i, 0.42, (x, 0.55, 2.0), hull, scale=(1, 1, 0.4))
		k.torus("tank_band%d" % i, 0.425, 0.04, (x, 0.55, 0.7 + i * 0.4), sulfur if i == 0 else dark)
		k.torus("tank_band_b%d" % i, 0.425, 0.03, (x, 0.55, 1.5), dark)
	k.cyl("column", 0.2, 2.4, (1.0, 0.7, 1.3), k.mat("ref_column", (0.62, 0.66, 0.68), 0.35, 0.5), seg=24)
	k.sphere("column_top", 0.2, (1.0, 0.7, 2.5), hull, scale=(1, 1, 0.5), seg=20)
	for z in (0.7, 1.3, 1.9):
		k.torus("column_ring", 0.21, 0.02, (1.0, 0.7, z), dark)
	k.cyl("bridge_a", 0.06, 1.0, (-0.28, 0.55, 1.75), pipe, rot=(0, math.pi / 2, 0), seg=14)
	k.cyl("bridge_b", 0.06, 0.95, (0.6, 0.62, 1.95), pipe, rot=(0, math.pi / 2, 0), seg=14)
	k.cyl("riser", 0.06, 0.5, (0.6, 0.62, 1.7), pipe, seg=14)
	for x in (-0.75, 0.2):  # valve wheels low on the tanks
		k.cyl("valve_stem", 0.03, 0.2, (x, -0.0, 0.5), pipe, rot=(math.pi / 2, 0, 0), seg=10)
		k.torus("valve_wheel", 0.1, 0.02, (x, -0.13, 0.5), sulfur, rot=(math.pi / 2, 0, 0))
	# open stirring vat at the front
	k.cyl("vat", 0.6, 0.5, (-0.1, -0.7, 0.35), k.mat("ref_vat", (0.40, 0.37, 0.44), 0.55, 0.45), seg=32)
	k.cyl("vat_liquid", 0.52, 0.04, (-0.1, -0.7, 0.58), glass, seg=32, bevel=0.0)
	k.torus("vat_rim", 0.6, 0.04, (-0.1, -0.7, 0.6), dark)
	paddle = k.empty("anim_paddle", (-0.1, -0.7, 0.66))  # spins around Z
	k.cyl("paddle_shaft", 0.03, 0.5, (0, 0, 0.2), dark, seg=10, parent=paddle)
	for sx in (-1, 1):
		k.box("paddle_blade", (0.32, 0.06, 0.02), (sx * 0.18, 0, 0.0), dark, bevel=0.005, parent=paddle)
	k.box("sight_glass", (0.3, 0.04, 0.5), (0.2, 0.08, 1.0), glass, bevel=0.0)
	k.empty("lamp_refinery", (0.2, -0.3, 1.2))


def _fabricator(k):
	"""2x2 footprint, low workshop: glass roof strip, a gantry arm over the work bed, blue status strip."""
	hull = k.mat("fab_hull", HULL, 0.4, 0.2)
	dark = k.mat("fab_dark", SLATE, 0.5, 0.5)
	blue = k.mat("emit_status", (0.30, 0.65, 1.0), 0.25, emit=2.5)
	glass = k.mat("fab_roof", GLASS, 0.1, 0.0, alpha=0.55)
	steel = k.mat("fab_steel", STEEL, 0.3, 0.85)
	_plinth(k, 2.7, 2.5, 0.1)
	k.box("base", (2.4, 2.1, 0.7), (0, 0.1, 0.45), hull, bevel=0.05)
	k.box("front_panel", (2.3, 0.05, 0.4), (0, -0.96, 0.45), dark, bevel=0.01)
	k.box("status_strip", (1.9, 0.04, 0.07), (0, -1.0, 0.7), blue, bevel=0.0)
	k.box("back_wall", (2.4, 0.15, 1.3), (0, 1.05, 1.05), hull, bevel=0.04)
	for sx in (-1, 1):  # side posts and a roof frame
		k.box("post", (0.12, 1.9, 1.1), (sx * 1.14, 0.1, 1.25), hull, bevel=0.03)
	k.box("roof_frame", (2.4, 2.0, 0.08), (0, 0.1, 1.82), dark, bevel=0.02)
	k.box("roof_glass", (2.0, 1.6, 0.04), (0, 0.1, 1.86), glass, bevel=0.0)
	k.box("work_bed", (1.8, 1.1, 0.12), (0, -0.1, 0.8), dark, bevel=0.03)
	k.box("bed_part", (0.5, 0.4, 0.14), (-0.3, -0.1, 0.93), k.mat("fab_part", (0.62, 0.68, 0.74), 0.35, 0.7), bevel=0.03)
	k.box("rail", (2.1, 0.08, 0.08), (0, -0.62, 1.55), steel, bevel=0.01)
	k.box("rail_b", (2.1, 0.08, 0.08), (0, 0.42, 1.55), steel, bevel=0.01)
	gantry = k.empty("anim_gantry", (0.3, -0.1, 1.55))  # slides along X
	k.box("gantry_beam", (0.14, 1.1, 0.12), (0, 0, 0), hull, bevel=0.02, parent=gantry)
	k.box("gantry_head", (0.22, 0.22, 0.3), (0, 0, -0.2), dark, bevel=0.03, parent=gantry)
	k.cyl("gantry_tool", 0.03, 0.3, (0, 0, -0.5), steel, seg=10, parent=gantry)
	k.sphere("work_light", 0.07, (-0.8, -0.5, 1.7), k.mat("emit_worklight", (1.0, 0.95, 0.8), 0.2, emit=3.0), seg=10)
	k.empty("lamp_work", (-0.8, -0.5, 1.6))

def _habitat(k):
	"""2x2 footprint, about 2.2 m tall: a cosy rounded dome on a low ring wall, a front door with a small
	porch roof, two round amber windows, a porch lamp, a short antenna and a planter by the door."""
	hull = k.mat("hab_hull", (0.90, 0.86, 0.78), 0.5, 0.1)
	wall = k.mat("hab_wall", (0.36, 0.56, 0.56), 0.55, 0.15)
	dark = k.mat("hab_dark", SLATE, 0.5, 0.5)
	steel = k.mat("hab_steel", STEEL, 0.3, 0.85)
	warm = k.mat("hab_trim", (0.78, 0.50, 0.30), 0.55, 0.1)
	door = k.mat("hab_door", WOOD, 0.6)
	glow = k.mat("emit_window", (1.0, 0.72, 0.30), 0.3, emit=0.6)
	lamp = k.mat("emit_lamp", (1.0, 0.85, 0.5), 0.3, emit=1.2)
	R = 1.2
	base = 0.62  # height of the ring wall
	rise = 1.25  # dome height as a multiple of R
	k.cyl("plinth", 1.42, 0.1, (0, 0, 0.05), k.mat("plinth", SLATE, 0.7), seg=48, bevel=0.02)
	k.cyl("ring_wall", R + 0.06, base - 0.1, (0, 0, 0.1 + (base - 0.1) / 2), wall, seg=48, bevel=0.02)
	k.torus("ring_trim", R + 0.07, 0.04, (0, 0, base - 0.02), warm)
	k.dome("dome", R, (0, 0, base - 0.02), hull, height_scale=rise)
	for t in (math.radians(32), math.radians(62)):  # latitude ribs
		k.torus("rib", R * math.cos(t), 0.022, (0, 0, base - 0.02 + R * rise * math.sin(t)), dark)
	k.cyl("cap", 0.22, 0.08, (0, 0, base - 0.02 + R * rise + 0.0), dark, seg=24, bevel=0.01)
	# front door under a small porch roof
	k.box("vestibule", (0.96, 0.56, 1.3), (0, -1.1, 0.75), wall, bevel=0.04)
	k.box("porch_roof", (1.1, 0.75, 0.08), (0, -1.3, 1.42), warm, rot=(0.14, 0, 0), bevel=0.03)
	k.box("door_frame", (0.72, 0.06, 1.08), (0, -1.37, 0.64), dark, bevel=0.02)
	k.box("door", (0.6, 0.06, 1.0), (0, -1.4, 0.62), door, bevel=0.02)
	k.box("door_window", (0.26, 0.04, 0.26), (0, -1.44, 0.86), glow, bevel=0.0)
	k.sphere("door_knob", 0.03, (0.2, -1.45, 0.56), steel, seg=10)
	k.box("step", (0.8, 0.34, 0.07), (0, -1.58, 0.075), dark, bevel=0.015)
	k.sphere("porch_lamp", 0.06, (0.0, -1.5, 1.3), lamp, seg=12)
	k.empty("lamp_porch", (0.0, -1.55, 1.25))
	# two round windows on the dome shoulders
	for sgn in (-1, 1):
		a = sgn * math.radians(48)
		rr = 1.07
		pos = (math.sin(a) * rr, -math.cos(a) * rr, 1.4)
		k.cyl("window_frame", 0.2, 0.1, pos, dark, rot=(math.pi / 2, 0, a), seg=24, bevel=0.01)
		pos2 = (math.sin(a) * (rr + 0.06), -math.cos(a) * (rr + 0.06), 1.4)
		k.cyl("window", 0.15, 0.06, pos2, glow, rot=(math.pi / 2, 0, a), seg=24, bevel=0.0)
	# antenna on the back of the dome
	k.cyl("antenna_mast", 0.02, 0.6, (0.5, 0.55, 1.95), steel, seg=10, bevel=0.0)
	k.box("antenna_arm", (0.26, 0.02, 0.02), (0.5, 0.55, 2.12), steel, bevel=0.0)
	k.sphere("antenna_tip", 0.035, (0.5, 0.55, 2.26), k.mat("emit_antenna", (1.0, 0.4, 0.3), 0.3, emit=2.0), seg=10)
	# planter box beside the door
	k.box("planter", (0.5, 0.26, 0.24), (-0.9, -1.42, 0.2), door, bevel=0.02)
	k.box("planter_soil", (0.44, 0.2, 0.04), (-0.9, -1.42, 0.33), k.mat("hab_soil", (0.30, 0.20, 0.14), 0.9), bevel=0.0)
	leaf = k.mat("hab_leaf", (0.34, 0.62, 0.30), 0.6)
	for i, (dx, h) in enumerate(((-0.14, 0.2), (0.0, 0.28), (0.14, 0.18))):
		k.sphere("planter_leaf%d" % i, 0.09, (-0.9 + dx, -1.42, 0.38 + h * 0.5), leaf, scale=(1, 1, 1.4), seg=12)
	k.sphere("planter_bud", 0.04, (-0.9, -1.42, 0.7), warm, seg=10)


def _signal_spire(k):
	"""3x3 footprint, about 6 m tall: four buttress feet on a round plinth, a tapering lattice tower,
	a turning ring (anim_ring) two thirds up and a faceted crystal lens (emit_lens) on top."""
	hull = k.mat("spire_hull", HULL, 0.45, 0.2)
	dark = k.mat("spire_dark", SLATE, 0.5, 0.5)
	steel = k.mat("spire_steel", STEEL, 0.3, 0.85)
	warm = k.mat("spire_trim", (0.78, 0.50, 0.30), 0.5, 0.2)
	lens = k.mat("emit_lens", AMBER, 0.1, emit=1.0)
	k.cyl("plinth", 2.1, 0.16, (0, 0, 0.08), k.mat("plinth", SLATE, 0.7), seg=48, bevel=0.02)
	k.cyl("plinth_top", 1.75, 0.08, (0, 0, 0.2), dark, seg=48, bevel=0.015)
	base_r, top_r = 1.35, 0.32  # half width of the square tower at the base and at the platform
	z0, z1 = 0.3, 4.9
	def half(z):
		return base_r + (top_r - base_r) * (z - z0) / (z1 - z0)
	corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
	for i, (sx, sy) in enumerate(corners):  # four legs with a buttress foot each
		k.beam("leg%d" % i, (sx * base_r, sy * base_r, z0), (sx * top_r, sy * top_r, z1), 0.07, steel)
		k.box("foot%d" % i, (0.5, 0.5, 0.42), (sx * (base_r + 0.12), sy * (base_r + 0.12), 0.4), hull, bevel=0.05)
		k.box("foot_cap%d" % i, (0.56, 0.56, 0.07), (sx * (base_r + 0.12), sy * (base_r + 0.12), 0.63), warm, bevel=0.02)
	levels = [0.3, 1.5, 2.7, 3.8, 4.9]
	for z in levels[1:]:  # square frames
		h = half(z)
		for i in range(4):
			(ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
			k.beam("frame", (ax * h, ay * h, z), (bx * h, by * h, z), 0.045, steel)
	for lo, hi in zip(levels[:-1], levels[1:]):  # cross braces on the four faces
		hl, hh = half(lo), half(hi)
		for i in range(4):
			(ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
			k.beam("brace", (ax * hl, ay * hl, lo), (bx * hh, by * hh, hi), 0.03, dark)
	k.cyl("mast", 0.1, 4.8, (0, 0, 2.6), steel, seg=16, bevel=0.0)
	k.cyl("core", 0.28, 0.9, (0, 0, 0.75), hull, seg=24, bevel=0.02)
	k.box("door", (0.34, 0.05, 0.5), (0, -0.28, 0.6), k.mat("spire_door", WOOD, 0.6), bevel=0.02)
	k.sphere("core_lamp", 0.05, (0, -0.3, 0.98), k.mat("emit_lamp", (1.0, 0.85, 0.5), 0.3, emit=1.0), seg=10)
	k.empty("lamp_door", (0, -0.5, 0.95))
	ring = k.empty("anim_ring", (0, 0, 3.9))  # turns around its local Z
	k.torus("ring", 0.95, 0.07, (0, 0, 0), warm, parent=ring)
	for i in range(4):
		a = i * math.pi / 2
		k.box("ring_spoke", (0.8, 0.05, 0.05), (math.cos(a) * 0.5, math.sin(a) * 0.5, 0), dark, rot=(0, 0, a), bevel=0.0, parent=ring)
		k.sphere("ring_node", 0.1, (math.cos(a) * 0.95, math.sin(a) * 0.95, 0), hull, parent=ring, seg=12)
	k.cyl("platform", 0.45, 0.1, (0, 0, 5.0), dark, seg=24, bevel=0.015)
	k.cyl("cradle", 0.3, 0.3, (0, 0, 5.18), steel, seg=8, r2=0.22, bevel=0.01)
	k.cyl("lens_top", 0.3, 0.55, (0, 0, 5.62), lens, seg=6, r2=0.0, bevel=0.0)
	k.cyl("lens_bottom", 0.3, 0.3, (0, 0, 5.2), lens, seg=6, r2=0.0, rot=(math.pi, 0, 0), bevel=0.0)
	k.empty("lamp_lens", (0, 0, 5.5))


def _vein_extractor(k):
	"""2x2 footprint, about 2.8 m tall: open steel frame tower over a bore, big rotating head,
	ore chute into a side bin, hazard stripes on the base, beacon on top."""
	hull = k.mat("vex_hull", HULL, 0.4, 0.2)
	dark = k.mat("vex_dark", SLATE, 0.5, 0.5)
	steel = k.mat("vex_steel", STEEL, 0.3, 0.85)
	hazard = k.mat("vex_hazard", HAZARD, 0.5, 0.1)
	ore = k.mat("vex_ore", (0.55, 0.40, 0.30), 0.85)
	beacon = k.mat("emit_beacon", (1.0, 0.45, 0.25), 0.2, emit=3.0)
	_plinth(k, 2.7, 2.5, 0.1)
	k.box("base", (2.2, 2.0, 0.35), (0, 0, 0.27), hull, bevel=0.05)
	for i in range(6):  # hazard stripes along the front edge of the base
		k.box("stripe", (0.2, 0.04, 0.3), (-0.9 + i * 0.36, -1.02, 0.27), hazard if i % 2 == 0 else dark, bevel=0.0)
	k.cyl("bore_collar", 0.62, 0.14, (0, 0, 0.5), dark, seg=32)
	k.cyl("bore", 0.42, 0.06, (0, 0, 0.58), k.mat("vex_bore", (0.04, 0.04, 0.05), 0.9), seg=32, bevel=0.0)
	for sx in (-1, 1):  # four tower legs with cross braces
		for sy in (-1, 1):
			k.box("leg", (0.12, 0.12, 2.3), (sx * 0.75, sy * 0.75, 1.6), steel, bevel=0.02)
	for z in (1.0, 1.8, 2.6):
		for sy in (-1, 1):
			k.box("brace_x", (1.62, 0.07, 0.07), (0, sy * 0.75, z), steel, bevel=0.01)
		for sx in (-1, 1):
			k.box("brace_y", (0.07, 1.62, 0.07), (sx * 0.75, 0, z), steel, bevel=0.01)
	for sy in (-1, 1):  # diagonal braces on the front and back
		k.box("diag", (0.05, 0.05, 1.7), (0, sy * 0.75, 1.4), steel, rot=(0, math.radians(35), 0), bevel=0.01)
	k.box("top_deck", (1.8, 1.8, 0.12), (0, 0, 2.78), hull, bevel=0.03)
	head = k.empty("anim_head", (0, 0, 1.55))  # spins around Z
	k.cyl("head_shaft", 0.1, 1.5, (0, 0, 0.0), steel, seg=16, parent=head)
	k.cyl("head_hub", 0.38, 0.4, (0, 0, -0.5), dark, seg=24, parent=head)
	for i in range(3):
		a = i * 2 * math.pi / 3
		k.box("head_tooth", (0.14, 0.5, 0.2), (math.cos(a) * 0.38, math.sin(a) * 0.38, -0.6), hazard,
			rot=(0, 0, a - math.pi / 2), bevel=0.02, parent=head)
	k.cyl("motor", 0.3, 0.35, (0, 0, 3.0), hull, seg=24)
	k.cyl("motor_cap", 0.2, 0.12, (0, 0, 3.22), dark, seg=24)
	k.sphere("beacon", 0.09, (0.6, 0.6, 2.95), beacon, seg=12)
	k.empty("lamp_beacon", (0.6, 0.6, 3.0))
	# ore chute sliding into a bin on the right side
	k.box("chute", (0.9, 0.28, 0.08), (1.05, -0.5, 0.75), dark, rot=(0, math.radians(-25), 0), bevel=0.01)
	k.box("bin", (0.7, 0.8, 0.5), (1.5, -0.5, 0.35), steel, bevel=0.03)
	k.box("bin_ore", (0.6, 0.7, 0.05), (1.5, -0.5, 0.62), ore, bevel=0.0)


def _grow_dome(k):
	"""2x2 footprint, about 2.0 m tall: glass half dome on a hull ring, planter beds with leafy
	plants inside, a water tank at the side and a warm grow light."""
	hull = k.mat("gd_hull", HULL, 0.4, 0.2)
	dark = k.mat("gd_dark", SLATE, 0.5, 0.5)
	soil = k.mat("gd_soil", (0.34, 0.22, 0.15), 0.9)
	leaf = k.mat("gd_leaf", (0.30, 0.62, 0.30), 0.6)
	leaf2 = k.mat("gd_leaf2", (0.45, 0.72, 0.32), 0.6)
	glass = k.mat("gd_glass", (0.70, 0.90, 0.95), 0.05, 0.0, alpha=0.25)
	tank = k.mat("gd_tank", (0.40, 0.62, 0.72), 0.3, 0.3)
	lamp = k.mat("emit_lamp_grow", (1.0, 0.82, 0.55), 0.2, emit=3.0)
	_plinth(k, 2.7, 2.5, 0.1)
	k.cyl("ring", 1.12, 0.3, (-0.1, 0, 0.25), hull, seg=48)
	k.torus("ring_trim", 1.12, 0.05, (-0.1, 0, 0.4), dark)
	for i, y in enumerate((-0.4, 0.4)):  # two planter beds with plants
		k.box("bed%d" % i, (1.4, 0.55, 0.2), (-0.1, y, 0.5), dark, bevel=0.03)
		k.box("soil%d" % i, (1.3, 0.45, 0.06), (-0.1, y, 0.62), soil, bevel=0.0)
		for j in range(4):
			x = -0.6 + j * 0.34
			h = 0.3 + 0.1 * ((i + j) % 3)
			k.cyl("stem", 0.03, h, (x, y, 0.65 + h / 2), leaf, seg=8)
			k.sphere("leaf", 0.2, (x, y, 0.65 + h), leaf if (i + j) % 2 else leaf2, scale=(1.0, 1.0, 0.55), seg=14)
			k.sphere("leaf_b", 0.13, (x + 0.09, y - 0.07, 0.65 + h + 0.12), leaf2, scale=(1.0, 1.0, 0.6), seg=10)
	k.box("grow_bar", (1.2, 0.08, 0.05), (-0.1, 0, 1.25), lamp, bevel=0.0)
	k.box("grow_arm", (0.05, 0.05, 0.3), (-0.1, 0, 1.4), dark, bevel=0.0)
	k.empty("lamp_grow", (-0.1, 0, 1.2))
	# glass dome (alpha) over the ring, with hull ribs
	k.sphere("glass_dome", 1.1, (-0.1, 0, 0.4), glass, scale=(1.0, 1.0, 0.95), seg=40)
	for i in range(3):
		a = i * math.pi / 3
		k.torus("rib", 1.1, 0.025, (-0.1, 0, 0.4), hull, rot=(math.pi / 2, 0, a))
	# water tank beside the dome
	k.cyl("tank", 0.32, 1.1, (1.1, 0.35, 0.65), tank, seg=24)
	k.sphere("tank_top", 0.32, (1.1, 0.35, 1.2), tank, scale=(1, 1, 0.4), seg=20)
	k.torus("tank_band", 0.33, 0.03, (1.1, 0.35, 0.5), dark)
	k.cyl("tank_pipe", 0.05, 0.7, (0.85, 0.2, 0.5), dark, rot=(0, math.pi / 2, 0), seg=10)


BUILDERS = {"crate": _crate, "smelter": _smelter, "drill": _drill, "drone_hub": _drone_hub, "solar": _solar,
	"battery": _battery, "oxygen_gen": _oxygen_gen, "refinery": _refinery, "fabricator": _fabricator,
	"crash_pod": _crash_pod, "drone": _drone,
	"vein_extractor": _vein_extractor, "grow_dome": _grow_dome,
	"shore_pump": _shore_pump, "silo": _silo, "burner_gen": _burner_gen,
	"habitat": _habitat, "signal_spire": _signal_spire}


def build(name):
	k = Kit()
	BUILDERS[name](k)
	return k.objs


def export(name, path, export_fn):
	objs = build(name)
	export_fn(objs, path)
