"""Luminant Hart, #456. 1.47 x 2.94 m stance, 5 m to the crown, front -Y."""
from math import cos, sin, tau, pi

import bmesh
import bpy
from mathutils import Vector

from building_models import Kit
from hart_motion import SIDES, armature, joints, leg, neck, animate

# Wildlife palette. Vertex gradients share one coat surface, leaving light channels separate.
INK = "15182b"
NAVY = "243056"
BLUE = "425784"
PETROL = "38778b"
MIST = "829ec2"
SILVER = "bbcfea"
PEARL = "e3ecff"
WHITE = "ffffff"
COAT, GLASS, STRIPE, EYE, CRYSTAL, VIOLET = range(6)
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def blend(parent, child, weight):
	return {parent: 1 - weight, child: weight}


class Skin:
	"""Closed elliptical lofts. Adjacent rings can share a joint or blend across a bend."""

	def __init__(self):
		self.vertices = []
		self.colors = []
		self.weights = []
		self.faces = []
		self.surfaces = []
		self.origin = Vector()
		self.bone = "body"

	def loft(self, rings, axes=(X, Y), count=12, material=COAT):
		first = len(self.vertices)
		previous = None
		for index, ring in enumerate(rings):
			point, width, depth, color, *binding = ring
			u, v = axes if axes else self._frame(rings, index, previous)
			previous = u
			for i in range(count):
				angle = tau*i/count
				self.vertices.append(self.origin + Vector(point) + u*(width*cos(angle)) + v*(depth*sin(angle)))
				self.colors.append(color if isinstance(color, str) else color(angle))
				self.weights.append(binding[0] if binding else self.bone)
			if index:
				start = first + index*count
				for i in range(count):
					a, b = start + i, start + (i+1) % count
					self.faces.append((a-count, b-count, b, a))
					self.surfaces.append(material)
		last = len(self.vertices)
		self.faces.extend((tuple(range(first, first+count)), tuple(range(last-count, last))))
		self.surfaces.extend((material, material))

	@staticmethod
	def _frame(rings, index, previous):
		# Transport a section across a curved tine, keeping its facets aligned.
		before = Vector(rings[max(0, index-1)][0])
		after = Vector(rings[min(len(rings)-1, index+1)][0])
		axis = (after - before).normalized()
		if previous is None:
			u = axis.cross(Y if abs(axis.y) < 0.94 else X).normalized()
		else:
			u = (previous - axis*previous.dot(axis)).normalized()
		return u, axis.cross(u)

	def oval(self, center, size, color, material=COAT, axes=(X, Y, Z), count=12):
		u, v, w = axes
		a, b, c = size
		rings = []
		for step in range(-3, 4):
			angle = step * pi / 6.5
			rings.append((Vector(center) + w*(c*sin(angle)), a*cos(angle), b*cos(angle), color))
		self.loft(rings, (u, v), count, material)

	def lock(self, start, end, width, colors, axes=(X, Y), curl=(0, 0, 0)):
		"""Overlapping, recurved guard hairs with a broad root and a fine swept tip."""
		rings = []
		for t, scale, color in zip((0, 0.34, 0.62, 0.83, 1), (0.36, 1, 0.81, 0.39, 0.025), colors):
			p = Vector(start).lerp(Vector(end), t) + Vector(curl)*sin(pi*t)
			# Shade the edges where neighbouring locks overlap, keeping a lighter central ridge.
			def shade(angle, rgb=bytes.fromhex(color)):
				value = 1 - 0.35*cos(angle)**2
				return bytes(round(channel*value) for channel in rgb).hex()
			rings.append((p, width*scale, width*scale*0.61, shade))
		self.loft(rings, axes, 8)

	def vein(self, points, width, dotted=False):
		rings = []
		for i, (p, bone) in enumerate(points):
			radius = width * (0.12 + 0.88*sin(pi*i/(len(points)-1))**0.6)
			if dotted:
				if i % 2:
					self.loft([(p + Z*(radius*h), radius*r, radius*r, WHITE, bone)
						for h, r in [(-1, 0.15), (0, 1), (1, 0.15)]], count=5, material=STRIPE)
			else:
				rings.append((p, radius, radius, WHITE, bone))
		if rings:
			self.loft(rings, None, 6, STRIPE)

	def bind(self, rig, kit):
		mesh = bpy.data.meshes.new("hart_coat")
		mesh.from_pydata(self.vertices, [], self.faces)
		for material in [
			kit.mat("midnight_fur", (1, 1, 1), 0.62),
			kit.mat("obsidian", (1, 1, 1), 0.24),
			kit.mat("emit_tracery", (0.02, 0.86, 0.94), 0.32, emit=0.76),
			kit.mat("emit_iris", (0.05, 0.77, 0.86), 0.22, emit=0.5),
			kit.mat("emit_crystal", (0.035, 0.78, 0.89), 0.19, emit=0.42, alpha=0.9),
			kit.mat("emit_amethyst", (0.61, 0.34, 1), 0.21, emit=0.72, alpha=0.93),
		]:
			mesh.materials.append(material)
		for face, material in zip(mesh.polygons, self.surfaces):
			face.material_index = material
			face.use_smooth = material not in (CRYSTAL, VIOLET)
		colors = mesh.color_attributes.new(name="coat", type="BYTE_COLOR", domain="POINT")
		for vertex, color in zip(colors.data, self.colors):
			vertex.color_srgb = tuple(channel / 255 for channel in bytes.fromhex(color)) + (1,)
		obj = bpy.data.objects.new("hart", mesh)
		bpy.context.scene.collection.objects.link(obj)
		groups = {name: obj.vertex_groups.new(name="anim_" + name) for name, _, _ in joints()}
		for i, weights in enumerate(self.weights):
			if isinstance(weights, str):
				weights = {weights: 1}
			for name, weight in weights.items():
				if weight > 0:
					groups[name].add([i], weight, "REPLACE")
		# Mirroring left/right lofts reverses winding. Orient each closed shell outwards.
		bm = bmesh.new()
		bm.from_mesh(mesh)
		bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
		bm.to_mesh(mesh)
		bm.free()
		mesh.color_attributes.active_color_index = 0
		mesh.color_attributes.render_color_index = 0
		obj.parent = rig
		obj.modifiers.new("hart", "ARMATURE").object = rig


