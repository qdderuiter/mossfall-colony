"""Orc workwear and anatomy, in metres relative to the explorer's joint pivots."""
from math import cos, sin, tau

from types import SimpleNamespace

from settler_faces import human_head
from settler_forms import arm, boot, profile, seat, surface, trousers

import colonist_sprites as shapes
from colonist_motion import HELMET, SIDES

# Height, half width, half depth and front/back offset from the pelvis.
WRAP = [
	(.085, .186, .134, 0), (.15, .166, .125, 0), (.22, .176, .14, -.008),
	(.29, .207, .176, -.024), (.34, .215, .181, -.024), (.40, .211, .155, -.014),
]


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
	surface("kawung", chest, ivory, vertices, faces)


def build(parts, kit, suit):
	skin = kit.mat("warm_ochre", (.81, .52, .37))
	hair = kit.mat("aubergine", (.205, .124, .148))
	orange = kit.mat("safety_orange", (1, .49, .08))
	ivory = kit.mat("ivory", (.995, .896, .74))
	face = SimpleNamespace(skin=skin, hair=hair, cream=ivory, trim=orange,
		lock=kit.mat("plum", (.31, .178, .18)), dark=kit.mat("espresso", (.102, .065, .06)),
		lip=kit.mat("rosewood", (.66, .32, .25)))
	human_head(parts["head"], face, "orc")
	chest, pelvis = parts["chest"], parts["pelvis"]
	profile("shoulders", chest, skin, [
		(.33, .18, .135, 0), (.399, .209, .151, -.012),
		(.429, .245, .145, -.007), (.45, .289, .129, 0), (.476, .299, .119, 0),
		(.498, .268, .108, 0), (.511, .217, .101, 0), (.526, .152, .092, 0),
		(.55, .097, .084, 0), (.585, .076, .081, 0), (HELMET-.09, .077, .081, 0)])
	profile("kemben", chest, suit.trim, WRAP)
	_batik(chest, ivory, orange)
	for z, w, d, y in (WRAP[0], WRAP[-1]):
		shapes.torus("binding", 1, .056, orange, chest, (0, y, z), scale=(w+.005, d+.005, .22))
	seat(pelvis, suit.trim, .282, .184)
	profile("belt", pelvis, suit.rubber, [(.012, .247, .184, .01), (.078, .207, .152, 0)])
	shapes.box("buckle", (.104, .04, .069), suit.metal, pelvis, (0, -.168, .045))
	shapes.box("inset", (.076, .025, .044), suit.rubber, pelvis, (0, -.18, .045))
	for suffix, side in SIDES.items():
		shapes.box("loop", (.031, .035, .081), orange, pelvis, (side*.127, -.133, .046))
		arm(parts, suffix, side, skin, 1, .051)
		thigh, shin, foot = [parts[key+suffix] for key in ("thigh_", "shin_", "boot_")]
		trousers(thigh, suit.trim, .161, .125, -.741)
		shapes.box("cargo", (.06, .192, .173), suit.trim, thigh, (side*.14, 0, -.228))
		shapes.box("flap", (.07, .205, .054), suit.rubber, thigh, (side*.143, 0, -.166))
		shapes.box("patch", (.155, .046, .14), suit.rubber, shin, (0, -.116, 0), round_=.43)
		boot(foot, suit.rubber, suit.grip, suit.rubber, .102, .139)
		shapes.box("tab", (.032, .02, .055), orange, foot, (0, -.102, .122))
