"""Original low-poly models for the buildings and the drone, built from bevelled primitives (bpy, headless).

Used by export_glb.py. Footprint is about one grid cell (1.47 m); Blender Z is up and the front of every
model faces -Y, which becomes +Z (toward the camera) in the glb. Part names carry hints for the game:
- `anim_*`  node the game rotates or moves (drill bit, fan, rotors, solar tracker).
- `lamp_*`  empty where the game puts an OmniLight3D.
- `paint_*` accent material that takes the player's chosen building colour.
- `emit_*`  material that glows; the game raises its emission at night or when the machine runs.
"""
import bpy
import math
import random

# Shared finishes in linear RGB, roughness, metallic and optional emission strength.
# Keep the lighter solar grid separate so its thin dividers survive foreshortening.
IVORY = ((0.65, 0.585, 0.455), 0.66, 0.04)
ORANGE = ((0.90, 0.175, 0.022), 0.48, 0.08)
CHARCOAL = ((0.065, 0.083, 0.105), 0.62, 0.18)
BRUSHED = ((0.35, 0.395, 0.43), 0.62, 0.46)
CYAN = ((0.036, 0.455, 0.59), 0.40, 0.0, 0.55)

# Special-purpose materials use sRGB.
RUBBER = (0.18, 0.19, 0.20)
WOOD = (0.62, 0.45, 0.28)
BASALT = (0.24, 0.21, 0.25)
GLASS = (0.30, 0.68, 0.82)
AMBER = (0.95, 0.66, 0.20)


def _lin(c):
	return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


class Kit:
	"""Collects the objects of one model and creates materials on demand."""

	def __init__(self):
		bpy.ops.wm.read_factory_settings(use_empty=True)
		self.objs = []
		self._mats = {}

	def mat(self, name, col, rough=0.5, metal=0.0, emit=0.0, alpha=1.0, linear=False):
		"""`col` is sRGB; with linear=True it is linear RGB and goes into the shader as it is."""
		key = (name, col, rough, metal, emit, alpha, linear)
		if key in self._mats:
			return self._mats[key]
		rgb = col if linear else _lin(col)
		m = bpy.data.materials.new(name)
		m.use_nodes = True
		b = m.node_tree.nodes["Principled BSDF"]
		b.inputs["Base Color"].default_value = (*rgb, 1.0)
		b.inputs["Roughness"].default_value = rough
		b.inputs["Metallic"].default_value = metal
		if emit:
			b.inputs["Emission Color"].default_value = (*rgb, 1.0)
			b.inputs["Emission Strength"].default_value = emit
		if alpha < 1.0:
			b.inputs["Alpha"].default_value = alpha
		self._mats[key] = m
		return m

	def finish(self, name, preset):
		"""Share surface response while retaining each part's material hook."""
		return self.mat(name, *preset, linear=True)

	def _finish(self, mat, name, bevel, parent, smooth=True):
		o = bpy.context.active_object
		o.name = name
		o.data.materials.append(mat)
		if bevel:
			md = o.modifiers.new("bevel", "BEVEL")
			# Widen the highlight on housings, but leave a flat face on narrow rails.
			short_side = min(o.dimensions)
			md.width = min(bevel * 1.6, short_side * 0.32)
			md.segments = 3 if md.width >= 0.025 else 2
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

	def beam(self, name, p0, p1, thick, mat, parent=None, seg=10):
		"""A round strut from point p0 to p1."""
		import mathutils
		a, b = mathutils.Vector(p0), mathutils.Vector(p1)
		d = b - a
		rot = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
		return self.cyl(name, thick, d.length, tuple((a + b) / 2), mat, rot=tuple(rot), seg=seg, bevel=0.0, parent=parent)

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


def _plinth(k, w, d, h=0.08):
	return k.box("plinth", (w, d, h), (0, 0, h / 2), k.finish("plinth", CHARCOAL), bevel=0.02)


def _batch(k, anchor, *details):
	"""Keep the original node and pivot, baking each bevel before joining the static details."""
	bpy.ops.object.select_all(action="DESELECT")
	for part in (anchor, *details):
		part.select_set(True)
		bpy.context.view_layer.objects.active = part
		for modifier in list(part.modifiers):
			bpy.ops.object.modifier_apply(modifier=modifier.name)
	for part in details:
		k.objs.remove(part)
	bpy.context.view_layer.objects.active = anchor
	bpy.ops.object.join()


def _crate(k):
	body = k.finish("paint_crate_panel", ORANGE)
	strap = k.finish("crate_strap", CHARCOAL)
	trim = k.finish("crate_trim", CHARCOAL)
	k.box("body", (1.07, 1.07, 0.53), (0, 0, 0.37), body, bevel=0.055)
	k.box("lid", (1.1, 1.1, 0.31), (0, 0, 0.76), k.finish("crate_lid", IVORY), bevel=0.06)
	for sx in (-1, 1):
		for sy in (-1, 1):
			k.box("post", (0.18, 0.18, 0.15), (sx * 0.45, sy * 0.45, 0.105), trim)
	for x in (-0.31, 0.31):
		k.box("lid_strap", (0.115, 1.14, 0.055), (x, 0, 0.92), strap, bevel=0.012)
		for y in (-0.55, 0.55):
			k.box("side_strap", (0.115, 0.05, 0.82), (x, y, 0.51), strap, bevel=0.012)
	k.box("label", (0.37, 0.054, 0.19), (0, -0.55, 0.39), trim)
	k.box("handle", (0.25, 0.05, 0.065), (0, -0.59, 0.39), k.finish("paint_crate_label", ORANGE), bevel=0.01)
	for x in (-0.28, 0.28):
		k.box("skid", (0.56, 1.13, 0.14), (x, 0, 0.07), trim, bevel=0.018)


def _smelter(k):
	body = k.finish("smelter_shell", IVORY)
	band = k.finish("paint_smelter_band", ORANGE)
	graphite = k.finish("smelter_graphite", CHARCOAL)
	dark = k.finish("smelter_dark", CHARCOAL)
	glow = k.mat("emit_furnace", (1.0, 0.45, 0.12), 0.4, emit=3.0)
	k.box("skid", (0.86, 1.04, 0.14), (-0.27, 0, 0.07), graphite)
	k.box("skid", (0.54, 1.04, 0.14), (0.43, 0, 0.07), graphite)
	k.box("furnace", (0.81, 0.96, 0.79), (-0.27, 0, 0.51), body, bevel=0.045)
	k.box("furnace_cap", (0.84, 0.99, 0.15), (-0.27, 0, 0.93), band, bevel=0.03)
	vents = [k.box("vent", (0.035, 0.27, 0.02), (x, 0, 1.01), graphite, bevel=0)
		for x in (-0.47, -0.39, -0.31, -0.23, -0.15)]
	_batch(k, k.box("mouth_frame", (0.72, 0.13, 0.53), (-0.27, -0.49, 0.55), graphite, bevel=0.035), *vents)
	k.box("mouth_glow", (0.59, 0.06, 0.36), (-0.27, -0.54, 0.55), glow, bevel=0.01)
	bars = [k.box("mouth_bar", (0.045, 0.055, 0.39), (x, -0.58, 0.55), dark, bevel=0.005)
		for x in (-0.45, -0.33, -0.21, -0.09)]
	# Retain the two original grille nodes, each carrying a pair of bars.
	_batch(k, bars[0], bars[2])
	_batch(k, bars[1], bars[3])
	k.empty("lamp_furnace", (0, -0.7, 0.55))
	k.box("hopper", (0.51, 0.9, 0.44), (0.42, 0, 0.34), body, bevel=0.04)
	k.box("furnace_band", (0.52, 0.92, 0.12), (0.42, 0, 0.59), graphite)
	fins = [k.box("fin", (0.045, 0.08, 0.24), (x, -0.46, 0.34), band, bevel=0.008)
		for x in (0.3, 0.38, 0.46, 0.54)]
	_batch(k, k.cyl("furnace_band2", 0.2, 0.17, (0.42, 0.07, 0.89), band), *fins)
	k.cyl("chimney_shroud", 0.25, 0.2, (0.42, 0.07, 0.73), body, r2=0.23)
	k.cyl("chimney", 0.16, 0.44, (0.42, 0.07, 1.08), dark)
	_batch(k, k.cyl("chimney_lip", 0.21, 0.09, (0.42, 0.07, 1.29), graphite),
		k.cyl("plug", 0.15, 0.05, (0.42, 0.07, 1.35), graphite))
	pipe = [(0.01, 0.07, 0.98), (0.01, 0.07, 1.07), (0.07, 0.07, 1.13), (0.3, 0.07, 1.13)]
	_batch(k, *[k.beam("pipe", a, b, 0.05, dark) for a, b in zip(pipe, pipe[1:])])


def _drill(k):
	ivory = k.finish("drill_ivory", IVORY)
	orange = k.finish("paint_drill_orange", ORANGE)
	steel = k.finish("drill_steel", BRUSHED)
	dark = k.finish("drill_dark", CHARCOAL)
	for x in (-0.43, 0.43):
		k.box("skid", (0.28, 1.17, 0.15), (x, 0, 0.075), dark, bevel=0.025)
	k.box("motor", (0.62, 0.52, 0.4), (0, 0.1, 0.32), ivory, bevel=0.04)
	k.box("stripe", (0.64, 0.54, 0.07), (0, 0.1, 0.25), orange, bevel=0.0)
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
	k.box("hopper", (0.3, 0.3, 0.26), (0.4, -0.25, 0.28), k.finish("drill_bin", BRUSHED), bevel=0.03)
	k.empty("lamp_drill", (0.0, -0.4, 1.55))
	k.sphere("beacon", 0.05, (0.0, -0.4, 1.55), k.mat("emit_beacon", (1.0, 0.35, 0.2), 0.3, emit=2.5))


