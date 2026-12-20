"""Continuous, joint-weighted forms for the frontier workers. Measurements are metres."""
from math import cos, exp, sin, tau

import bpy
from mathutils import Vector

from colonist_motion import ANKLE, ARM, HIP_OFFSET, LEG, SHOULDER

RING = 32
TROUSER_VOXEL = .009
INSEAM_CLEARANCE = 2*TROUSER_VOXEL
RISE_BOTTOM = -.24
TROUSER_TRIANGLES = 8200
SHOULDER_VOXEL = .0075
TORSO_TRIANGLES = 7200


def surface(name, parent, material, vertices, faces):
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata(vertices, [], faces)
	mesh.materials.append(material)
	for face in mesh.polygons:
		face.use_smooth = True
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	obj.parent = parent
	return obj


def profile(name, parent, material, rows, *, bend=None, sculpt=None, count=RING):
	"""Loft bottom-up sections (height, half width, half depth, depth offset, optional lateral offset)."""
	vertices, faces = [], []
	for z, width, depth, offset, *lateral in rows:
		start = len(vertices)
		for i in range(count):
			angle = tau*i/count
			x, y = width*sin(angle), -depth*cos(angle)
			if sculpt:
				x, y, height = sculpt(x, y, z, angle)
			else:
				height = z
			vertices.append((x+(lateral[0] if lateral else 0), offset+y, height))
			if start:
				a, b = start+i, start+(i+1)%count
				faces.append((a-count, b-count, b, a))
	faces.extend([tuple(reversed(range(count))), tuple(range(start, start+count))])
	obj = surface(name, parent, material, vertices, faces)
	if bend:
		child, joint, radius = bend
		upper = obj.vertex_groups.new(name=parent["joint"])
		lower = obj.vertex_groups.new(name=child["joint"])
		for i, row in enumerate(rows):
			# Smoothstep across the bend keeps the skin attached at full pick swing.
			w = _falloff(joint-row[0], radius)
			ring = range(i*count, (i+1)*count)
			upper.add(ring, 1-w, "REPLACE")
			lower.add(ring, w, "REPLACE")
	return obj


def strand(parent, name, mat, points, depth=1, count=10):
	"""Taper a curved section in 3D without flipping its cross section around bends."""
	vertices, faces = [], []
	path = [Vector(p[:3]) for p in points]
	across = Vector((0, 1, 0))
	for i, centre in enumerate(path):
		axis = (path[min(i+1, len(path)-1)]-path[max(i-1, 0)]).normalized()
		if abs(axis.dot(across)) > .99:
			across = axis.orthogonal()
		across = (across-axis*across.dot(axis)).normalized()
		up = axis.cross(across)
		for j in range(count):
			a = tau*j/count
			vertices.append(centre+points[i][3]*(across*(depth*cos(a))+up*sin(a)))
			if i:
				u, v = i*count+j, i*count+(j+1)%count
				faces.append((u-count, v-count, v, u))
	faces.extend([tuple(reversed(range(count))), tuple(range(len(vertices)-count, len(vertices)))])
	return surface(name, parent, mat, vertices, faces)


def _belly(z, centre, length):
	"""Smooth muscle volume tapering towards the tendons."""
	return exp(-((z-centre)/length)**2)


def _folds(x, y, z, angle):
	# A broad quadriceps sweep transitions to the patella and paired calf heads.
	front = max(0, cos(angle))
	back = max(0, -cos(angle))
	thigh = _belly(z, -.217, .132)
	calf = _belly(z, -.563, .096)
	y -= .019*thigh*front**3
	y += (.011*thigh+.018*calf)*back**2
	x *= 1+.038*thigh+.049*calf
	ripple = sin(7*angle+z*9)+.45*sin(13*angle-z*6)
	crease = sin(69*z+3*sin(angle)) * _belly(z, -LEG, .17)
	scale = 1+.018*ripple+.037*crease
	return x*scale, y*scale, z+.006*ripple