RUFF = (BLUE, MIST, SILVER, PEARL, MIST)
MANE = (NAVY, BLUE, BLUE, PETROL, MIST)
TUFT = (INK, NAVY, NAVY, BLUE, PETROL)


def _body(skin):
	# Deep brisket, tucked abdomen, raised croup. The flank lights follow these same stations.
	stations = [
		(-1.51, 2.23, 0.09, 0.15), (-1.39, 2.23, 0.4, 0.55), (-1.14, 2.23, 0.59, 0.76),
		(-0.88, 2.22, 0.66, 0.79), (-0.58, 2.19, 0.6, 0.71), (-0.33, 2.15, 0.53, 0.61),
		(-0.1, 2.15, 0.48, 0.54), (0.12, 2.18, 0.45, 0.49), (0.32, 2.22, 0.44, 0.46),
		(0.53, 2.25, 0.49, 0.49), (0.76, 2.25, 0.56, 0.55), (0.98, 2.25, 0.59, 0.56),
		(1.19, 2.23, 0.55, 0.52), (1.38, 2.22, 0.41, 0.41), (1.5, 2.24, 0.15, 0.2)]
	def coat(angle):
		return MIST if sin(angle) < -0.8 else (BLUE if sin(angle) > 0.85 else NAVY)
	skin.loft([((0, y, z), w, h, coat) for y, z, w, h in stations], (X, Z), 24)
	for side in SIDES.values():
		for offset in (0, -0.23, 0.23):
			points = []
			for i, (y, z, w, h) in enumerate(stations[3:]):
				angle = 0.45 - 0.3*sin(0.65*i) + offset
				p = Vector((side*(w+0.013)*cos(angle), y, z+(h+0.013)*sin(angle)))
				points.append((p, "body"))
			skin.vein(points, 0.017 if offset else 0.037, bool(offset))
		for i in range(5):
			y = -0.55 + i*0.39
			z = 2.65 + 0.1*cos(4*y)
			skin.lock((side*0.08, y, z-0.09), (side*0.12, y+0.62, z+0.09), 0.17, MANE, (X, Z), (0, 0, 0.05))
		for i in range(3):
			x = side*(0.11 + 0.17*i)
			skin.lock((x, -1.32, 2.55), (x*0.52, -1.35 + i*0.08, 1.37 + i*0.14),
				0.23, (MIST, SILVER, MIST, BLUE, PETROL), curl=(side*0.1, -0.19, 0))
			skin.lock((x, -1.35, 2.77), (x*0.63, -1.63 + i*0.08, 1.77 + i*0.14),
				0.21, RUFF, curl=(side*0.13, -0.16, 0))
			skin.lock((x, -1.24, 2.91), (x*0.58, -1.62 + i*0.05, 2.17 + i*0.12),
				0.195, RUFF, curl=(side*0.15, -0.136, 0))
			skin.lock((side*0.43, -1.02+i*0.15, 2.66), (side*0.64, -0.5+i*0.175, 1.83+i*0.13),
				0.185, MANE, (Y, X), (side*0.119, -0.087, 0))
	skin.bone = "tail"
	for i in range(-2, 3):
		skin.lock((i*0.07, 1.25, 2.43), (i*0.065, 2.03-abs(i)*0.08, 2.66-abs(i)*0.16),
			0.175, (NAVY, BLUE, MIST, SILVER, PEARL), (X, Z), (0, 0, -0.08))