def _drone_hub(k):
	hull = k.finish("hub_hull", IVORY)
	dark = k.finish("hub_dark", CHARCOAL)
	blue = k.finish("emit_hub", CYAN)
	_plinth(k, 1.3, 1.3, 0.06)
	orange = k.finish("paint_hub_band", ORANGE)
	k.cyl("pad_frame", 0.629, 0.092, (0, 0, 0.106), orange, seg=40, bevel=0.01)
	k.cyl("pad", 0.57, 0.037, (0, 0, 0.15), dark, seg=40, bevel=0.006)
	k.torus("pad_ring", 0.438, 0.028, (0, 0, 0.17), hull)
	k.cyl("tower", 0.2, 1.0, (0, 0.3, 0.7), hull, seg=28, r2=0.15)
	k.cyl("tower_band", 0.21, 0.07, (0, 0.3, 0.95), orange, seg=28, bevel=0.01)
	k.sphere("tower_top", 0.22, (0, 0.3, 1.25), hull, scale=(1, 1, 0.7))
	k.sphere("eye", 0.07, (0, 0.1, 1.28), blue, seg=16)
	k.cyl("mast", 0.015, 0.55, (0, 0.3, 1.6), dark, seg=8)
	k.empty("lamp_hub", (0, 0.1, 1.4))
	for i, a in enumerate((0.9, 2.2, 3.5, 4.8)):  # four marker lights on the pad
		k.sphere("pad_light%d" % i, 0.04, (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.18), blue, seg=8)
	dish = k.cyl("dish", 0.2, 0.05, (0.0, 0.3, 1.5), hull, rot=(0.7, 0, 0), seg=24, r2=0.05)


def _solar(k):
	cell = k.mat("solar_cell", (0.023, 0.093, 0.34), 0.52, 0.06, linear=True)  # deep cobalt
	frame = k.mat("paint_solar_frame", (0.87, 0.82, 0.67), 0.8, 0.0, linear=True)  # matte ivory, the dividers too
	dark = k.finish("solar_post", CHARCOAL)
	ivory = k.finish("solar_box", IVORY)
	k.box("pedestal_foot", (1.36, 1.06, 0.12), (0, 0, 0.06), dark)
	posts = [k.box("post", (0.12, 0.3, 0.57), (x, 0.1, 0.39), ivory, bevel=0) for x in (-0.58, 0.58)]
	_batch(k, *posts)
	hubs = [k.cyl("hub", 0.13, 0.07, (x, 0.1, 0.65), dark, rot=(0, math.pi / 2, 0), seg=12, bevel=0)
		for x in (-0.65, 0.65)]
	_batch(k, k.box("inverter", (1.08, 0.72, 0.22), (0, -0.05, 0.22), ivory), *hubs,
		k.box("socket", (0.42, 0.05, 0.13), (0, -0.42, 0.23), dark, bevel=0),
		k.box("indicator", (0.3, 0.02, 0.06), (0, -0.45, 0.23), k.finish("indicator", CYAN), bevel=0))
	tracker = k.empty("anim_panel", (0, 0.1, 0.65))
	# Face the array toward the front of the colony while retaining the tracker pitch.
	tracker.rotation_euler = (-0.5, 0, math.pi)
	k.box("panel", (1.21, 0.98, 0.105), (0, 0, 0), frame, bevel=0.02, parent=tracker)
	field_width, field_depth = 1.13, 0.9
	k.box("cells", (field_width, field_depth, 0.012), (0, 0, 0.055), cell, bevel=0, parent=tracker)
	for x in (-0.31, 0.31):
		bracket = k.box("back_bracket", (0.065, 0.72, 0.08), (x, 0, -0.07), dark, bevel=0, parent=tracker)
		bolts = [k.cyl("bolt", 0.028, 0.018, (math.copysign(0.57, x), y, 0.058), dark,
			seg=6, bevel=0, parent=tracker) for y in (-0.46, 0.46)]
		_batch(k, bracket, *bolts)
	columns, rows = 6, 4
	for i in range(1, columns):
		x = field_width * (i / columns - 0.5)
		k.box("gridv", (0.016, field_depth, 0.014), (x, 0, 0.06), frame, bevel=0, parent=tracker)
	for j in range(1, rows):
		y = field_depth * (j / rows - 0.5)
		k.box("gridh", (field_width, 0.016, 0.014), (0, y, 0.06), frame, bevel=0, parent=tracker)


def _battery(k):
	enamel = k.mat("paint_battery_glass", (0.98, 0.62, 0.08))
	glow = k.finish("emit_battery", CYAN)
	dark = k.finish("battery_dark", CHARCOAL)
	ivory = k.finish("battery_meter", IVORY)
	_plinth(k, 1.25, 1.1, 0.08)
	rails = [k.box("rail", (0.09, 0.9, 0.44), (x, 0, 0.35), ivory, bevel=0.025) for x in (-0.54, 0.54)]
	_batch(k, k.box("rack", (1.18, 0.98, 0.16), (0, 0, 0.16), ivory), *rails)
	for i, x in enumerate((-0.33, 0.0, 0.33)):
		k.box("cell_glass%d" % i, (0.305, 0.76, 0.74), (x, 0, 0.62), enamel, bevel=0.037)
		k.box("cell_foot%d" % i, (0.31, 0.78, 0.1), (x, 0, 0.28), dark)
		k.box("cell_cap%d" % i, (0.18, 0.05, 0.38), (x, -0.38, 0.51), dark)
		k.box("strip_bezel%d" % i, (0.225, 0.65, 0.05), (x, 0, 0.99), dark)
		segments = [k.box("cell_core%d" % i, (0.155, 0.15, 0.025), (x, y, 1.02), glow, bevel=0)
			for y in (-0.2, 0, 0.2)]
		_batch(k, *segments)
	k.box("bus", (1.0, 0.08, 0.08), (0, 0.41, 0.45), k.finish("bus", BRUSHED), bevel=0.01)
	k.box("meter", (0.46, 0.06, 0.13), (0, -0.49, 0.16), dark, bevel=0.01)
	k.box("meter_led", (0.3, 0.02, 0.05), (0, -0.52, 0.16), k.finish("emit_led", CYAN), bevel=0)
	k.empty("lamp_battery", (0, -0.55, 0.9))


def _crash_pod(k):
	from pod_models import build
	build(k, "pod_crashed")


def _kitchen(k):
	from kitchen_model import build
	build(k)


def _drone(k):
	hull = k.finish("drone_hull", IVORY)
	dark = k.finish("drone_dark", CHARCOAL)
	eye = k.finish("emit_drone_eye", CYAN)
	k.sphere("body", 0.16, (0, 0, 0.0), hull, scale=(1.0, 1.1, 0.8), seg=24)
	k.sphere("eye", 0.07, (0, -0.15, 0.02), eye, scale=(1.0, 0.5, 1.0), seg=12)
	blue = k.mat("drone_belly", (0.025, 0.26, 0.54), 0.48, 0.1, linear=True)
	k.sphere("belly", 0.142, (0, 0, -0.065), blue, scale=(1.03, 1.12, 0.6), seg=24)
	k.box("claw_mount", (0.1, 0.1, 0.05), (0, 0, -0.17), dark, bevel=0.01)
	for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
		x, y = sx * 0.28, sy * 0.28
		a = math.atan2(sy, sx)
		k.box("arm%d" % i, (0.3, 0.035, 0.03), (x / 2, y / 2, 0.06), dark, rot=(0, 0, a), bevel=0.005)
		k.cyl("motor_pod%d" % i, 0.061, 0.066, (x, y, 0.048), hull, seg=12, bevel=0.007)
		rotor = k.empty("anim_rotor_%d" % i, (x, y, 0.1))
		k.cyl("rotor_hub", 0.025, 0.04, (0, 0, 0), dark, seg=10, parent=rotor)
		k.box("rotor_blade", (0.24, 0.035, 0.008), (0, 0, 0.025), k.mat("rotor_blade", (0.7, 0.8, 0.9), 0.3), bevel=0.0, parent=rotor)
	k.empty("lamp_drone", (0, -0.2, 0.0))


def _shore_pump(k):
	hull = k.finish("pump_hull", IVORY)
	dark = k.finish("pump_dark", CHARCOAL)
	steel = k.finish("pump_steel", BRUSHED)
	glass = k.finish("emit_level", CYAN)
	trim = k.finish("pump_trim", BRUSHED)
	_plinth(k, 1.2, 1.1, 0.06)
	for sx in (-1, 1):  # four short legs
		for sy in (-1, 1):
			k.box("leg", (0.09, 0.09, 0.3), (sx * 0.3, sy * 0.24, 0.2), dark, bevel=0.012)
	k.box("housing", (0.84, 0.66, 0.46), (0, 0.04, 0.57), hull, bevel=0.05)
	k.box("housing_lid", (0.9, 0.72, 0.06), (0, 0.04, 0.83), trim, bevel=0.02)
	k.box("motor", (0.34, 0.3, 0.26), (-0.18, 0.08, 1.0), k.finish("paint_pump_motor", ORANGE), bevel=0.04)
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
	hull = k.finish("silo_hull", IVORY)
	dark = k.finish("silo_dark", CHARCOAL)
	steel = k.finish("silo_steel", BRUSHED)
	band = k.finish("paint_silo_band", ORANGE)
	glow = k.finish("emit_fill", CYAN)
	blue = k.finish("emit_pad", CYAN)
	k.cyl("plinth", 1.26, 0.1, (0, 0, 0.05), k.finish("plinth", CHARCOAL), seg=48, bevel=0.02)
	k.cyl("body", 1.0, 2.4, (0, 0, 1.3), hull, seg=48, bevel=0.02)
	for z in (0.21, 0.7, 2.19, 2.49):
		k.torus("rib", 1.015, 0.035, (0, 0, z), dark)
	k.cyl("upper_band", 1.03, .15, (0, 0, 2.4), band, seg=48, bevel=.012)
	k.cyl("band", 1.03, 0.3, (0, 0, 0.5), band, seg=48, bevel=0.01)
	k.cyl("cap", 1.0, 0.5, (0, 0, 2.75), hull, seg=48, r2=0.86)
	k.cyl("cap_ring", 0.59, 0.06, (0, 0, 3.02), dark, seg=40, bevel=0.01)
	k.cyl("pad", 0.46, 0.05, (0, 0, 3.07), dark, seg=40, bevel=0.01)
	# Batch the roof fasteners and vertical stays into a single steel mesh.
	bolts = []
	for i in range(10):
		a = math.tau * i / 10
		bolts.append(k.cyl("roof_bolt", .055, .05, (.735*math.cos(a), .735*math.sin(a), 3.01),
			steel, seg=6, bevel=0))
	stays = []
	for i in range(10):
		angle = math.tau * i / 10
		stays.append(k.box("stay", (0.08, 0.065, 2.31), (1.035 * math.cos(angle), 1.035 * math.sin(angle), 1.35),
			steel, rot=(0, 0, angle), bevel=0.008))
	_batch(k, *bolts, *stays)
	k.torus("pad_ring", 0.36, 0.02, (0, 0, 3.11), blue)
	k.empty("lamp_pad", (0, 0, 3.3))
	for sx in (-1, 1):  # ladder up the front
		k.box("ladder_rail", (0.05, 0.05, 2.5), (sx * 0.2, -1.03, 1.3), steel, bevel=0.008)
	for i in range(11):
		k.box("ladder_rung", (0.4, 0.04, 0.04), (0, -1.03, 0.3 + i * 0.22), steel, bevel=0.0)
	k.box("hatch_frame", (0.62, 0.1, 0.72), (0, 1.02, 0.58), dark, bevel=0.03)
	k.box("hatch", (0.5, 0.06, 0.6), (0, 1.08, 0.58), k.finish("silo_hatch", CYAN[:3]), bevel=0.02)
	k.cyl("hatch_wheel", 0.08, 0.04, (0, 1.13, 0.58), steel, rot=(math.pi / 2, 0, 0), seg=16)
	k.box("fill_frame", (0.26, 0.1, 1.16), (-0.55, -0.9, 1.47), dark, rot=(0, 0, -0.5))
	windows = [k.box("fill_window", (0.15, 0.05, 0.18), (-0.58, -0.96, z), glow, rot=(0, 0, -0.5), bevel=0)
		for z in (1.095, 1.345, 1.595, 1.845)]
	_batch(k, *windows)