def seat(pelvis, cloth, width, depth):
	"""One trouser surface spanning the upper hip, paired glutes and lower fold."""
	def contour(x, y, z, angle):
		back = max(0, -cos(angle))
		# The medius sits above and lateral to the main gluteal mass.
		upper = _belly(z, -.014, .069)*_belly(abs(x), .69*width, .29*width)
		lower = _belly(z, -.094, .087)*_belly(abs(x), .46*width, .41*width)
		y += depth*back*(.24*upper+.58*lower)
		y -= .023*max(0,cos(angle))*_belly(z,-.021,.096)
		x *= 1+.042*upper
		return x, y, z

	rows = [(-.204,.56,.58),(-.19,.76,.76),(-.164,.91,.92),(-.131,.976,.99),
		(-.103,.995,1),(-.08,1,1),(-.055,1,.985),(-.027,.985,.975),
		(-.004,.964,.95),(.018,.919,.921),(.04,.863,.854),(.067,.784,.77)]
	profile("seat", pelvis, cloth, [(z,w*width,d*depth,.019) for z,w,d in rows],
		sculpt=contour, count=64)


def _arm_contour(x, y, z, angle):
	# The deltoid rounds over the arm and narrows at its insertion.
	cap = _belly(z, -.035, .066)
	forearm = _belly(z, -.453, .078)
	return x*(1+.052*cap+.048*forearm), y*(1+.053*cap+.066*forearm), z


def arm(parts, suffix, side, skin, width, inset):
	upper, forearm, hand = [parts[key+suffix] for key in ("arm_", "sleeve_", "glove_")]
	# Offset the relaxed deltoid inwards while preserving the original wrist and grip.
	rows = [
		(-2*ARM-.028, .028, .037, 0), (-2*ARM, .036, .044, 0), (-.64, .036, .045, 0), (-.57, .041, .052, -.004),
		(-.49, .053, .063, -.004), (-.43, .057, .065, .002), (-.39, .052, .058, .006),
		(-ARM, .048, .052, .008), (-.31, .05, .054, .004), (-.25, .055, .061, 0),
		(-.18, .059, .065, 0), (-.11, .063, .068, 0), (-.063, .072, .077, 0),
		(-.021, .076, .082, 0), (.019, .07, .078, 0), (.043, .055, .064, 0),
		(.054, .031, .046, 0), (.056, .007, .019, 0)]
	profile("arm", upper, skin, [
		(z, w*width, d*width, y, -side*inset*max(0, 1+z/(2*ARM))**2)
		for z, w, d, y in rows], bend=(forearm, -ARM, .115), sculpt=_arm_contour)
	profile("palm", hand, skin, [
		(z*width, w*width, d*width, 0) for z, w, d in [
			(-.08, .016, .037), (-.063, .026, .05), (-.026, .032, .05),
			(.002, .037, .045), (.019, .029, .036)]], count=16)
	hand.rotation_euler.z = side*.64
	for finger, length in enumerate((.061, .07, .065, .049)):
		y = (finger-1.5)*.025
		strand(hand, "finger", skin, [(side*x*width, y*width, z*width, r*width) for x, z, r in [
			(0, -.057, .014), (.002, -.082, .013), (-.004, -.067-length*.59, .0115),
			(-.018, -.066-length, .009), (-.022, -.07-length, .004)]], count=8)
	strand(hand, "thumb", skin, [(-side*x*width, y*width, z*width, r*width)
		for x, y, z, r in [(.008, -.022, -.007, .024), (.023, -.042, -.034, .019),
		(.03, -.055, -.063, .014), (.033, -.054, -.078, .008)]])