def _limb(skin, suffix, side, pair):
	front = pair == "front"
	hip, knee, hock, foot = leg(side, front)
	upper, middle, lower, hoof = [f"{part}_{pair}_{suffix}" for part in ("upper", "middle", "lower", "hoof")]
	# Smooth weights are shared by the coat and the luminous seam crossing each joint.
	profile = [
		(hip+Z*0.31, 0.11, 0.16, BLUE, "body"), (hip+Z*0.15, 0.27, 0.37, NAVY, blend("body", upper, 0.6)),
		(hip, 0.309, 0.44, BLUE, upper), (hip.lerp(knee, 0.36), 0.29, 0.39, NAVY, upper),
		(hip.lerp(knee, 0.68), 0.224, 0.29, NAVY, upper), (knee, 0.16, 0.207, NAVY, blend(upper, middle, 0.5)),
		(knee.lerp(hock, 0.3), 0.151, 0.174, NAVY, middle), (knee.lerp(hock, 0.7), 0.104, 0.123, BLUE, middle),
		(hock, 0.125, 0.15, NAVY, blend(middle, lower, 0.5)), (hock.lerp(foot, 0.25), 0.09, 0.11, NAVY, lower),
		(hock.lerp(foot, 0.5), 0.078, 0.09, BLUE, lower), (hock.lerp(foot, 0.76), 0.095, 0.1, MIST, lower),
		(foot, 0.13, 0.14, SILVER, hoof), (foot-Z*0.06, 0.1, 0.1, MIST, hoof)]
	skin.loft(profile, count=16)
	for offset in (0, 0.38, -0.38):
		points = []
		for i, (p, w, d, _, joint) in enumerate(profile[1:12]):
			angle = offset + (0.77 if front else -0.64)*cos(0.85*i) - 0.23
			points.append((p + X*(side*(w+0.008)*cos(angle)) + Y*((d+0.008)*sin(angle)), joint))
		skin.vein(points, 0.016 if offset else 0.023, bool(offset))
	skin.bone = lower
	for i in range(7):
		out = Vector((cos(tau*i/7), sin(tau*i/7), 0))
		skin.lock(foot.lerp(hock, 0.43) + out*0.045, foot + out*0.163 - Z*0.086,
			0.096, (BLUE, MIST, SILVER, PEARL, MIST), curl=out*0.03)
	skin.bone = hoof
	for sign in SIDES.values():
		skin.loft([(foot+Vector((sign*x, y, z)), w, d, color) for x, y, z, w, d, color in [
			(0.081, -0.067, -0.22, 0.076, 0.187, INK), (0.081, -0.067, -0.195, 0.078, 0.188, INK),
			(0.07, -0.047, -0.067, 0.063, 0.15, "39384b"), (0.052, 0, 0.03, 0.037, 0.084, INK)]],
			material=GLASS)