def _burner_gen(k):
	hull = k.finish("burner_hull", IVORY)
	dark = k.finish("burner_dark", CHARCOAL)
	steel = k.finish("burner_steel", BRUSHED)
	fire = k.mat("emit_fire", AMBER, 0.4, emit=3.2)
	enamel = k.finish("paint_burner_hopper", ORANGE)
	for x in (-0.94, 1.0):
		for y in (-0.37, 0.37):
			k.box("foot", (0.39, 0.27, 0.12), (x, y, 0.06), dark, bevel=0.01)
	k.box("firebox", (1.4, 0.95, 0.78), (-0.5, 0.0, 0.46), hull, bevel=0.05)
	k.box("firebox_top", (1.5, 1.02, 0.07), (-0.5, 0.0, 0.88), enamel, bevel=0.02)
	k.box("grate_frame", (0.96, 0.08, 0.4), (-0.5, -0.5, 0.45), dark, bevel=0.03)
	k.box("grate_glow", (0.8, 0.05, 0.26), (-0.5, -0.54, 0.45), fire, bevel=0.0)
	for i in range(5):  # grate bars
		k.box("grate_bar", (0.025, 0.06, 0.28), (-0.82 + i * 0.16, -0.56, 0.45), dark, bevel=0.0)
	k.empty("lamp_fire", (-0.5, -0.8, 0.5))
	k.cyl("stack", 0.105, 0.74, (-0.85, 0.15, 1.25), dark, seg=20)
	k.cyl("stack_shroud", 0.151, 0.34, (-0.85, 0.15, 1.12), hull, seg=20, r2=0.125)
	k.cyl("stack_lip", 0.17, 0.05, (-0.85, 0.15, 1.52), steel, seg=20, bevel=0.01)
	cap = k.empty("anim_cap", (-0.85, 0.15, 1.62))  # spinning heat cap
	k.cyl("cap_dome", 0.1, 0.1, (0, 0, 0), steel, seg=16, r2=0.02, bevel=0.005, parent=cap)
	for i in range(4):
		a = i * math.pi / 2
		k.box("cap_fin", (0.2, 0.025, 0.07), (math.cos(a) * 0.1, math.sin(a) * 0.1, -0.02), steel, rot=(0, 0.3, a), bevel=0.0, parent=cap)
	k.box("grate_eyebrow", (1.05, 0.14, 0.08), (-0.5, -0.47, 0.68), hull, bevel=0.015)
	k.box("fuel_body", (0.7, 0.85, 0.6), (0.85, 0.0, 0.38), hull, bevel=0.04)
	k.cyl("hopper", 0.4, 0.55, (0.85, 0.05, 1.0), enamel, seg=24, r2=0.14)
	k.torus("hopper_lip", 0.4, 0.03, (0.85, 0.05, 1.27), dark)
	k.cyl("hopper_lid", 0.2, 0.05, (0.85, 0.05, 1.3), dark, rot=(0.0, 0.3, 0), seg=16, bevel=0.01)
	k.cyl("feed_pipe", 0.06, 0.55, (0.3, 0.0, 0.52), steel, rot=(0, math.pi / 2, 0), seg=14)
	k.cyl("cable_reel", 0.24, 0.26, (1.0, -0.53, 0.36), dark, rot=(math.pi / 2, 0, 0), seg=24)
	k.cyl("cable_coil", 0.2, 0.2, (1.0, -0.53, 0.36), k.mat("burner_cable", RUBBER, 0.7), rot=(math.pi / 2, 0, 0), seg=24, bevel=0.0)
	k.cyl("reel_hub", 0.07, 0.34, (1.0, -0.53, 0.36), steel, rot=(math.pi / 2, 0, 0), seg=12, bevel=0.0)
	k.box("reel_stand", (0.5, 0.08, 0.1), (1.0, -0.53, 0.1), dark, bevel=0.01)


def _refinery(k):
	"""2x2 footprint (about 2.6 m wide): two tanks, a column, pipe bridges and an open stirring vat."""
	hull = k.finish("ref_hull", IVORY)
	dark = k.finish("ref_dark", CHARCOAL)
	pipe = k.finish("ref_pipe", BRUSHED)
	sulfur = k.finish("paint_ref_band", ORANGE)
	glass = k.mat("emit_glass", (0.70, 0.92, 0.25), 0.2, emit=1.6)
	_plinth(k, 2.7, 2.5, 0.1)
	for i, x in enumerate((-0.75, 0.2)):  # two upright tanks
		k.cyl("tank%d" % i, 0.42, 1.9, (x, 0.55, 1.05), hull, seg=32)
		k.sphere("tank_top%d" % i, 0.42, (x, 0.55, 2.0), hull, scale=(1, 1, 0.4))
		k.torus("tank_band%d" % i, 0.425, 0.04, (x, 0.55, 0.7 + i * 0.4), sulfur if i == 0 else dark)
		k.torus("tank_band_b%d" % i, 0.425, 0.03, (x, 0.55, 1.5), dark)
	k.cyl("column", 0.2, 2.4, (1.0, 0.7, 1.3), k.finish("ref_column", BRUSHED), seg=24)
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
	# Its top (0.615) clears the closed vat top (0.60), or the two flicker, and stays under the rim (0.64).
	k.cyl("vat_liquid", 0.52, 0.04, (-0.1, -0.7, 0.595), glass, seg=32, bevel=0.0)
	k.torus("vat_rim", 0.6, 0.04, (-0.1, -0.7, 0.6), dark)
	paddle = k.empty("anim_paddle", (-0.1, -0.7, 0.66))  # spins around Z
	k.cyl("paddle_shaft", 0.03, 0.5, (0, 0, 0.2), dark, seg=10, parent=paddle)
	for sx in (-1, 1):
		k.box("paddle_blade", (0.32, 0.06, 0.02), (sx * 0.18, 0, 0.0), dark, bevel=0.005, parent=paddle)
	k.box("sight_glass", (0.3, 0.04, 0.5), (0.2, 0.08, 1.0), glass, bevel=0.0)
	k.empty("lamp_refinery", (0.2, -0.3, 1.2))


def _fabricator(k):
	"""2x2 footprint, low workshop: glass roof strip, a gantry arm over the work bed, blue status strip."""
	hull = k.finish("fab_hull", IVORY)
	dark = k.finish("paint_fab_dark", CHARCOAL)
	blue = k.finish("emit_status", CYAN)
	glass = k.mat("fab_roof", GLASS, 0.1, 0.0, alpha=0.55)
	steel = k.finish("fab_steel", BRUSHED)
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
	k.box("bed_part", (0.5, 0.4, 0.14), (-0.3, -0.1, 0.93), k.finish("fab_part", BRUSHED), bevel=0.03)
	k.box("rail", (2.1, 0.08, 0.08), (0, -0.62, 1.55), steel, bevel=0.01)
	k.box("rail_b", (2.1, 0.08, 0.08), (0, 0.42, 1.55), steel, bevel=0.01)
	gantry = k.empty("anim_gantry", (0.3, -0.1, 1.55))  # slides along X
	k.box("gantry_beam", (0.14, 1.1, 0.12), (0, 0, 0), hull, bevel=0.02, parent=gantry)
	k.box("gantry_head", (0.22, 0.22, 0.3), (0, 0, -0.2), dark, bevel=0.03, parent=gantry)
	k.cyl("gantry_tool", 0.03, 0.3, (0, 0, -0.5), steel, seg=10, parent=gantry)
	k.sphere("work_light", 0.07, (-0.8, -0.5, 1.7), k.mat("emit_worklight", (1.0, 0.95, 0.8), 0.2, emit=3.0), seg=10)
	k.empty("lamp_work", (-0.8, -0.5, 1.6))

