"""Orc workwear and anatomy, in metres relative to the explorer's joint pivots."""
from math import cos, sin, tau

import bpy

import colonist_sprites as shapes
from colonist_motion import ANKLE, ARM, HELMET, LEG, SHOULDER, SHOULDER_OFFSET, SIDES

RING = 32
# Height, half width, half depth and front/back offset from the pelvis.
WRAP = [
	(.085, .186, .134, 0), (.15, .166, .125, 0), (.22, .176, .14, -.008),
	(.29, .207, .176, -.024), (.34, .215, .181, -.024), (.40, .211, .155, -.014),
]


def _surface(name, parent, material, vertices, faces):
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata(vertices, [], faces)
	mesh.materials.append(material)
	for face in mesh.polygons:
		face.use_smooth = True
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	obj.parent = parent
	return obj


def _profile(name, parent, material, rows):
	"""Loft elliptical sections from bottom to top, capping both ends."""
	vertices = []
	faces = []
	for z, width, depth, offset in rows:
		start = len(vertices)
		for i in range(RING):
			angle = tau*i/RING
			vertices.append((width*sin(angle), offset-depth*cos(angle), z))
			if start:
				a, b = start+i, start+(i+1)%RING
				faces.append((a-RING, b-RING, b, a))
	faces.extend([tuple(reversed(range(RING))), tuple(range(start, start+RING))])
	return _surface(name, parent, material, vertices, faces)


def _batik(chest, ivory, orange):
	"""Map the four-petal kawung repeat to the changing circumference of the wrap."""
	columns, rows = 12, 4
	vertices, faces = [], []

	def point(u, v):
		z = WRAP[0][0] + (WRAP[-1][0]-WRAP[0][0])*v/rows
		angle = tau*u/columns
		for lo, hi in zip(WRAP, WRAP[1:]):
			if z <= hi[0]:
				t = (z-lo[0])/(hi[0]-lo[0])
				w, d, y = [a+(b-a)*t for a, b in zip(lo[1:], hi[1:])]
				# Lift the appliqu? clear of the faceted fabric between ring samples.
				return ((w+.004)*sin(angle), y-(d+.004)*cos(angle), z)

	for row in range(rows):
		for col in range(columns):
			u = col + .5*(row%2)
			if row:
				shapes.sphere("batik_dot", .013, orange, chest, point(u, row), seg=8)
			for side in SIDES.values():
				start = len(vertices)
				for step in range(7):
					t = step/6
					radius = .135*sin(t*tau/2)
					for edge in (-1, 1):
						vertices.append(point(u+side*.5*t+edge*radius, row+t))
					if step:
						i = start+2*step
						faces.append((i-2, i-1, i+1, i))
	_surface("kawung", chest, ivory, vertices, faces)


def _head(head, skin, hair, ivory, orange, suit):
	_profile("face", head, skin, [
		(-.158, .052, .063, -.056), (-.126, .105, .112, -.027),
		(-.067, .139, .144, -.008), (.005, .145, .15, 0),
		(.083, .136, .14, .006), (.143, .095, .102, .01), (.165, .04, .05, 0)])
	shapes.sphere("nose", 1, skin, head, (0, -.15, -.048), (.024, .023, .023), seg=16)
	for side in SIDES.values():
		x = side*.058
		shapes.cyl("ear", .049, .128, skin, head, (side*.159, .003, -.012),
				   (-.32, side*1.04, 0), r2=.004)
		shapes.sphere("cheek", 1, skin, head, (side*.076, -.104, -.056), (.05, .033, .044), seg=16)
		tilt = (0, 0, side*.4)
		shapes.sphere("eye", 1, ivory, head, (x, -.137, -.012), (.033, .013, .021), tilt, seg=16)
		shapes.sphere("iris", 1, hair, head, (x, -.148, -.012), (.018, .009, .021), tilt, seg=16)
		shapes.sphere("catchlight", .005, suit.glint, head, (x-.004, -.156, -.005), seg=8)
		shapes.sphere("brow", 1, hair, head, (x, -.137, .028), (.04, .009, .009),
					  (0, -side*.15, side*.43), seg=16)
		shapes.sphere("smile", 1, suit.grip, head, (side*.021, -.149, -.091),
					  (.025, .006, .006), (0, -side*.18, side*.24), seg=12)
		shapes.cyl("tusk", .013, .049, ivory, head, (side*.046, -.15, -.074),
				   (.24, side*.22, 0), seg=12, r2=.002, bevel=.001)
		shapes.sphere("temple", 1, hair, head, (side*.132, -.063, .034),
					  (.026, .046, .093), (0, -side*.12, 0), seg=16)
		shapes.sphere("fringe", 1, hair, head, (side*.071, -.098, .109),
					  (.108, .064, .052), (0, side*.63, 0), seg=20)
	shapes.sphere("hair", 1, hair, head, (0, .049, .042), (.162, .154, .161), seg=24)
	shapes.torus("ribbon", .085, .022, orange, head, (0, .115, .163), (-.62, 0, 0))
	for i in range(7):
		a = tau*i/7
		shapes.sphere("bun", 1, hair, head, (.071*sin(a), .158+.063*cos(a), .213-.03*cos(a)),
					  (.057, .059, .091), (-.55, .28*sin(a), 0), seg=16)