def _throat(skin, suffix, side):
	base, bend, poll = neck(side)
	root, upper, head = "neck_"+suffix, "nape_"+suffix, "head_"+suffix
	profile = []
	for i in range(17):
		t = i/16
		p = base.lerp(bend, 2*t) if t <= 0.5 else bend.lerp(poll, 2*t-1)
		p += Y*(0.112*sin(pi*t) - 0.075*sin(tau*t))
		w = 0.404 - 0.195*t + 0.026*cos(tau*t)
		weight = blend(root, upper, max(0, min(1, (t-0.32)/0.36)))
		profile.append((p, w, w*1.14, lambda a: MIST if sin(a) < -0.73 else NAVY, weight))
	skin.loft(profile, count=20)
	for sign in SIDES.values():
		for offset in (0, 0.31, -0.31):
			points = []
			for i, (p, w, d, _, weight) in enumerate(profile[1:]):
				angle = -0.22 + 0.37*sin(0.48*i) + offset
				points.append((p + Vector((sign*(w+0.01)*cos(angle), (d+0.01)*sin(angle), 0)), weight))
			skin.vein(points, 0.012 if offset else 0.026, bool(offset))
	for i in (4, 8, 12, 15):
		p, w, d, _, skin.bone = profile[i]
		for sign in (-1, 0, 1):
			x = sign*w*0.45
			skin.lock(p+Vector((x, -d*0.66, 0.1)), p+Vector((x*1.52-side*0.27, -d*1.41, -0.72+0.13*abs(sign))),
				w*0.56, RUFF, curl=(side*0.09, -0.173, 0))
			skin.lock(p+Vector((x, d*0.59, 0.045)), p+Vector((x*1.45-side*0.08, d+0.22, -0.44)),
				w*0.49, MANE if sign == 0 else TUFT, curl=(0, 0.053, 0))
	skin.origin = poll
	skin.bone = head


def _face(skin, suffix):
	def mask(angle):
		return SILVER if sin(angle) < -0.5 else (BLUE if sin(angle) > 0 else MIST)
	skin.loft([((0, y, z), w, h, color) for y, z, w, h, color in [
		(0.24, 0, 0.083, 0.116, NAVY), (0.13, 0, 0.226, 0.25, NAVY),
		(-0.02, 0, 0.273, 0.274, mask), (-0.17, -0.01, 0.257, 0.25, mask),
		(-0.29, -0.045, 0.217, 0.202, mask), (-0.38, -0.093, 0.166, 0.153, MIST),
		(-0.54, -0.135, 0.133, 0.12, SILVER), (-0.64, -0.147, 0.12, 0.107, PEARL),
		(-0.696, -0.142, 0.079, 0.085, SILVER)]], (X, Z), 20)
	skin.oval((0, -0.663, -0.108), (0.111, 0.081, 0.073), "292536", GLASS)
	skin.oval((0, -0.585, -0.209), (0.111, 0.124, 0.065), PEARL)
	for ear, sign in SIDES.items():
		skin.bone = "head_" + suffix
		skin.oval((sign*0.058, -0.727, -0.099), (0.028, 0.017, 0.019), INK)
		skin.loft([((sign*x, y, z), r, r, NAVY) for x, y, z, r in [
			(0, -0.716, -0.185, 0.009), (0.093, -0.688, -0.185, 0.009),
			(0.124, -0.608, -0.18, 0.008), (0.137, -0.541, -0.183, 0.002)]], (X, Z), 6)
		# Tilt the eyes toward the muzzle so both irises read in the front elevation.
		normal = Vector((sign*0.8, -0.6, 0))
		tangent = Vector((sign*0.6, 0.8, 0))
		axes = (tangent, normal, Z)
		center = Vector((sign*0.199, -0.254, 0.016))
		skin.oval(center-normal*0.028, (0.145, 0.076, 0.106), BLUE, COAT, axes)
		skin.oval(center, (0.112, 0.054, 0.072), INK, GLASS, axes)
		skin.oval(center+normal*0.036, (0.064, 0.025, 0.054), WHITE, EYE, axes)
		skin.oval(center+normal*0.052+Z*0.013, (0.044, 0.017, 0.042), INK, GLASS, axes)
		skin.oval(center+normal*0.066+Z*0.029-tangent*0.021, (0.016, 0.008, 0.015), WHITE, COAT, axes, 8)
		skin.lock((sign*0.126, -0.311, 0.095), (sign*0.322, 0.072, 0.047),
			0.069, (MIST, MIST, BLUE, NAVY, PETROL), (X, Z), (sign*0.053, 0, 0.058))
		skin.lock((sign*0.117, -0.33, -0.119), (sign*0.249, 0.072, -0.263),
			0.091, RUFF, (X, Z), (sign*0.076, 0, 0.053))
		skin.vein([(Vector((sign*x, y, z)), skin.bone) for x, y, z in [
			(0.155, -0.408, -0.091), (0.204, -0.315, -0.093), (0.246, -0.21, -0.119),
			(0.271, -0.119, -0.094), (0.277, -0.02, -0.081), (0.249, 0.089, -0.13)]], 0.012)
		skin.bone = f"ear_{suffix}_{ear}"
		for inset in (False, True):
			colors = (INK, "9e7181", "ebb5ac", "bf8797", INK) if inset else (NAVY, BLUE, NAVY, BLUE, INK)
			rings = []
			for (x, y, z, h), color in zip([(0.156, 0.05, 0.07, 0.047), (0.313, 0.082, 0.092, 0.096),
					(0.455, 0.124, 0.154, 0.12), (0.576, 0.157, 0.215, 0.082), (0.682, 0.204, 0.294, 0.008)], colors):
				rings.append(((sign*x, y - (h*0.44 if inset else 0), z), h*(0.17 if inset else 0.52),
					h*(0.77 if inset else 1), color))
			skin.loft(rings, (Y, Z))
	skin.bone = "head_" + suffix
	for i in range(-2, 3):
		skin.lock((i*0.071, -0.2, 0.15), (i*0.115, 0.14, 0.355-abs(i)*0.064), 0.079, MANE, (X, Z))