def _home(k, lodge=False):
	"""Shared round hall and porch, with two sleeping wings on the wider Lodge."""
	hull = k.finish("home_hull", IVORY)
	trim = k.finish("paint_home_trim", ORANGE)
	frame = k.finish("home_frame", CHARCOAL)
	hatch = k.finish("emit_skylight", CYAN)
	glow = k.mat("emit_window", (1.0, 0.79, 0.42), 0.3, emit=0.65)
	leaf = k.mat("planter_leaf", (0.44, 0.69, 0.21))
	radius = 0.91 if lodge else 1.17
	# Shift the hall back to keep the steps within the two-cell depth.
	center = 0.16
	k.cyl("plinth", radius + 0.10, 0.21, (0, center, 0.105), frame)
	k.cyl("hall", radius, 1.12, (0, center, 0.75), hull)
	k.cyl("collar", radius + 0.03, 0.15, (0, center, 1.35), trim)
	k.cyl("gasket", radius, 0.06, (0, center, 1.44), frame)
	k.cyl("roof", radius, 0.31, (0, center, 1.61), hull, r2=radius * 0.72, bevel=0.05)
	k.cyl("skylight", 0.50, 0.13, (0, center, 1.81), frame)
	k.cyl("rim", 0.38, 0.06, (0, center, 1.89), hatch)
	k.cyl("lid", 0.30, 0.05, (0, center, 1.91), frame)
	# Habitat.door_cell() approaches the first column, one cell left of the Lodge centre.
	cell_m = 1.47  # Space.CELL_M
	door_x = -cell_m if lodge else 0.0
	k.box("entry", (0.85, 0.63, 1.35), (door_x, -0.75, 0.75), frame, bevel=0.05)
	k.box("door", (0.62, 0.08, 1.04), (door_x, -1.08, 0.72), trim)
	k.box("light", (0.22, 0.05, 0.25), (door_x, -1.13, 0.96), glow)
	k.box("handle", (0.06, 0.07, 0.14), (door_x - 0.20, -1.14, 0.63), frame)
	k.empty("lamp_porch", (door_x, -1.39, 1.19))
	k.box("lintel", (1.08, 0.72, 0.11), (door_x, -1.06, 1.42), frame, rot=(0.24, 0, 0))
	k.box("awning", (1.02, 0.74, 0.13), (door_x, -1.06, 1.50), trim, rot=(0.24, 0, 0))
	k.box("step", (0.85, 0.49, 0.11), (door_x, -1.22, 0.055), hull)
	k.box("landing", (0.83, 0.34, 0.12), (door_x, -1.18, 0.16), hull)
	for side in (-1, 1):
		x = door_x + side * 0.44
		k.box("post", (0.11, 0.11, 1.20), (x, -1.26, 0.70), frame)
		k.box("boot", (0.16, 0.29, 0.32), (x, -1.26, 0.16), frame)
		k.box("band", (0.14, 0.14, 0.14), (x, -1.26, 0.39), trim)
		x = side * (0.60 if lodge else 0.83)
		k.box("planter", (0.54, 0.33, 0.22), (x, -1.05, 0.11), frame)
		k.box("lip", (0.56, 0.35, 0.10), (x, -1.05, 0.23), trim)
		for offset in (-0.16, 0, 0.16):
			k.sphere("leaves", 0.11, (x + offset, -1.05, 0.32), leaf, scale=(1, 1, 1.5), seg=8)
			k.sphere("flower", 0.05, (x + offset, -1.09, 0.47), hull, seg=8)
		if lodge:
			x = side * 1.40
			k.box("footing", (1.56, 1.80, 0.25), (x, 0.10, 0.125), frame, bevel=0.06)
			k.box("wing", (1.46, 1.67, 1.12), (x, 0.10, 0.75), hull, bevel=0.09)
			k.box("seal", (1.42, 1.62, 0.12), (x, 0.10, 1.30), frame)
			k.box("panel", (1.36, 1.55, 0.12), (x, 0.10, 1.39), trim)
			for i in range(5):
				k.box("vent", (0.06, 0.38, 0.05), (x + (i - 2) * 0.12, 0.40, 1.46), frame, bevel=0)
			# The left wing holds the porch, so its window moves to the round hall.
			if side < 0:
				x = 0.0
			k.box("sash", (0.78, 0.10, 0.55), (x, -0.75, 0.80), frame, bevel=0.04)
			for pane in (-1, 1):
				k.box("pane", (0.29, 0.05, 0.40), (x + pane * 0.17, -0.81, 0.80), glow)
		else:
			angle = side * math.radians(44)
			for name, depth, width, height, mat in (("sash", radius, 0.43, 0.63, frame),
					("pane", radius + 0.06, 0.30, 0.47, hatch)):
				pos = (depth * math.sin(angle), center - depth * math.cos(angle), 0.83)
				k.box(name, (width, 0.08, height), pos, mat, rot=(0, 0, angle))
	if lodge:
		k.cyl("chimney", 0.17, 0.83, (0.87, 0.45, 1.82), hull)
		k.cyl("flue", 0.18, 0.19, (0.87, 0.45, 2.19), trim)
		k.cyl("cap", 0.22, 0.10, (0.87, 0.45, 2.32), frame)
		k.empty("slot_bed", (-1.40, 0.10, 0.25))
		k.empty("slot_table", (0, 0.16, 0.25))
		k.empty("slot_shelf", (1.40, 0.10, 0.25))
	# Keep the door addressable while batching static surfaces by material.
	_batch(k, *(o for o in k.objs if o.type == "MESH" and o.name != "door"))



def _habitat(k):
	"""2x2 footprint, about 2.2 m tall: a cosy rounded dome on a low ring wall, a front door with a small
	porch roof, two round amber windows, a porch lamp, a short antenna and a planter by the door."""
	hull = k.finish("hab_hull", IVORY)
	wall = k.mat("hab_wall", (0.36, 0.56, 0.56), 0.55, 0.15)
	dark = k.finish("hab_dark", CHARCOAL)
	steel = k.finish("hab_steel", BRUSHED)
	warm = k.finish("paint_hab_trim", ORANGE)
	door = k.mat("hab_door", WOOD, 0.6)
	glow = k.mat("emit_window", (1.0, 0.72, 0.30), 0.3, emit=0.6)
	lamp = k.mat("emit_lamp", (1.0, 0.85, 0.5), 0.3, emit=1.2)
	R = 1.2
	base = 0.62  # height of the ring wall
	rise = 1.25  # dome height as a multiple of R
	k.cyl("plinth", 1.42, 0.1, (0, 0, 0.05), k.finish("plinth", CHARCOAL), seg=48, bevel=0.02)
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


def _beacon(k):
	"""One-cell waypoint. Keep the two illuminated lenses on one switchable surface."""
	hull = k.finish("ivory", IVORY)
	trim = k.finish("slate", CHARCOAL)
	accent = k.finish("paint_orange", ORANGE)
	light = k.mat("emit_ring", (0.12, 0.88, 1.0), rough=0.3, emit=2.2)
	lamp_height = 1.55

	base = k.box("beacon_body", (1.32, 1.32, 0.16), (0, 0, 0.08), trim, bevel=0.05)
	k.box("deck", (1.30, 1.30, 0.17), (0, 0, 0.23), hull, bevel=0.05)
	for x in (-0.50, 0.50):
		for y in (-0.50, 0.50):
			k.cyl("bolt", 0.065, 0.06, (x, y, 0.33), trim, seg=8, bevel=0.006)

	k.cyl("foot", 0.55, 0.11, (0, 0, 0.36), trim, seg=16)
	k.cyl("housing", 0.50, 0.43, (0, 0, 0.61), hull, seg=16)
	k.box("latch_socket", (0.25, 0.12, 0.34), (0, -0.49, 0.55), trim, bevel=0.035)
	k.box("latch", (0.18, 0.09, 0.26), (0, -0.54, 0.55), accent, bevel=0.025)
	k.cyl("gasket", 0.495, 0.26, (0, 0, 0.93), trim, seg=24)
	k.cyl("cap", 0.55, 0.22, (0, 0, 1.14), hull, seg=16, bevel=0.04)
	k.cyl("socket", 0.34, 0.10, (0, 0, 1.28), trim, seg=16)
	k.cyl("collar", 0.245, 0.10, (0, 0, 1.37), accent, seg=16)
	k.cyl("lamp_rim", 0.15, 0.07, (0, 0, lamp_height + 0.16), trim, seg=16)
	_batch(k, base, *k.objs[1:])

	ring = k.cyl("emit_ring", 0.515, 0.15, (0, 0, 0.93), light, seg=24)
	lens = k.cyl("lens", 0.115, 0.29, (0, 0, lamp_height), light, seg=16)
	_batch(k, ring, lens)
	k.empty("lamp_beacon", (0, 0, lamp_height))


def _wind_turbine(k):
	"""2.94 m square placement, 7.35 m to the upright blade tip."""
	cell = 1.47
	radius = cell
	hub = 5 * cell - radius
	shaft = (math.pi / 2, 0, 0)
	ivory = k.finish("tower", IVORY)
	trim = k.finish("frame", CHARCOAL)
	orange = k.finish("paint_safety", ORANGE)
	steel = k.finish("steel", BRUSHED)

	base = k.box("wind_turbine", (2.12, 2.12, 0.22), (0, 0, 0.11), trim, bevel=0.055)
	k.box("deck", (1.98, 1.98, 0.34), (0, 0, 0.37), ivory, bevel=0.06)
	for x in (-0.78, 0.78):
		for y in (-0.78, 0.78):
			k.box("guard", (0.48, 0.48, 0.31), (x, y, 0.36), orange, bevel=0.055)
			k.cyl("bolt", 0.095, 0.08, (x, y, 0.57), trim, seg=8)
	k.cyl("socket", 0.63, 0.20, (0, 0, 0.63), trim, seg=20)
	k.cyl("flange", 0.47, 0.19, (0, 0, 0.81), orange, seg=20)
	foot = 0.89
	k.cyl("mast", 0.43, hub - foot, (0, 0, (hub + foot) / 2), ivory, r2=0.20, seg=20)
	for z, width, finish in [(1.57, 0.10, trim), (3.32, 0.19, orange), (4.72, 0.12, trim)]:
		# Follow the taper so the bands stay proud of the mast.
		r = 0.43 - 0.23 * (z - foot) / (hub - foot)
		k.cyl("band", r + 0.022, width, (0, 0, z), finish, seg=20)
	k.cyl("yaw", 0.26, 0.31, (0, 0, hub - 0.37), trim, seg=16)
	k.cyl("nacelle", 0.39, 1.12, (0, 0.06, hub), ivory, shaft, seg=16, bevel=0.05)
	k.cyl("exhaust", 0.35, 0.14, (0, 0.65, hub), trim, shaft, seg=16)
	k.cyl("cap", 0.31, 0.10, (0, 0.74, hub), orange, shaft, seg=16)
	for side in (-1, 1):
		k.box("vent", (0.07, 0.39, 0.11), (side * 0.37, 0.13, hub), steel)
	k.cyl("bearing", 0.37, 0.18, (0, -0.52, hub), trim, shaft, seg=20)
	_batch(k, base, *k.objs[1:])
	bpy.ops.object.transform_apply(location=True)

	# Join in shaft space, then bake only rotation so local +Z is the Godot spin axis.
	center = (0, -0.71, hub)
	rotor = k.cyl("anim_rotor", 0.29, 0.36, center, ivory, shaft, seg=20, r2=0.23, bevel=0.035)
	k.cyl("rim", 0.18, 0.09, (0, -0.91, hub), orange, shaft, seg=16)
	k.cyl("boss", 0.13, 0.07, (0, -0.97, hub), trim, shaft, seg=16)
	# Narrow root, broad shoulder and clipped tip in the rotor plane.
	outline = [(-0.07, 0.2), (0.07, 0.2), (0.07, 0.36), (0.20, 0.55),
		(0.055, radius), (-0.055, radius), (-0.20, 0.55), (-0.07, 0.36)]
	n = len(outline)
	for index in range(3):
		mesh = bpy.data.meshes.new("blade")
		vertices = [(x, y, z) for y in (-0.065, 0.065) for x, z in outline]
		faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
		for i in range(n):
			j = (i + 1) % n
			faces.append((i, i + n, j + n, j))
		mesh.from_pydata(vertices, [], faces)
		blade = bpy.data.objects.new("blade", mesh)
		bpy.context.collection.objects.link(blade)
		blade.location = center
		blade.rotation_euler.y = index * math.tau / 3
		bpy.context.view_layer.objects.active = blade
		k._finish(orange, "blade", 0.018, None, smooth=False)
	_batch(k, rotor, *k.objs[2:])
	bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)


