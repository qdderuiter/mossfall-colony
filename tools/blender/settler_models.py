"""Frontier workers. All dimensions below are metres relative to the explorer's joints."""
from math import cos, sin, tau, pi

import bmesh
from mathutils import Vector

from building_models import IVORY, CHARCOAL, ORANGE, BRUSHED
from colonist_motion import ANKLE, LEG, ARM, SIDES
import colonist_sprites as shapes

# Width, height, complexion and hair. Keep stride depth unchanged on the footprint.
SPECIES = {
	"elf": (.82, 1.07, (.98, .68, .43), (.23, .48, .23)),
	"dwarf": (1.21, .75, (.98, .62, .43), (.72, .29, .12)),
	"orc": (1.04, .90, (.56, .74, .36), (.29, .14, .26)),
	"minotaur": (1.22, 1.08, (.63, .34, .18), (.26, .15, .12)),
}
FRONT = (pi / 2, 0, 0)


class Palette:
	def __init__(self, kit, species):
		_, _, skin, hair = SPECIES[species]
		self.skin = kit.mat("skin", skin)
		self.hair = kit.mat("hair", hair)
		self.lock = kit.mat("locks", tuple(c * 1.24 for c in hair))
		self.shirt = kit.finish("linen", IVORY)
		self.belt = kit.finish("leather", CHARCOAL)
		self.trim = kit.finish("trim", ORANGE)
		self.metal = kit.finish("hardware", BRUSHED)
		self.slate = kit.mat("denim", (.37, .42, .51))
		self.cream = kit.mat("cream", (1, .95, .82))
		self.dark = kit.mat("espresso", (.14, .075, .085))
		self.lip = kit.mat("rosewood", (.61, .28, .23))
		self.muzzle = kit.mat("muzzle", (.98, .69, .46))
		self.light = kit.mat("emit_lamp", (1, .96, .82), emit=1.5)


def _oval(parent, name, mat, at, radii, tilt=0):
	return shapes.sphere(name, 1, mat, parent, at, radii, (0, tilt, 0), seg=16)


def _sweep(parent, name, mat, points, depth=1):
	"""Sweep elliptical rings along an XZ silhouette, e.g. a curled horn or a tapered leaf."""
	mesh = bmesh.new()
	centres = [Vector(p[:3]) for p in points]
	rings = []
	segments = 10
	for i, centre in enumerate(centres):
		tangent = centres[min(i+1, len(points)-1)] - centres[max(i-1, 0)]
		across = tangent.cross(Vector((0, 1, 0))).normalized()
		radius = points[i][3]
		ring = []
		for j in range(segments):
			angle = tau * j / segments
			offset = across * cos(angle) + Vector((0, depth * sin(angle), 0))
			ring.append(mesh.verts.new(centre + radius * offset))
		if rings:
			prev = rings[-1]
			for j in range(segments):
				mesh.faces.new((prev[j-1], prev[j], ring[j], ring[j-1]))
		rings.append(ring)
	mesh.faces.new(rings[0])
	mesh.faces.new(list(reversed(rings[-1])))
	bmesh.ops.recalc_face_normals(mesh, faces=list(mesh.faces))
	return shapes._finish(name, mesh, mat, parent, (0, 0, 0), (0, 0, 0), (1, 1, 1))


def _eyes(head, m, feminine):
	for side in SIDES.values():
		x = side * .096
		_oval(head, "eye", m.cream, (x, -.208, .012), (.069, .037, .075))
		_oval(head, "iris", m.dark, (x, -.235, .014), (.047, .021, .061))
		_oval(head, "catchlight", m.cream, (x-.014, -.254, .039), (.015, .009, .017))
		_sweep(head, "brow", m.hair, [
			(.039*side, -.219, .104, .012), (x, -.206, .132, .021),
			(.163*side, -.164, .109, .006)])
		if feminine:
			_sweep(head, "lash", m.dark, [
				(.052*side, -.229, .063, .006), (x, -.229, .081, .012),
				(.153*side, -.204, .061, .016), (.192*side, -.181, .088, .002)])


def _smile(head, m, y, z):
	_sweep(head, "smile", m.dark, [(x, y + 3*x*x, z + 2.5*x*x, .007)
			for x in (-.097, -.055, 0, .055, .097)])


def _bull(head, m):
	_oval(head, "muzzle", m.muzzle, (0, -.207, -.102), (.183, .133, .127))
	_smile(head, m, -.331, -.146)
	for s in SIDES.values():
		_oval(head, "nostril", m.hair, (.085*s, -.315, -.075), (.031, .016, .023), -.4*s)
		_sweep(head, "horn", m.cream, [
			(.17*s, 0, .115, .09), (.32*s, -.01, .12, .092),
			(.412*s, -.02, .16, .073), (.458*s, -.03, .24, .052),
			(.454*s, -.04, .315, .028), (.414*s, -.04, .39, .003)])
		_oval(head, "ear", m.skin, (.31*s, 0, -.036), (.147, .052, .065), .3*s)
		_oval(head, "inner", m.muzzle, (.326*s, -.034, -.04), (.105, .028, .038), .3*s)
		_oval(head, "mane", m.hair, (.106*s, .167, -.082), (.136, .126, .26), -.25*s)
	for i in (-1, 0, 1):
		_oval(head, "forelock", m.lock, (.094*i, -.115, .207), (.08, .125, .125), -.8)