def _crown(skin, side):
	# A swept beam forks twice at the palm. Inboard tines arc back into the open
	# space above their own poll so the two crowns can turn past one another.
	for sign in SIDES.values():
		outside = side == sign
		def branch(points, radius):
			rings = []
			for i, (x, y, z) in enumerate(points):
				t = i/(len(points)-1)
				p = (sign*x, y, z) if outside else (sign*(0.14+0.45*(x-0.14)), y+0.13*x, 0.18+0.8*(z-0.18))
				r = radius*(1-0.53*t)
				rings.append((p, r, r, WHITE if i else "55a4c1"))
			rings[-1] = (rings[-1][0], 0.004, 0.004, WHITE)
			skin.loft(rings[-2:], None, 6, VIOLET)
			skin.loft(rings[:-1], None, 6, CRYSTAL)
		branch([(0.135, 0, 0.174), (0.21, 0.045, 0.36), (0.38, 0.117, 0.48),
			(0.6, 0.185, 0.5), (0.81, 0.26, 0.54), (0.99, 0.344, 0.69),
			(1.075, 0.415, 0.853), (1.061, 0.455, 0.985), (0.984, 0.488, 1.095)], 0.083)
		branch([(0.33, 0.101, 0.433), (0.342, 0.037, 0.594), (0.316, 0.005, 0.72), (0.251, 0.02, 0.82)], 0.051)
		branch([(0.557, 0.17, 0.5), (0.68, 0.127, 0.618), (0.718, 0.108, 0.752), (0.701, 0.106, 0.867)], 0.053)
		branch([(0.805, 0.26, 0.54), (0.988, 0.22, 0.585), (1.171, 0.262, 0.638),
			(1.3, 0.32, 0.749), (1.37, 0.364, 0.903)], 0.059)
		branch([(0.971, 0.329, 0.669), (0.923, 0.261, 0.789), (0.862, 0.223, 0.89), (0.761, 0.18, 0.982)], 0.048)
		if outside:
			branch([(0.5, 0.152, 0.495), (0.679, 0.15, 0.391), (0.84, 0.158, 0.385), (0.95, 0.184, 0.466)], 0.042)


def export(path):
	kit = Kit()
	rig = armature()
	skin = Skin()
	_body(skin)
	for suffix, side in SIDES.items():
		skin.origin = Vector()
		for pair in ("front", "rear"):
			_limb(skin, suffix, side, pair)
		_throat(skin, suffix, side)
		_face(skin, suffix)
		_crown(skin, side)
	skin.bind(rig, kit)
	animate(rig)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
		export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
		export_frame_range=False, export_def_bones=False, export_vertex_color="ACTIVE")