def _bulletin_board(k):
	# One cell across, two deep (1.47 x 2.94 m), 1.94 m high. Exposed timber per #264.
	timber = k.mat("timber", WOOD, 0.6)
	trim = k.finish("iron", CHARCOAL)
	cap = k.finish("paint_post_cap", ORANGE)
	paper = k.finish("paper", IVORY)
	for x in (-1.20, 1.20):
		k.box("shoe", (0.50, 0.58, 0.30), (x, 0, 0.15), trim, bevel=0.035)
		k.box("post", (0.30, 0.34, 1.48), (x, 0, 1.0), timber)
		k.box("collar", (0.37, 0.40, 0.09), (x, 0, 1.69), trim)
		k.box("finial", (0.43, 0.46, 0.22), (x, 0, 1.83), cap, bevel=0.045)
	for z in (0.58, 0.84, 1.10, 1.36, 1.62):
		k.box("plank", (2.16, 0.18, 0.26), (0, 0, z), timber, bevel=0.012)
	frame = k.objs[0]
	_batch(k, frame, *k.objs[1:])
	frame.name = "bulletin_board"
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

	# Each pin disappears with its sheet when a slot is empty.
	pins = [(-0.64, (0.91, 0.22, 0.10)), (0, (0.10, 0.69, 0.82)), (0.64, (1.0, 0.74, 0.09))]
	for slot, (x, color) in enumerate(pins, 1):
		note = k.box(f"note_{slot}", (0.49, 0.05, 0.64), (x, -0.11, 1.10), paper, bevel=0.005)
		pin = k.sphere("pin", 0.085, (x, -0.16, 1.39), k.mat(f"pin_{slot}", color), seg=10)
		_batch(k, note, pin)

	# Turn the assembled board to face -X so the long edge follows Godot Z.
	for part in k.objs:
		part.location.x, part.location.y = part.location.y, -part.location.x
		part.rotation_euler.z -= math.pi / 2


def _signal_spire(k):
	"""Split Gantry (#1201). One permanent deck, two exclusive stages and 33 deliveries on a 4.41 m square."""
	from mathutils import Euler, Vector

	hull = k.finish("spire_hull", IVORY)
	dark = k.finish("spire_dark", CHARCOAL)
	steel = k.finish("spire_steel", BRUSHED)
	warm = k.finish("paint_spire_trim", ORANGE)
	lens = k.mat("emit_lens", AMBER, 0.1, emit=1.0)
	lamp = k.mat("emit_lamp", (1.0, 0.85, 0.5), 0.3, emit=1.0)
	corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
	levels = (0.72, 1.5, 2.7, 3.8, 4.9)

	def joint(i, z):
		# Each leg tapers from its hinge to the corner of the 64 cm lens platform.
		x, y = corners[i % 4]
		half = 1.26 - 0.94 * (z - levels[0]) / (levels[-1] - levels[0])
		return Vector((x * half, y * half, z))

	def bar(a, b, width, material, bevel=0):
		a, b = Vector(a), Vector(b)
		rot = (b - a).to_track_quat("Z", "Y").to_euler()
		return k.box("rail", (width, width, (b - a).length), (a + b) / 2, material, rot=rot, bevel=bevel)

	def cable(points, radius, material):
		# A continuous tube avoids pairs of flush end caps at each bend.
		curve = bpy.data.curves.new("lead", "CURVE")
		curve.dimensions = "3D"
		curve.bevel_depth = radius
		curve.bevel_resolution = 1
		curve.resolution_u = 3
		curve.use_fill_caps = True
		path = curve.splines.new("BEZIER")
		path.bezier_points.add(len(points) - 1)
		for knot, point in zip(path.bezier_points, points):
			knot.co = point
			knot.handle_left_type = knot.handle_right_type = "AUTO"
		obj = bpy.data.objects.new("lead", curve)
		bpy.context.collection.objects.link(obj)
		curve.materials.append(material)
		bpy.ops.object.select_all(action="DESELECT")
		obj.select_set(True)
		bpy.context.view_layer.objects.active = obj
		bpy.ops.object.convert(target="MESH")
		k.objs.append(obj)

	def batch(name, pieces):
		# Bake the local axes before parenting so the stage bounds and animation pivots stay in tower space.
		if len(pieces) > 1:
			_batch(k, *pieces)
		obj = pieces[0]
		obj.name = name
		bpy.ops.object.select_all(action="DESELECT")
		obj.select_set(True)
		bpy.context.view_layer.objects.active = obj
		bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
		return obj

	def deck():
		k.cyl("plinth", 2.1, 0.15, (0, 0, 0.085), dark, seg=40, bevel=0.012)
		k.cyl("deck", 1.75, 0.10, (0, 0, 0.19), dark, seg=32, bevel=0)
		k.cyl("socket", 0.71, 0.16, (0, 0, 0.28), steel, seg=24, bevel=0)
		k.cyl("seat", 0.59, 0.08, (0, 0, 0.36), dark, seg=24, bevel=0)
		for x, y in corners:
			foot = (1.47 * x, 1.47 * y)
			k.cyl("shoe", 0.37, 0.21, (*foot, 0.105), dark, seg=8, bevel=0)
			k.box("foot", (0.5, 0.5, 0.42), (*foot, 0.40), hull, bevel=0.04)
			k.box("cap", (0.56, 0.56, 0.085), (*foot, 0.635), warm, bevel=0.008)
			p = Vector((1.26 * x, 1.26 * y, 0.72))
			axle = Vector((0.24, 0, 0))
			k.beam("hinge", p - axle, p + axle, 0.17, steel, seg=12)
			k.beam("pin", p - axle * 1.24, p + axle * 1.24, 0.115, warm, seg=8)
			bar((0.34 * x, 0.24 * y, 0.22), (1.4 * x, 1.35 * y, 0.22), 0.26, steel)
			bar((0.95 * x, 0.93 * y, 0.31), p, 0.23, hull, 0.012)
		for side in (-1, 1):
			for i in range(-2, 3):
				k.box("vent", (0.44, 0.085, 0.08), (side * 1.29, i * 0.15, 0.26), steel, bevel=0)
				a = i * 0.15
				k.box("stripe", (0.085, 0.24, 0.064), (1.51 * math.sin(a), side * 1.51 * math.cos(a), 0.254),
					warm, rot=(0, 0, -side * a + 0.27), bevel=0)
			for x, y in ((side, 0), (0, side)):
				k.box("rim", (1.04, 0.19, 0.08), (1.89 * x, 1.89 * y, 0.17), steel, rot=(0, 0, x * math.pi / 2), bevel=0)
				k.box("tab", (0.48, 0.13, 0.05), (1.89 * x, 1.89 * y, 0.222), warm, rot=(0, 0, x * math.pi / 2), bevel=0)
		batch("plinth", k.objs[:])

	def torn_arm(a, bend, tip):
		bend, tip = Vector(bend), Vector(tip)
		axis = (tip - bend).normalized()
		bar(a, bend, 0.17, steel, 0.01)
		bar(bend - axis * 0.05, tip, 0.16, steel, 0.01)
		k.beam("cuff", bend - axis * 0.09, bend + axis * 0.08, 0.14, dark, seg=8)
		k.beam("band", bend + axis * 0.04, bend + axis * 0.12, 0.165, warm, seg=10)
		cross = axis.to_track_quat("Z", "Y")
		for side, length in ((1, 0.21), (-1, 0.10)):
			offset = cross @ Vector((0.063 * side, 0, 0))
			bar(tip + offset - axis * 0.03, tip + offset * 1.7 + axis * length, 0.062, steel)

	def torn_hoop(centre, angles, start, stop):
		rotation = Euler(angles).to_matrix()

		def point(a, radius=0.95):
			return Vector(centre) + rotation @ Vector((radius * math.cos(a), radius * math.sin(a), 0))

		steps = math.ceil((stop - start) * 2)
		cable([point(start + (stop - start) * i / steps) for i in range(steps + 1)], 0.09, warm)
		for a in (start, stop):
			k.beam("cut", point(a - 0.06), point(a + 0.06), 0.102, dark, seg=8)
		for a in (0, math.pi / 2, math.pi):
			if start < a < stop:
				k.beam("ferrule", point(a - 0.10), point(a + 0.10), 0.13, hull)
				bar(point(a), point(a + 0.11, 0.45), 0.075, dark)

	def wreck():
		start = len(k.objs)
		rear = [joint(3, 0.70), (-1.5, 1.08, 1.83), (-1.93, 0.76, 2.71)]
		front = [joint(0, 0.70), (-1.46, -0.81, 1.64), (-1.72, -0.49, 2.48)]
		for rail in (rear, front):
			foot, knee, shoulder = rail
			bar(foot, knee, 0.14, steel)
			bar(knee, shoulder, 0.14, steel)
			bar(foot.lerp(knee, 0.11), foot.lerp(knee, 0.60), 0.21, hull, 0.01)
			k.beam("collar", foot.lerp(knee, 0.58), foot.lerp(knee, 0.74), 0.14, warm, seg=8)
		for a, b in zip(rear, front):
			bar(a, b, 0.085, dark)
		for a, b in zip(rear, front[1:]):
			bar(a, b, 0.09, dark)
		torn_arm(rear[-1], (-1.03, 0.82, 2.72), (-0.78, 0.65, 2.08))
		torn_arm(front[-1], (-1.06, -0.46, 2.26), (-0.55, -0.67, 2.4))
		torn_arm(joint(2, 0.68), (1.46, 0.78, 0.95), (1.19, 0.11, 0.52))
		torn_arm(joint(1, 0.68), (1.66, -0.91, 1.11), (1.69, -0.24, 0.71))
		cable([(-0.79, 0.67, 2.16), (-0.37, 0.51, 0.91), (0.34, 0.27, 0.49), (0.47, -0.52, 0.45)], 0.05, dark)
		cable([(-0.56, -0.67, 2.4), (-0.25, -0.59, 1.76), (0.28, -0.66, 1.61), (0.52, -0.60, 0.92)], 0.046, warm)
		torn_hoop((0.66, -0.13, 0.66), (0.28, 0.04, 0.07), -1.49, 2.54)
		torn_hoop((-0.35, 0.01, 0.82), (-0.16, 0.60, 0.12), 2.74, 4.57)
		k.beam("core", (0, 0, 0.36), (0.52, -0.53, 0.83), 0.33, hull, seg=12)
		k.beam("cap", (0.49, -0.50, 0.80), (0.62, -0.63, 0.93), 0.34, dark, seg=12)
		batch("stage_broken", k.objs[start:])

	def receiver():
		stage = k.empty("stage_base", (0, 0, 0))
		start = len(k.objs)
		k.cyl("core", 0.39, 0.72, (0, 0, 0.80), hull, seg=16, bevel=0.02)
		k.cyl("foot", 0.48, 0.12, (0, 0, 0.43), hull, seg=16, r2=0.41, bevel=0)
		k.cyl("band", 0.405, 0.09, (0, 0, 0.91), k.finish("emit_receiver", CYAN), seg=16, bevel=0)
		k.box("door", (0.34, 0.10, 0.41), (0, -0.39, 0.65), k.mat("spire_door", WOOD, 0.6))
		k.cyl("collar", 0.42, 0.13, (0, 0, 1.17), dark, seg=16)
		k.cyl("socket", 0.34, 0.12, (0, 0, 1.26), warm, seg=16, bevel=0.01)
		k.cyl("bore", 0.22, 0.06, (0, 0, 1.31), dark, seg=16, bevel=0)
		for x in (-1, 1):
			cable([(x * 0.32, 0, 0.70), (x * 0.65, 0.12, 0.37), (x * 1.17, 0.85, 0.39),
				(x * 1.28, 1.28, 0.64)], 0.06, dark)
		batch("receiver", k.objs[start:]).parent = stage
		k.sphere("emit_lamp", 0.065, (0, -0.39, 1.02), lamp, seg=8, parent=stage)
		k.empty("lamp_door", (0, -0.54, 1.02), parent=stage)

	def post(number, i, tier):
		lo, hi = levels[tier:tier + 2]
		start = len(k.objs)
		# Stagger the ends inside the orange couplings so adjoining tubes never share a cap.
		k.beam("leg", joint(i, lo + 0.025), joint(i, hi - 0.015), 0.086, steel, seg=8)
		if tier == 0:
			bar(joint(i, 0.81), joint(i, 1.39), 0.22, hull, 0.012)
		k.beam("coupling", joint(i, hi - 0.125), joint(i, hi + 0.09), 0.132, warm, seg=8)
		batch("part_%02d" % number, k.objs[start:])

	def frame(number, i, tier):
		lo, hi = levels[tier:tier + 2]
		batch("part_%02d" % number, [
			k.beam("rail", joint(i, hi), joint(i + 1, hi), 0.056, steel, seg=8),
			k.beam("brace", joint(i, lo), joint(i + 1, hi), 0.043, dark, seg=6)])

	def tower():
		for i in range(4):
			post(i + 1, i, 0)
			frame(i + 5, i, 0)
		k.cyl("part_09", 0.125, 1.02, (0, 0, 1.81), steel, seg=12, bevel=0)
		k.cyl("part_10", 0.175, 0.20, (0, 0, 2.26), warm, seg=12, bevel=0)
		# Raise the rear gantry first to leave an open face around the receiver at delivery 16.
		for number, tier in ((11, 1), (14, 2)):
			post(number, 2, tier)
			post(number + 1, 3, tier)
			frame(number + 2, 2, tier)
		for number, tier in ((17, 1), (22, 2)):
			post(number, 0, tier)
			post(number + 1, 1, tier)
			for offset, i in enumerate((3, 1, 0)):
				frame(number + 2 + offset, i, tier)
		k.cyl("part_27", 0.11, 1.68, (0, 0, 3.14), steel, seg=12, bevel=0)

	def crown():
		rotor = k.empty("part_28", (0, 0, 3.99))
		start = len(k.objs)
		k.torus("ring", 1.02, 0.088, (0, 0, 0), warm)
		k.cyl("hub", 0.18, 0.21, (0, 0, 0), dark, seg=12, bevel=0)
		for i in range(4):
			a = i * math.pi / 2
			end = Vector((math.cos(a), math.sin(a), 0)) * 1.02
			k.beam("spoke", end * 0.11, end, 0.045, dark, seg=8)
			k.sphere("stud", 0.12, end, hull, seg=8)
		batch("anim_ring", k.objs[start:]).parent = rotor
		for number, pair in ((29, (2, 3)), (30, (0, 1))):
			batch("part_%02d" % number, [k.beam("leg", joint(i, 3.84), joint(i, 4.93), 0.082, steel, seg=8) for i in pair])
		batch("part_31", [k.beam("brace", joint(i, 3.8), joint(i + 1, 4.9), 0.045, dark, seg=6) for i in range(4)])
		batch("part_32", [
			k.cyl("platform", 0.54, 0.16, (0, 0, 4.95), dark, seg=20),
			k.cyl("cradle", 0.35, 0.33, (0, 0, 5.15), steel, seg=8, r2=0.27)])
		beacon = k.empty("part_33", (0, 0, 0))
		k.cyl("emit_lens", 0.36, 0.72, (0, 0, 5.62), lens, seg=6, r2=0.0, bevel=0, parent=beacon)
		k.empty("lamp_lens", (0, 0, 5.5), parent=beacon)

	deck()
	wreck()
	receiver()
	tower()
	crown()


