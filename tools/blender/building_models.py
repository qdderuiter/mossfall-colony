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


def _smelter(k):
	body = k.mat("smelter_shell", (0.40, 0.37, 0.44), 0.55, 0.45)
	dark = k.mat("smelter_dark", SLATE, 0.6, 0.4)
	glow = k.mat("emit_furnace", (1.0, 0.45, 0.12), 0.4, emit=3.0)
	_plinth(k, 1.25, 1.25)
	k.cyl("furnace", 0.5, 0.95, (0, 0.05, 0.58), body)
	k.cyl("furnace_cap", 0.46, 0.1, (0, 0.05, 1.1), dark, bevel=0.03)
	k.torus("furnace_band", 0.51, 0.025, (0, 0.05, 0.4), dark)
	k.torus("furnace_band2", 0.51, 0.025, (0, 0.05, 0.8), dark)
	k.box("mouth_frame", (0.5, 0.12, 0.42), (0, -0.46, 0.5), dark, bevel=0.03)
	k.box("mouth_glow", (0.36, 0.06, 0.26), (0, -0.53, 0.5), glow, bevel=0.0)
	k.empty("lamp_furnace", (0, -0.7, 0.55))
	k.cyl("chimney", 0.13, 0.75, (0.22, 0.32, 1.35), dark, seg=20)
	k.cyl("chimney_lip", 0.17, 0.06, (0.22, 0.32, 1.72), body, seg=20, bevel=0.01)
	k.box("hopper", (0.36, 0.3, 0.22), (-0.3, 0.38, 1.0), k.mat("smelter_hopper", HAZARD, 0.5, 0.2), rot=(0.25, 0, 0))
	k.cyl("pipe", 0.05, 0.5, (-0.46, 0.0, 0.3), k.mat("pipe", STEEL, 0.35, 0.8), rot=(0, math.pi / 2, 0), seg=14)


def _drill(k):
	yellow = k.mat("drill_yellow", (0.88, 0.68, 0.22), 0.5, 0.1)
	steel = k.mat("drill_steel", STEEL, 0.3, 0.9)
	dark = k.mat("drill_dark", SLATE, 0.55, 0.5)
	_plinth(k, 1.3, 1.3, 0.08)
	k.box("motor", (0.62, 0.52, 0.4), (0, 0.1, 0.32), yellow, bevel=0.04)
	k.box("stripe", (0.64, 0.54, 0.07), (0, 0.1, 0.25), k.mat("hazard_black", RUBBER, 0.6), bevel=0.0)
	for sx in (-1, 1):
		k.box("rail", (0.08, 0.1, 1.45), (sx * 0.36, 0.3, 0.8), dark, bevel=0.015)
	k.box("head", (0.84, 0.3, 0.2), (0, 0.3, 1.42), yellow, bevel=0.03)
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
	"battery": _battery, "oxygen_gen": _oxygen_gen, "refinery": _refinery, "fabricator": _fabricator, "vein_extractor": _vein_extractor, "grow_dome": _grow_dome, "crash_pod": _crash_pod, "drone": _drone}


def build(name):
	k = Kit()
	BUILDERS[name](k)
	return k.objs


def export(name, path, export_fn):
	objs = build(name)
	export_fn(objs, path)