def trousers(thigh, mat, width, calf, cuff):
	rows = [
		(cuff, .77*calf, .84*calf, 0), (cuff+.028, calf, calf, .005),
		(cuff+.048, .91*calf, .94*calf, .008), (-.566, calf, 1.07*calf, .018),
		(-.506, .95*calf, calf, .012), (-.471, .91*calf, .99*calf, 0),
		(-.446, .84*calf, .96*calf, -.007), (-LEG, .89*calf, calf, -.011),
		(-.39, .91*calf, .99*calf, -.007), (-.368, .92*calf, 1.04*calf, 0),
		(-.337, .97*calf, 1.05*calf, .003), (-.275, .87*width, .96*width, .004),
		(-.23, .932*width, .999*width, .005), (-.19, .97*width, 1.08*width, .007), (-.102, width, 1.1*width, .013),
		(-.055, .985*width, 1.09*width, .016), (.012, .81*width, .89*width, .01)]
	# Preserve two empty voxels per side below the rise, even on the widest calf.
	side = 1 if thigh.location.x > 0 else -1
	def inseam(x, y, z, angle):
		x, y, z = _folds(x, y, z, angle)
		inside = -side*x
		if inside > 0:
			limit = HIP_OFFSET-INSEAM_CLEARANCE
			# Ease the inner contour towards the seam without flattening the outer muscle.
			start = limit*.65
			if inside > start:
				rounded = start+(limit-start)*(1-exp(-(inside-start)/(limit-start)))
				x += side*(inside-rounded)*_falloff(-z-.157, .042)
		return x, y, z
	profile("trousers", thigh, mat, rows, sculpt=inseam)


def boot(foot, leather, sole, trim, width, height):
	# The welt and sole share the same last. Only the bottom ring touches the ground.
	profile("sole", foot, sole, [(z-ANKLE, w*width, d, y) for z, w, d, y in [
		(0, .90, .154, -.055), (.009, .99, .166, -.057),
		(.029, 1, .167, -.057), (.041, .96, .165, -.057)]])
	profile("leather", foot, leather, [
		(-.088, .965*width, .162, -.057), (-.067, .98*width, .162, -.057),
		(-.039, .965*width, .157, -.055), (-.022, .94*width, .142, -.046),
		(-.007, .91*width, .115, -.026), (.019, .855*width, .096, -.011),
		(.042, .82*width, .085, 0), (.064, .86*width, .09, 0),
		(height-.045, .92*width, .094, 0), (height, width, .1, 0)])
	profile("cuff", foot, trim, [(height+z, width*w, .102*w, 0)
		for z, w in [(-.033, .99), (-.028, 1.055), (.002, 1.05), (.007, .98)]])
	for i in range(4):
		z = .012+i*.024
		y = -.105+.004*i
		for side in (-1, 1):
			strand(foot, "lace", sole, [(-.046, y+.014, z, .005),
				(0, y, z+.01*side, .005), (.046, y+.014, z+.02*side, .005)], count=6)

def shade_folds(mesh):
	"""Bake short-range occlusion into paint so seams still read in flat ambient light."""
	from mathutils.bvhtree import BVHTree

	samples = 24
	reach = .105  # only neighbouring surfaces, never a shadow from the other limb
	bias = .0015  # step off the triangle before casting
	points = [v.co.copy() for v in mesh.vertices]
	tree = BVHTree.FromPolygons(points, [p.vertices[:] for p in mesh.polygons])
	paint = mesh.color_attributes["paint"].data
	# A golden-angle spiral avoids bands at the poles of the sampling sphere.
	directions = []
	for i in range(samples):
		z = (2*i+1)/samples-1
		angle = i*tau*.381966
		radius = (1-z*z)**.5
		directions.append(Vector((radius*cos(angle), radius*sin(angle), z)))
	normals = [v.normal.copy() for v in mesh.vertices]
	for index, normal in enumerate(normals):
		origin = points[index]+normal*bias
		occlusion = 0
		for ray in directions:
			cosine = normal.dot(ray)
			if cosine <= 0:
				continue
			distance = tree.ray_cast(origin, ray, reach)[3]
			if distance is not None:
				occlusion += cosine*(1-distance/reach)
		# The cosine-weighted hemisphere integrates to one quarter of a uniform sphere.
		ambient = max(.27, 1-.84*4*occlusion/samples)
		r, g, b, _ = paint[index].color
		paint[index].color = (ambient*r, ambient*g, ambient*b, 1)