def _vein_extractor(k):
	"""2x2 footprint, about 2.8 m tall: open steel frame tower over a bore, big rotating head,
	ore chute into a side bin, hazard stripes on the base, beacon on top."""
	hull = k.finish("vex_hull", IVORY)
	dark = k.finish("vex_dark", CHARCOAL)
	steel = k.finish("vex_steel", BRUSHED)
	hazard = k.finish("paint_vex_hazard", ORANGE)
	ore = k.mat("vex_ore", (0.55, 0.40, 0.30), 0.85)
	beacon = k.mat("emit_beacon", (1.0, 0.45, 0.25), 0.2, emit=3.0)
	_plinth(k, 2.7, 2.5, 0.1)
	k.box("base", (2.2, 2.0, 0.35), (0, 0, 0.27), hull, bevel=0.05)
	for i in range(6):  # hazard stripes along the front edge of the base
		k.box("stripe", (0.2, 0.04, 0.3), (-0.9 + i * 0.36, -1.02, 0.27), hazard if i % 2 == 0 else dark, bevel=0.0)
	k.cyl("bore_collar", 0.62, 0.14, (0, 0, 0.5), dark, seg=32)
	k.cyl("bore", 0.42, 0.06, (0, 0, 0.58), k.mat("vex_bore", RUBBER, 0.9), seg=32, bevel=0.0)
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
	hull = k.finish("gd_hull", IVORY)
	dark = k.finish("gd_dark", CHARCOAL)
	soil = k.mat("gd_soil", (0.34, 0.22, 0.15), 0.9)
	leaf = k.mat("gd_leaf", (0.30, 0.62, 0.30), 0.6)
	leaf2 = k.mat("gd_leaf2", (0.45, 0.72, 0.32), 0.6)
	glass = k.mat("gd_glass", (0.70, 0.90, 0.95), 0.05, 0.0, alpha=0.25)
	tank = k.mat("paint_gd_tank", (0.40, 0.62, 0.72), 0.3, 0.3)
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


def _tower_half(z, stops):
	"""Half width of the pylon at height z, linear between (z, half) stops."""
	for (z0, h0), (z1, h1) in zip(stops, stops[1:]):
		if z <= z1:
			return h0 + (h1 - h0) * (z - z0) / (z1 - z0)
	return stops[-1][1]


def _power_pole(k):
	"""A steel lattice pylon: four legs, three cross-arms with hanging insulators and a pointed top."""
	slate = k.finish("slate", CHARCOAL)
	orange = k.finish("paint_orange", ORANGE)
	steel = k.finish("steel", BRUSHED)
	glass = k.mat("insulator", (0.45, 0.78, 0.82), rough=0.3)
	corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
	stops = [(0.08, 0.50), (1.45, 0.20), (3.55, 0.12)]
	levels = [0.1, 0.62, 1.08, 1.45, 1.84, 2.2, 2.54, 2.88, 3.22, 3.55]

	def beam(name, p0, p1, thick):
		k.beam(name, p0, p1, thick, steel, seg=6)  # thin struts: six sides read as round

	def corner(c, z):
		h = _tower_half(z, stops)
		return (c[0] * h, c[1] * h, z)

	for x in (-0.50, 0.50):
		for y in (-0.50, 0.50):
			k.box("foot", (0.2, 0.2, 0.14), (x, y, 0.07), slate, bevel=0.025)
	for c in corners:
		for (z0, _), (z1, _) in zip(stops, stops[1:]):
			beam("leg", corner(c, z0), corner(c, z1), 0.036)
	for z0, z1 in zip(levels, levels[1:]):
		for a, b in zip(corners, corners[1:] + corners[:1]):
			beam("ring", corner(a, z1), corner(b, z1), 0.022)
			beam("cross", corner(a, z0), corner(b, z1), 0.022)
			beam("cross", corner(b, z0), corner(a, z1), 0.022)
	# cross-arms, along X: flat bottom chords and sloping top chords to the tips. CableView hangs its wires under the
	# insulators of the middle one (ARM_REACH_M, WIRE_HEIGHT_M).
	rise, thick = 0.22, 0.028
	for z, reach in ((2.20, 0.98), (2.88, 0.80), (3.40, 0.56)):
		half = _tower_half(z, stops)
		for s in (-1, 1):
			tip = (s * reach, 0, z)
			for y in (-half, half):
				beam("chord_low", (s * half, y, z), tip, thick)
				beam("chord_top", (s * half, y, z + rise), tip, thick)
				mid = (s * (half + reach) / 2, y / 2, z)
				beam("post", mid, (mid[0], mid[1], z + rise / 2), thick * 0.7)
			k.beam("drop", tip, (s * reach, 0, z - 0.30), 0.018, slate, seg=6)
			for disc in range(3):
				k.cyl("disc", 0.062, 0.045, (s * reach, 0, z - 0.07 - disc * 0.085), glass, seg=10, bevel=0.0)
			k.box("tip", (0.09, 0.09, 0.07), (s * reach, 0, z + 0.01), orange, bevel=0.01)
		for y in (-half, half):
			beam("through", (-half, y, z), (half, y, z), thick)
	for c in corners:
		beam("peak", corner(c, 3.55), (0, 0, 3.92), 0.028)

	# One static mesh lets all pieces sharing a finish use a single surface.
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.convert(target="MESH")
	bpy.ops.object.join()
	pole = bpy.context.active_object
	pole.name = "power_pole"
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	k.objs = [pole]