def _dwarf(head, m):
	shapes.cyl("headband", .276, .083, m.belt, head, (0, 0, .179), bevel=.012).scale.y = .95
	for r, y, mat in [(.102, -.253, m.belt), (.092, -.284, m.trim), (.066, -.31, m.light)]:
		shapes.cyl("lamp", r, .047, mat, head, (0, y, .197), FRONT, seg=20)
	for i in range(-2, 3):
		_oval(head, "crest", m.lock, (.085*i, .002, .26-.016*i*i), (.106, .188, .114), -.45)
		_oval(head, "beard", m.hair, (.092*i, -.198+.021*i*i, -.257+.024*i*i),
				(.11, .129, .18), -.23*i)
	for s in SIDES.values():
		_oval(head, "ear", m.skin, (.262*s, -.01, -.036), (.068, .05, .09))
		_oval(head, "cheek", m.skin, (.146*s, -.16, -.059), (.097, .082, .09))
		_sweep(head, "moustache", m.lock, [
			(0, -.261, -.083, .039), (.096*s, -.28, -.106, .064),
			(.172*s, -.255, -.115, .044), (.24*s, -.205, -.073, .003)])
	_oval(head, "nose", m.skin, (0, -.259, -.047), (.076, .068, .058))
	_oval(head, "grin", m.dark, (0, -.304, -.156), (.076, .031, .046))
	_oval(head, "teeth", m.cream, (0, -.327, -.14), (.055, .012, .014))


def _pointed(head, m, elf):
	for s in SIDES.values():
		tip = (.53*s, .018, .155) if elf else (.365*s, .007, .057)
		_sweep(head, "ear", m.skin, [(.19*s, 0, -.042, .098),
				(.292*s, -.008, -.008, .076 if elf else .045), (*tip, .004)], .55)
		_oval(head, "lock", m.hair, (.212*s, -.083, .004), (.057, .081, .168), -.1*s)
	_oval(head, "nose", m.skin, (0, -.231, -.041), (.032 if elf else .049, .034, .026))
	_smile(head, m, -.211, -.114)
	if elf:
		for i in range(3):
			y = -.182 + .13*i
			_sweep(head, "leaf", m.lock if i != 1 else m.hair, [
				(.16, y, .156, .044), (.061, y, .221+.03*i, .09),
				(-.103, y, .203+.04*i, .096), (-.246, y, .131+.046*i, .061),
				(-.372, y, .133+.062*i, .003)], 1.18)
		for i in range(-2, 3):
			_oval(head, "leaf", m.lock, (.087*i, .177, -.022+.021*i*i),
					(.084, .103, .202), -.3*i)
	else:
		_oval(head, "lip", m.lip, (0, -.209, -.117), (.069, .015, .022))
		for s in SIDES.values():
			shapes.cyl("tusk", .023, .075, m.cream, head, (.087*s, -.208, -.078),
					(0, -.17*s, 0), seg=12, r2=.003)
		_oval(head, "bun", m.hair, (0, .136, .308), (.169, .157, .163))
		shapes.torus("ribbon", .125, .03, m.trim, head, (0, .105, .243), (-.45, 0, 0))
		_sweep(head, "wave", m.lock, [(.149, -.16, .151, .029), (.045, -.173, .211, .085),
				(-.086, -.18, .198, .081), (-.195, -.149, .116, .066), (-.272, -.099, .088, .008)])


def _head(head, m, species):
	_oval(head, "face", m.skin, (0, 0, 0), (.251, .235, .248))
	_oval(head, "hair", m.hair, (0, .079, .062), (.269, .228, .252))
	if species == "orc":
		shapes.box("jaw", (.398, .342, .219), m.skin, head, (0, -.037, -.097), round_=.46)
	_eyes(head, m, species in ("orc", "elf"))
	if species == "minotaur":
		_bull(head, m)
	elif species == "dwarf":
		_dwarf(head, m)
	else:
		_pointed(head, m, species == "elf")