def _join_contours(pieces, voxel, budget):
	"""Fuse intersecting sculpt volumes before binding, retaining one continuous surface."""
	bpy.ops.object.select_all(action="DESELECT")
	active = pieces[0]
	material = active.data.materials[0]
	for piece in pieces:
		piece.select_set(True)
	bpy.context.view_layer.objects.active = active
	bpy.ops.object.join()
	active.vertex_groups.clear()
	remesh = active.modifiers.new("continuous surface", "REMESH")
	remesh.mode = "VOXEL"
	remesh.voxel_size = voxel
	bpy.ops.object.modifier_apply(modifier=remesh.name)
	smooth = active.modifiers.new("relax seams", "SMOOTH")
	smooth.factor = .78
	smooth.iterations = 6
	bpy.ops.object.modifier_apply(modifier=smooth.name)
	decimate = active.modifiers.new("game mesh", "DECIMATE")
	decimate.ratio = min(1, budget/max(1, len(active.data.polygons)*2))
	bpy.ops.object.modifier_apply(modifier=decimate.name)
	active.data.materials.clear()
	active.data.materials.append(material)
	for poly in active.data.polygons:
		poly.use_smooth = True
		poly.material_index = 0
	return active


def _falloff(distance, radius):
	t = max(0, min(1, .5+distance/(2*radius)))
	return t*t*(3-2*t)


def _bind(obj, parts, weights):
	groups = {}
	for vertex in obj.data.vertices:
		for key, weight in weights(*vertex.co):
			if weight <= 0:
				continue
			if key not in groups:
				groups[key] = obj.vertex_groups.new(name=parts[key]["joint"])
			groups[key].add([vertex.index], weight, "REPLACE")


def unify(parts, bare_shoulders):
	"""Merge the trouser rise into the thighs and blend each shoulder into the torso."""
	def pieces(pivot, *names):
		return [obj for obj in parts[pivot].children if obj.name.split(".")[0] in names]

	def leg_weights(x, y, z):
		# Fade into the pelvis near the waistband and split the centre seam across both legs.
		flex = _falloff(-z-.094, .117)
		yield "pelvis", 1-flex
		knee = _falloff(-z-LEG, .13)
		left = _falloff(x, .012+.042*(1-flex))
		for suffix, fraction in (("l", left), ("r", 1-left)):
			yield "thigh_"+suffix, flex*fraction*(1-knee)
			yield "shin_"+suffix, flex*fraction*knee

	def shoulder_weights(x, y, z):
		side = "l" if x > 0 else "r"
		lift = _falloff(abs(x)-.202, .088)
		elbow = _falloff(SHOULDER-z-ARM, .115)
		yield "chest", 1-lift
		yield "arm_"+side, lift*(1-elbow)
		yield "sleeve_"+side, lift*elbow

	legs = pieces("pelvis", "seat")
	torso = pieces("chest", "shoulders" if bare_shoulders else "linen")
	for side in ("r", "l"):
		legs.extend(pieces("thigh_"+side, "trousers"))
		torso.extend(pieces("arm_"+side, "arm" if bare_shoulders else "sleeve"))
	pants = _join_contours(legs, TROUSER_VOXEL, TROUSER_TRIANGLES)
	# A bridged inseam would stretch into a web during walk. Check the actual remeshed edges.
	for edge in pants.data.edges:
		a, b = (pants.data.vertices[i].co for i in edge.vertices)
		if max(a.z, b.z) < RISE_BOTTOM and a.x*b.x < 0:
			raise ValueError("Trouser legs joined below the rise")
	_bind(pants, parts, leg_weights)
	shirt = _join_contours(torso, SHOULDER_VOXEL, TORSO_TRIANGLES)
	_bind(shirt, parts, shoulder_weights)