def _power_cable(k):
	segments, sides = 12, 6
	radius, sag = 0.032, 0.36
	vertices, faces = [], []
	for ring in range(segments + 1):
		t = ring / segments
		# Parallel rings keep the ends flush and the diameter fixed when Godot scales +Z (Blender -Y).
		height = -4 * sag * t * (1 - t)
		for side in range(sides):
			angle = math.tau * side / sides
			vertices.append((radius * math.cos(angle), -t, height + radius * math.sin(angle)))
			if ring:
				a = (ring - 1) * sides + side
				b = (ring - 1) * sides + (side + 1) % sides
				faces.append((a, b, b + sides, a + sides))
	mesh = bpy.data.meshes.new("power_cable")
	mesh.from_pydata(vertices, [], faces)
	mesh.materials.append(k.finish("insulation", CHARCOAL))
	for face in mesh.polygons:
		face.use_smooth = True
	cable = bpy.data.objects.new("power_cable", mesh)
	bpy.context.scene.collection.objects.link(cable)
	k.objs.append(cable)


def _power_junction(k):
	hull = k.finish("ivory", IVORY)
	trim = k.finish("slate", CHARCOAL)
	k.box("foot", (0.48, 0.48, 0.12), (0, 0, 0.06), trim, bevel=0.03)
	k.box("body", (0.30, 0.30, 0.75), (0, 0, 0.495), hull, bevel=0.03)
	k.box("band", (0.32, 0.32, 0.10), (0, 0, 0.25), k.finish("paint_junction_band", ORANGE), bevel=0.02)
	k.box("collar", (0.40, 0.40, 0.12), (0, 0, 0.86), trim, bevel=0.03)
	k.cyl("bezel", 0.125, 0.05, (0, 0, 0.94), trim, seg=16, bevel=0)
	k.cyl("lens", 0.09, 0.08, (0, 0, 0.96), k.finish("emit_status", CYAN), seg=16, bevel=0)
	for x in (-0.20, 0.20):  # 0.12 m of each port shows outside the body, at PORT_HEIGHT_M in cable_view.gd
		k.cyl("port", 0.06, 0.14, (x, 0, 0.40), k.finish("steel", BRUSHED), rot=(0, math.pi / 2, 0), seg=12, bevel=0)
	_join(k, "power_junction")


def _power_run(k):
	# One metre of ground cable along Blender -Y (Godot +Z), scaled to half a cell by the game. The round start closes
	# corners, and the half coupler at the end meets the one of the next cell.
	along = (math.pi / 2, 0, 0)
	radius = 0.05
	rubber = k.finish("insulation", CHARCOAL)
	k.cyl("cable", radius, 1.0, (0, -0.5, 0), rubber, rot=along, seg=8, bevel=0)
	k.sphere("elbow", radius, (0, 0, 0), rubber, seg=8)
	k.cyl("coupler", 0.08, 0.12, (0, -0.94, 0), k.finish("steel", BRUSHED), rot=along, seg=10, bevel=0)
	_join(k, "power_run")


def _join(k, name):
	"""One static mesh, so a MultiMesh can draw it and pieces with the same finish share a surface."""
	bpy.ops.object.select_all(action="SELECT")
	bpy.context.view_layer.objects.active = k.objs[0]
	bpy.ops.object.convert(target="MESH")
	bpy.ops.object.join()
	joined = bpy.context.active_object
	joined.name = name
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	k.objs = [joined]


UNLINKED_TILT_DEG = 48.0  # matches the game camera's pitch below the horizon


def _power_unlinked(k):
	# Fixed tilt, not a billboard: lean the plug back so its front faces the 48-degree game camera.
	hull = k.finish("ivory", IVORY)
	trim = k.finish("slate", CHARCOAL)
	k.box("plug_body", (0.50, 0.12, 0.38), (0, 0, 0.30), hull, bevel=0.07)
	for x in (-0.15, 0.15):
		k.box("plug_pin", (0.09, 0.12, 0.25), (x, 0, 0.59), hull, bevel=0.025)
	k.box("plug_stem", (0.12, 0.12, 0.11), (0, 0, 0.055), trim, bevel=0.02)
	from mathutils import Matrix
	tilt = Matrix.Rotation(math.radians(-UNLINKED_TILT_DEG), 4, "X")
	bpy.context.view_layer.update()  # matrix_world must include each box's location before it is baked
	for obj in k.objs:  # bake into the mesh so the bounding box stays tight
		obj.data.transform(tilt @ obj.matrix_world)
		obj.matrix_world = Matrix()
	# Pivot at the footprint centre on the ground, measured on the beveled mesh (the bevel cuts sharp corners away).
	deps = bpy.context.evaluated_depsgraph_get()
	verts = [v.co for o in k.objs for v in o.evaluated_get(deps).data.vertices]
	mid_y = (min(v.y for v in verts) + max(v.y for v in verts)) / 2.0
	lowest = min(v.z for v in verts)
	for obj in k.objs:
		obj.data.transform(Matrix.Translation((0.0, -mid_y, -lowest)))


FRONT_ANGLE = math.tau * 0.75  # the -Y side of a ring, which every model keeps as its front


def _rock_ring(k, radius, count, size, seed, mat, front_gap):
	"""Faceted rocks round the origin, cut flat at the ground. The front stays open within `front_gap` radians."""
	import bmesh
	rng = random.Random(seed)
	for i in range(count):
		angle = math.tau * i / count + rng.uniform(-0.1, 0.1)
		if abs(angle - FRONT_ANGLE) < front_gap:
			continue
		rock_size = size * rng.uniform(0.75, 1.3)
		bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rock_size,
			location=(math.cos(angle) * radius, math.sin(angle) * radius, rock_size * 0.35))
		rock = bpy.context.active_object
		rock.scale = (1.1, 0.9, 0.7)
		rock.rotation_euler = (rng.random(), rng.random(), rng.random() * 6)
		bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
		bm = bmesh.new()
		bm.from_mesh(rock.data)
		bmesh.ops.bisect_plane(bm, geom=[*bm.verts, *bm.edges, *bm.faces], plane_co=(0, 0, 0),
			plane_no=(0, 0, 1), clear_inner=True)
		bm.to_mesh(rock.data)
		bm.free()
		k._finish(mat, "rock", 0, None, smooth=False)


def _geothermal_tap(k):
	hull = k.finish("tap_hull", IVORY)
	dark = k.finish("tap_dark", CHARCOAL)
	steel = k.finish("tap_steel", BRUSHED)
	band = k.finish("paint_tap_band", ORANGE)
	_rock_ring(k, 1.275, 17, 0.2, 3, k.mat("basalt", BASALT, 0.9), front_gap=0.35)
	k.cyl("vent_glow", 1.02, 0.05, (0, 0, 0.025), k.mat("emit_vent", (0.98, 0.56, 0.22), emit=3.0), seg=9, bevel=0)
	k.cyl("plinth", 0.95, 0.16, (0, 0, 0.12), dark, seg=8)
	k.cyl("well", 0.58, 0.85, (0, 0, 0.62), hull)
	k.cyl("well_band", 0.63, 0.14, (0, 0, 0.42), band)
	k.cyl("cap_collar", 0.63, 0.14, (0, 0, 0.96), dark)
	k.dome("cap", 0.56, (0, 0, 1.02), hull, 0.55)
	k.cyl("stack", 0.17, 0.55, (0, 0, 1.5), steel)
	k.torus("stack_lip", 0.18, 0.045, (0, 0, 1.78), dark)
	for sx in (-1, 1):
		k.box("turbine", (0.46, 0.62, 0.55), (sx * 0.88, 0.12, 0.46), hull, bevel=0.06)
		k.box("turbine_band", (0.48, 0.64, 0.1), (sx * 0.88, 0.12, 0.62), band)
		k.cyl("fan_ring", 0.19, 0.08, (sx * 0.88, 0.12, 0.76), dark)
		k.beam("pipe", (sx * 0.5, 0, 0.75), (sx * 0.82, 0.1, 0.72), 0.09, steel)
		for sy in (-1, 1):
			k.beam("leg", (sx * 0.62, sy * 0.62, 0.12), (sx * 0.34, sy * 0.34, 0.9), 0.06, dark)
	k.box("gauge_panel", (0.42, 0.08, 0.3), (0, -0.62, 0.68), dark)
	k.box("gauge_light", (0.28, 0.04, 0.09), (0, -0.67, 0.72), k.finish("emit_status", CYAN))
	k.torus("valve", 0.15, 0.035, (0, -0.68, 0.32), band, rot=(math.pi / 2, 0, 0))
	_join(k, "geothermal_tap")
	# The game turns each fan round its node's origin. Kit.box leaves its own origin at the model's centre,
	# so an empty holds the pivot.
	for name, x in (("anim_fan", -0.88), ("anim_fan_2", 0.88)):
		fan = k.empty(name, (x, 0.12, 0.81))
		k.box("fan_bar", (0.3, 0.06, 0.04), (0, 0, 0), steel, bevel=0.01, parent=fan)
	k.empty("lamp_status", (0, -0.8, 0.72))
	k.empty("emit_steam", (0, 0, 1.82))