def _body(chest, pelvis, m, species):
	elf = species == "elf"
	broad = species in ("dwarf", "minotaur")
	waist = .196 if elf else (.278 if broad else .229)
	hips = .215 if elf else .282
	shoulders = .303 if broad else .26
	shapes.box("hips", (2*hips, .348, .29), m.slate, pelvis, (0, 0, -.02), round_=.46)
	shapes.cyl("neck", .144 if broad else .099, .24, m.skin, chest, (0, 0, .551))
	_sweep(chest, "shirt", m.shirt, [(0, 0, .063, waist), (0, 0, .19, waist),
			(0, -.013, .36, shoulders), (0, 0, .464, shoulders),
			(0, 0, .55, .16)], .72)
	shapes.cyl("belt", waist+.012, .089, m.belt, chest, (0, 0, .091)).scale.y = .79
	shapes.box("clasp", (.122, .047, .081), m.metal, chest, (0, -.8*waist, .091))
	if elf:
		shapes.cyl("tunic", .347, .336, m.shirt, pelvis, (0, 0, -.095), r2=.193).scale.y = .73
		shapes.cyl("hem", .353, .036, m.belt, pelvis, (0, 0, -.263)).scale.y = .73
		for i in range(12):
			a = tau*i/12
			shapes.sphere("leaf", 1, m.lock, pelvis, (.31*sin(a), -.229*cos(a), -.193),
					(.062, .021, .072), (-.34, 0, a), seg=12)
	if species == "dwarf":
		shapes.box("apron", (.47, .061, .676), m.slate, pelvis, (0, -.193, .027))
		shapes.box("pocket", (.203, .035, .152), m.belt, pelvis, (0, -.23, -.051))
		shapes.box("hem", (.468, .02, .051), m.trim, pelvis, (0, -.224, -.246))
	for s in SIDES.values():
		if broad:
			shapes.box("braces", (.075, .392, .45), m.belt, chest, (.162*s, 0, .32),
					(0, .15*s, 0), round_=.46)
			shapes.box("clip", (.091, .043, .06), m.metal, chest, (.154*s, -.203, .283))
		if species == "orc":
			shapes.box("pouch", (.112, .133, .168), m.belt, pelvis, (.238*s, -.104, .03))
			shapes.box("tab", (.08, .04, .044), m.trim, pelvis, (.238*s, -.17, .044))
		if species != "dwarf":
			_oval(chest, "collar", m.trim, (.087*s, -.114, .494), (.065, .087, .13), s*.83)
	if species in ("orc", "elf"):
		shapes.torus("scarf", .151, .048, m.trim, chest, (0, 0, .54), (.23, 0, 0))
		_oval(chest, "knot", m.trim, (0, -.193, .45), (.063, .056, .054))
		_oval(chest, "tail", m.trim, (.053, -.21, .36), (.049, .029, .116), -.46)


def _arm(arm, forearm, hand, side, m, species):
	elf = species == "elf"
	r = {"elf": .084, "orc": .108, "dwarf": .123, "minotaur": .135}[species]
	shapes.capsule("shirt", r, ARM-.06, m.shirt, arm, taper=.88)
	shapes.cyl("roll", r*1.08, .085, m.shirt, arm, (0, 0, -.265), bevel=.015)
	if elf:
		shapes.cyl("sleeve", .122, ARM, m.shirt, forearm, (0, 0, -ARM/2), r2=.073)
		shapes.cyl("edging", .125, .041, m.lock, forearm, (0, 0, -.306))
	else:
		shapes.capsule("forearm", r*.94, ARM-.046, m.skin, forearm, taper=.69)
	_oval(hand, "hand", m.skin, (0, 0, -.022), (r*.76, r*.89, r*1.17))
	_oval(hand, "thumb", m.skin, (-side*r*.56, -.062, .006), (.04, .043, .064), .32*side)


def _leg(thigh, shin, foot, m, species):
	elf = species == "elf"
	r = .095 if elf else .137
	shapes.capsule("trousers", r, LEG-.046, m.slate, thigh, taper=.87)
	shapes.capsule("calf", r*.88, .194, m.slate, shin, taper=.96)
	if species == "minotaur":
		shapes.cyl("cuff", .13, .076, m.slate, shin, (0, 0, -.169), bevel=.014)
		shapes.capsule("fetlock", .09, .218, m.skin, shin, (0, 0, -.207))
		for s in SIDES.values():
			shapes.box("hoof", (.118, .294, .157), m.dark, foot,
					(.062*s, -.044, .0785-ANKLE), (0, 0, s*.07), round_=.35)
	else:
		shapes.cyl("boot", .092, .285, m.belt, shin, (0, 0, -.297), r2=r*.91)
		shapes.cyl("cuff", r*.98, .055, m.metal if elf else m.trim, shin, (0, 0, -.167))
		width = .198 if elf else .245
		shapes.box("toe", (width, .337, .17), m.belt, foot, (0, -.049, -.007), round_=.44)
		shapes.box("sole", (width, .344, .052), m.dark, foot, (0, -.049, .026-ANKLE))


def dress(parts, kit, species):
	m = Palette(kit, species)
	_head(parts["head"], m, species)
	_body(parts["chest"], parts["pelvis"], m, species)
	for suffix, side in SIDES.items():
		_leg(parts["thigh_"+suffix], parts["shin_"+suffix], parts["boot_"+suffix], m, species)
		_arm(parts["arm_"+suffix], parts["sleeve_"+suffix], parts["glove_"+suffix], side, m, species)