def _limbs(parts, suffix, side, skin, orange, suit):
	arm = parts["arm_"+suffix]
	sleeve = parts["sleeve_"+suffix]
	hand = parts["glove_"+suffix]
	shapes.capsule("arm", .079, ARM, skin, arm, taper=.71)
	shapes.capsule("forearm", .057, ARM, skin, sleeve, taper=.71)
	shapes.sphere("hand", 1, skin, hand, (0, 0, -.036), (.044, .059, .094), seg=16)
	shapes.sphere("thumb", 1, skin, hand, (-side*.023, -.048, -.021), (.024, .026, .054), seg=12)
	thigh, shin, boot = [parts[name+"_"+suffix] for name in ("thigh", "shin", "boot")]
	_profile("trousers", thigh, suit.trim, [
		(-LEG-.07, .082, .094, 0), (-LEG, .114, .128, 0), (-.31, .128, .15, 0),
		(-.19, .158, .174, 0), (-.075, .164, .178, .01), (.038, .126, .13, 0)])
	shapes.box("cargo", (.06, .192, .173), suit.trim, thigh, (side*.14, 0, -.228))
	shapes.box("flap", (.07, .205, .054), suit.rubber, thigh, (side*.143, 0, -.166))
	shapes.box("patch", (.155, .046, .14), suit.rubber, shin, (0, -.108, 0), round_=.43)
	_profile("calf", shin, suit.trim, [
		(-.35, .08, .08, 0), (-.284, .108, .108, .012), (-.154, .128, .132, .02),
		(-.08, .119, .123, 0), (.035, .103, .114, 0)])
	shapes.cyl("boot", .094, .21, suit.rubber, boot, (0, 0, .032))
	shapes.cyl("cuff", .103, .042, suit.rubber, boot, (0, 0, .117))
	shapes.box("tab", (.046, .02, .072), orange, boot, (0, -.099, .107))
	shapes.box("toe", (.204, .322, .161), suit.rubber, boot, (0, -.057, -.024), round_=.43)
	shapes.box("sole", (.211, .33, .05), suit.rubber, boot, (0, -.057, .025-ANKLE))


def build(parts, kit, suit):
	skin = kit.mat("warm_ochre", (.81, .52, .37))
	hair = kit.mat("aubergine", (.205, .124, .148))
	orange = kit.mat("safety_orange", (1, .49, .08))
	ivory = kit.mat("ivory", (.995, .896, .74))
	_head(parts["head"], skin, hair, ivory, orange, suit)
	chest, pelvis = parts["chest"], parts["pelvis"]
	_profile("shoulders", chest, skin, [
		(.33, .18, .135, 0), (.399, .209, .151, -.012),
		(SHOULDER, SHOULDER_OFFSET, .123, 0), (.505, .249, .112, 0),
		(.55, .103, .087, 0), (HELMET-.09, .084, .083, 0)])
	_profile("kemben", chest, suit.trim, WRAP)
	_batik(chest, ivory, orange)
	for z, w, d, y in (WRAP[0], WRAP[-1]):
		shapes.torus("binding", 1, .056, orange, chest, (0, y, z), scale=(w+.005, d+.005, .22))
	shapes.sphere("hips", 1, suit.trim, pelvis, (0, .012, -.034), (.274, .182, .161))
	_profile("belt", pelvis, suit.rubber, [(.012, .247, .184, .01), (.078, .207, .152, 0)])
	shapes.box("buckle", (.104, .04, .069), suit.metal, pelvis, (0, -.168, .045))
	shapes.box("inset", (.076, .025, .044), suit.rubber, pelvis, (0, -.18, .045))
	for suffix, side in SIDES.items():
		shapes.sphere("seat", 1, suit.trim, pelvis, (side*.12, .101, -.057), (.158, .162, .154))
		shapes.box("loop", (.031, .035, .081), orange, pelvis, (side*.127, -.133, .046))
		_limbs(parts, suffix, side, skin, orange, suit)