def _hot_spring(k):
	dark = k.finish("spring_dark", CHARCOAL)
	steel = k.finish("spring_steel", BRUSHED)
	deck = k.mat("spring_deck", WOOD, 0.7)
	k.cyl("bed", 1.95, 0.08, (0, 0, 0.04), k.mat("sand", (0.72, 0.64, 0.5), 0.95), seg=14)
	# Without a bevel the smooth normals lean outward at the edge, which shades the pool from light to dark.
	k.cyl("water", 1.55, 0.05, (0, 0, 0.13), k.mat("emit_water", (0.22, 0.72, 0.74), 0.12, emit=0.35), seg=20, bevel=0)
	_rock_ring(k, 1.68, 24, 0.27, 7, k.mat("grey_stone", (0.55, 0.53, 0.52), 0.85), front_gap=0.42)
	_rock_ring(k, 1.82, 13, 0.17, 11, k.mat("tan_stone", (0.66, 0.58, 0.48), 0.85), front_gap=0.5)
	for i in range(5):
		k.box("plank", (1.25, 0.19, 0.09), (0, -2.05 + i * 0.22, 0.19), deck, bevel=0.015)
	k.box("step", (0.9, 0.2, 0.06), (0, -0.98, 0.14), deck)
	for sx in (-1, 1):
		# The deck reaches past the bed, so bearers carry it. They stop short of its edge, hidden from the game camera.
		k.box("bearer", (0.1, 0.86, 0.16), (sx * 0.45, -1.55, 0.08), deck, bevel=0)
		k.beam("rail_post", (sx * 0.45, -1.15, 0.15), (sx * 0.45, -1.15, 0.72), 0.045, steel)
		k.beam("rail", (sx * 0.45, -1.15, 0.72), (sx * 0.45, -0.82, 0.45), 0.045, steel)
	k.cyl("light_post", 0.06, 1.1, (1.35, -1.35, 0.55), dark)
	k.box("lantern", (0.24, 0.24, 0.2), (1.35, -1.35, 1.18), k.finish("spring_hull", IVORY), bevel=0.05)
	k.box("lantern_glow", (0.16, 0.26, 0.09), (1.35, -1.35, 1.17), k.mat("emit_lantern", (1.0, 0.72, 0.3), 0.4, emit=3.0))
	_join(k, "hot_spring")
	k.empty("lamp_lantern", (1.35, -1.55, 1.17))
	k.empty("emit_steam", (0, 0, 0.16))


def _bed_small(k, frame, hull, trim):
	k.box("bed_frame", (0.84, 1.68, 0.14), (0, 0, 0.19), frame)
	for x in (-0.32, 0.32):
		for y in (-0.70, 0.70):
			k.box("foot", (0.13, 0.13, 0.16), (x, y, 0.08), frame)
	k.box("headboard", (0.84, 0.12, 0.46), (0, 0.78, 0.37), frame, bevel=0.05)
	k.box("mattress", (0.78, 1.50, 0.20), (0, -0.035, 0.35), hull, bevel=0.05)
	k.box("pillow", (0.57, 0.32, 0.14), (0, 0.49, 0.49), hull, bevel=0.05)
	k.box("quilt", (0.81, 0.91, 0.19), (0, -0.27, 0.385), trim, bevel=0.04)
	k.box("fold", (0.82, 0.12, 0.20), (0, 0.19, 0.40), hull)


def _table(k, frame, hull, trim):
	k.box("pedestal", (0.54, 0.48, 0.08), (0, 0, 0.04), frame)
	k.box("collar", (0.37, 0.31, 0.12), (0, 0, 0.13), trim)
	k.box("stem", (0.30, 0.25, 0.42), (0, 0, 0.38), frame)
	k.box("apron", (0.88, 0.66, 0.09), (0, 0, 0.58), frame)
	k.box("edge", (1.00, 0.78, 0.08), (0, 0, 0.65), trim)
	k.box("top", (1.02, 0.80, 0.12), (0, 0, 0.74), hull, bevel=0.04)


def _shelf(k, frame, hull, trim):
	for x in (-0.51, 0.51):
		for y in (-0.18, 0.18):
			k.box("upright", (0.09, 0.09, 1.29), (x, y, 0.645), frame)
		for z in (0.38, 0.85):
			k.box("brace", (0.07, 0.36, 0.08), (x, 0, z), trim)
	for z in (0.08, 0.46, 0.84, 1.22):
		k.box("board", (1.02, 0.41, 0.07), (0, 0, z), hull)
	for x, z, finish in ((-0.23, 0.25, trim), (0.22, 0.25, hull), (0.22, 0.63, hull)):
		k.box("bin", (0.41, 0.36, 0.28), (x, 0, z), finish)
		k.box("pull", (0.14, 0.04, 0.05), (x, -0.185, z + 0.05), frame)
	for i, height in enumerate((0.26, 0.29, 0.27, 0.24)):
		k.box("book", (0.08, 0.23, height), (-0.39 + i * 0.09, -0.05, 0.875 + height / 2), trim)


def _bench(k, frame, hull, trim):
	for x in (-0.63, 0.63):
		for y in (-0.245, 0.245):
			k.box("leg", (0.10, 0.10, 0.60), (x, y, 0.30), frame)
		k.box("arm", (0.12, 0.59, 0.09), (x, 0, 0.63), hull)
		k.box("support", (0.10, 0.10, 0.52), (x, 0.245, 0.77), frame)
		k.box("rail", (0.14, 0.56, 0.09), (x, 0, 0.35), frame)
	for y in (-0.17, 0.10):
		k.box("seat", (1.18, 0.25, 0.10), (0, y, 0.44), trim)
	for z in (0.70, 0.92):
		k.box("back", (1.18, 0.12, 0.20), (0, 0.23, z), trim)


def _planter(k, frame, hull, trim):
	k.box("trough", (1.18, 0.60, 0.13), (0, 0, 0.065), frame)
	k.box("band", (1.24, 0.66, 0.09), (0, 0, 0.16), trim)
	k.box("pot", (1.26, 0.68, 0.29), (0, 0, 0.335), hull, bevel=0.04)
	k.box("soil", (1.13, 0.55, 0.06), (0, 0, 0.47), frame)
	leaf = k.mat("leaf", (0.36, 0.59, 0.16))
	bud = k.mat("bud", (0.97, 0.91, 0.68))
	for x, y, height in ((-0.39, 0.03, 0.31), (0, -0.04, 0.44), (0.39, 0.03, 0.29)):
		for i in range(6):
			angle = i * math.tau / 6
			dx, dy = math.cos(angle), math.sin(angle)
			k.cyl("leaf", 0.105, height, (x + dx * 0.10, y + dy * 0.10, 0.56 + height * 0.17),
				leaf, rot=(0, 0.84, angle), seg=5, r2=0, bevel=0)
		k.cyl("stem", 0.025, height, (x, y, 0.48 + height / 2), leaf, seg=6, bevel=0)
		for i in range(5):
			angle = i * math.tau / 5
			k.sphere("petal", 0.052, (x + 0.058 * math.cos(angle), y + 0.058 * math.sin(angle), 0.48 + height), bud, seg=6)
		k.sphere("heart", 0.05, (x, y, 0.51 + height), trim, seg=6)


def _lamp_post(k, frame, hull, trim):
	k.box("footing", (0.54, 0.54, 0.10), (0, 0, 0.05), frame)
	k.box("socket", (0.42, 0.42, 0.18), (0, 0, 0.18), hull)
	k.cyl("collar", 0.14, 0.12, (0, 0, 0.31), trim, seg=12)
	k.cyl("post", 0.08, 0.94, (0, 0, 0.81), frame, seg=12)
	k.cyl("rim", 0.22, 0.09, (0, 0, 1.28), frame, seg=12)
	light = k.mat("emit_lantern", (1.0, 0.78, 0.42), emit=0.65)
	centre = (0, 0, 1.50)
	k.cyl("lantern", 0.19, 0.38, centre, light, seg=12)
	for x in (-0.13, 0.13):
		for y in (-0.13, 0.13):
			k.box("guard", (0.04, 0.04, 0.39), (x, y, centre[2]), frame, bevel=0.005)
	k.cyl("cap", 0.26, 0.11, (0, 0, 1.72), frame, r2=0.19, seg=12)
	k.empty("lamp_lantern", centre)


PROPS = {"bed_small": _bed_small, "table": _table, "shelf": _shelf,
	"bench": _bench, "planter": _planter, "lamp_post": _lamp_post}


def _prop(k, name):
	accent = "paint_accent" if name in ("bench", "planter", "lamp_post") else "accent"
	PROPS[name](k, k.finish("frame", CHARCOAL), k.finish("shell", IVORY), k.finish(accent, ORANGE))
	_batch(k, *(part for part in k.objs if part.type == "MESH"))
	mesh = k.objs[0]
	mesh.name = name + "_body"
	# Bake the first part's offset so the joined mesh also snaps directly to a ground slot.
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def _observatory(k):
	import observatory_model  # it imports the finishes from this module
	observatory_model.build(k)


BUILDERS = {"crate": _crate, "smelter": _smelter, "drill": _drill, "drone_hub": _drone_hub, "solar": _solar,
	"battery": _battery, "refinery": _refinery, "fabricator": _fabricator,
	"crash_pod": _crash_pod, "drone": _drone,
	"kitchen": _kitchen,
	"vein_extractor": _vein_extractor, "grow_dome": _grow_dome,
	"shore_pump": _shore_pump, "silo": _silo, "burner_gen": _burner_gen,
	"habitat_cottage": _home, "habitat_lodge": lambda k: _home(k, lodge=True),
	"habitat": _habitat, "signal_spire": _signal_spire, "bulletin_board": _bulletin_board,
	"wind_turbine": _wind_turbine, "beacon": _beacon,
	"power_pole": _power_pole, "power_cable": _power_cable, "power_unlinked": _power_unlinked,
	"power_junction": _power_junction, "power_run": _power_run,
	"geothermal_tap": _geothermal_tap, "hot_spring": _hot_spring, "observatory": _observatory}


def build(name):
	k = Kit()
	if name in PROPS:
		_prop(k, name)
	else:
		BUILDERS[name](k)
	return k.objs


def export(name, path, export_fn):
	objs = build(name)
	export_fn(objs, path)
