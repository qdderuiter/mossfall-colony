"""Frontier workers. All dimensions below are metres relative to the explorer's joints."""
from math import cos, sin, tau

from settler_faces import human_head
from settler_forms import arm, boot, profile, seat, strand, surface, trousers

from building_models import IVORY, CHARCOAL, ORANGE, BRUSHED
from colonist_motion import ANKLE, ARM, SIDES
import colonist_sprites as shapes

# Width, height, complexion and hair. Keep stride depth unchanged on the footprint.
SPECIES = {
	"elf": (.79, 1.11, (.98, .68, .43), (.23, .48, .23)),
	"dwarf": (1.02, .78, (.98, .62, .43), (.72, .29, .12)),
	"minotaur": (1.15, 1.09, (.63, .34, .18), (.26, .15, .12)),
}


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
		self.lip = kit.mat("rosewood", (.66, .32, .25))
		self.muzzle = kit.mat("muzzle", (.98, .69, .46))
		self.light = kit.mat("emit_lamp", (1, .96, .82), emit=1.5)


def _oval(parent, name, mat, at, radii, tilt=0):
	return shapes.sphere(name, 1, mat, parent, at, radii, (0, tilt, 0), seg=28)


def _eyes(head, m):
	for side in SIDES.values():
		x = side * .116
		_oval(head, "eye", m.cream, (x, -.201, .024), (.042, .024, .031))
		_oval(head, "iris", m.dark, (x, -.222, .023), (.032, .015, .03))
		_oval(head, "catchlight", m.cream, (x-.009, -.237, .035), (.009, .006, .01))
		strand(head, "lid", m.hair, [(side*.066,-.228,.015,.003), (side*.091,-.228,.047,.009),
			(side*.123,-.216,.056,.011), (side*.151,-.189,.048,.008), (side*.17,-.167,.031,.002)])
		strand(head, "brow", m.hair, [
			(.039*side, -.219, .101, .009), (x, -.198, .114, .016),
			(.169*side, -.164, .093, .004)])


def _smile(head, m, y, z):
	strand(head, "smile", m.dark, [(x, y + 3*x*x, z + 2.5*x*x, .007)
			for x in (-.097, -.055, 0, .055, .097)])


def _bull(head, m):
	profile("face", head, m.skin, [
		(-.218, .104, .111, -.117), (-.174, .153, .162, -.081),
		(-.102, .176, .192, -.046), (-.048, .202, .212, -.028),
		(.019, .219, .222, -.016), (.091, .232, .203, .002),
		(.17, .216, .185, .015), (.219, .156, .149, .037), (.24, .093, .102, .051)])
	_eyes(head, m)
	_oval(head, "muzzle", m.muzzle, (0, -.207, -.102), (.183, .133, .127))
	_smile(head, m, -.331, -.146)
	for s in SIDES.values():
		_oval(head, "nostril", m.hair, (.085*s, -.315, -.075), (.031, .016, .023), -.4*s)
		strand(head, "horn", m.cream, [
			(.17*s, 0, .115, .09), (.247*s, -.004, .11, .096), (.312*s, -.01, .114, .091),
			(.365*s, -.015, .132, .084), (.409*s, -.02, .163, .075), (.44*s, -.025, .201, .064),
			(.457*s, -.03, .24, .052), (.46*s, -.035, .277, .04), (.454*s, -.04, .315, .028),
			(.437*s, -.042, .354, .015), (.414*s, -.04, .39, .002)], count=24)
		_oval(head, "ear", m.skin, (.31*s, 0, -.036), (.147, .052, .065), .3*s)
		_oval(head, "inner", m.muzzle, (.326*s, -.034, -.04), (.105, .028, .038), .3*s)
		_oval(head, "mane", m.hair, (.106*s, .167, -.082), (.136, .104, .24), -.25*s)
	for i in range(-6, 7):
		x = .03*i
		strand(head, "crown", m.hair, [(x, .06, .201, .051), (x, .159, .173, .06),
			(x*.97, .232, .084, .048), (x*.89+.03, .279, -.032+.035*cos(i), .004)])
		wave = .04*sin(i*1.63)
		strand(head, "forelock", m.lock if i%3 else m.hair, [
			(x, .155, .126, .056), (x, .058, .244-x*x, .062),
			(x+wave, -.061, .276-x*x+wave, .05), (x-.012, -.152, .222-x*x, .041),
			(x-.046+wave, -.204, .132+.024*sin(i), .002)])
		strand(head, "mane", m.hair if i%3 else m.lock, [
			(x, .112, .155, .055), (x, .19, .053, .068),
			(x*1.14, .209, -.122, .06), (x*1.44, .248, -.253+.024*sin(i), .002)])


def _apron(pelvis, m):
	# A curved bib follows the belly, flares at the hips and hangs clear of the legs.
	rows = [(-.299, .283, .243), (-.274, .296, .239), (-.18, .291, .234),
			(-.08, .286, .226), (.054, .269, .222), (.154, .229, .227),
			(.275, .191, .246), (.355, .18, .242)]
	vertices, faces = [], []
	columns = 25
	for i, (z, width, depth) in enumerate(rows):
		for j in range(columns):
			t = 2*j/(columns-1)-1
			vertices.append((t*width, -depth+.085*t*t+.004*sin(12*t), z+.015*t*t))
			if i and j:
				k = i*columns+j
				faces.append((k-columns-1, k-columns, k, k-1))
	surface("apron", pelvis, m.slate, vertices, faces)
	for index in (0, 1, len(rows)-1):
		edge = vertices[index*columns:(index+1)*columns]
		strand(pelvis, "binding", m.trim if not index else m.belt, [(*v, .009) for v in edge])
	for side in (-1, 1):
		strand(pelvis, "piping", m.belt, [(*vertices[i*columns+(0 if side < 0 else columns-1)], .007)
			for i in range(len(rows))])
		shapes.box("pocket", (.174, .027, .146), m.belt, pelvis, (side*.097, -.23, -.084),
			(0, 0, side*.19), round_=.16)
		_oval(pelvis, "stud", m.metal, (side*.098, -.249, -.048), (.013, .008, .013))


def _body(chest, pelvis, m, species):
	elf = species == "elf"
	waist = .17 if elf else .257
	shoulders = .242 if elf else .31
	neck = .08 if elf else .116
	seat(pelvis, m.slate, waist+.019, .13 if elf else .168)
	profile("neck", chest, m.skin, [(.46, neck*1.6, .102, 0), (.542, neck, .096, 0),
		(.597, neck*.91, .091, 0), (.689, neck, .096, 0)])
	profile("linen", chest, m.shirt, [
		(.044, waist, waist*.76, 0), (.098, waist, waist*.73, 0),
		(.124, waist*1.06, waist*.79, 0), (.141, waist, waist*.76, 0),
		(.169, waist*1.04, waist*.81, 0), (.212, waist, waist*.78, 0),
		(.246, waist*1.03, waist*.76, -.008), (.31, shoulders*.93, shoulders*.71, -.012), (.386, shoulders, shoulders*.69, -.008),
		(.443, shoulders*1.02, shoulders*.6, 0), (.512, shoulders*.99, shoulders*.49, 0),
		(.529, shoulders*.75, .126, 0), (.554, neck, .091, 0)])
	profile("belt", chest, m.belt, [(.047, waist+.019, waist*.82, 0), (.105, waist+.01, waist*.81, 0)])
	shapes.box("clasp", (.106, .036, .064), m.metal, chest, (0, -.82*waist, .078))
	shapes.box("buckle", (.082, .024, .044), m.belt, chest, (0, -.82*waist-.013, .078))
	if elf:
		profile("tunic", pelvis, m.shirt, [(-.291,.319,.238,0),(-.249,.31,.226,0),
			(-.103,.27,.198,0),(.016,.225,.161,0),(.071,.175,.132,0)])
		shapes.torus("hem", .319, .012, m.belt, pelvis, (0, 0, -.287), scale=(1,.75,1))
		for i in range(16):
			a = tau*i/16
			strand(pelvis, "leaf", m.lock, [(r*sin(a), -.75*r*cos(a), z, w)
				for r,z,w in [(.313,-.266,.009),(.307,-.24,.037),(.299,-.21,.029),(.28,-.163,.001)]], .49)
		for i in range(3):
			shapes.torus("scarf", .147-.013*i, .033, m.trim, chest, (0, 0, .508+.037*i), (.23, .12*i, 0))
		strand(chest, "tail", m.trim, [(-.06,-.131,.516,.039),(-.022,-.19,.455,.049),
			(.046,-.205,.346,.042),(.065,-.191,.239,.032)], .47)
		return
	if species == "dwarf":
		_apron(pelvis, m)
	else:
		for i in range(4):
			_oval(chest, "button", m.belt, (0, -.231+.01*abs(i-2), .171+i*.078), (.015,.009,.015))
	for side in SIDES.values():
		strand(chest, "braces", m.belt, [(side*x, y, z, .029) for x,y,z in [
			(.148,-.186,.088),(.151,-.204,.219),(.164,-.221,.351),(.178,-.17,.466),
			(.183,-.073,.536),(.18,.018,.545),(.17,.158,.461),(.149,.192,.299),(.128,.192,.096)]], .43)
		_oval(chest, "rivet", m.metal, (side*.164, -.239, .351), (.021,.012,.021))
		if species == "minotaur":
			strand(chest, "collar", m.trim, [(side*.046,-.121,.54,.054),
				(side*.112,-.146,.486,.061),(side*.139,-.201,.413,.003)], .45)


def _limbs(parts, suffix, side, m, species):
	elf = species == "elf"
	width = {"elf": .91, "dwarf": 1.18, "minotaur": 1.37}[species]
	arm(parts, suffix, side, m.skin, width, .037 if elf else .018)
	upper = parts["arm_"+suffix]
	profile("sleeve", upper, m.shirt, [
		(z, w*width, w*width, 0, -side*.028) for z, w in [
			(-.299, .078), (-.274, .086), (-.249, .078), (-.221, .09),
			(-.194, .087), (-.15, .091), (-.103, .096), (-.041, .099),
			(.004, .099), (.043, .089), (.068, .064), (.076, .023)]])
	profile("roll", upper, m.shirt, [
		(z, w*width, w*width, 0, -side*.028) for z, w in [
			(-.305, .082), (-.298, .095), (-.267, .098), (-.25, .095), (-.244, .082)]])
	if elf:
		forearm = parts["sleeve_"+suffix]
		profile("cuff", forearm, m.shirt, [
			(-ARM+.031, .092, .093, 0), (-.257, .077, .082, 0), (-.123, .064, .071, 0),
			(-.025, .067, .071, 0), (.069, .072, .077, 0)])
		shapes.cyl("edging", .095, .024, m.lock, forearm, (0, 0, -.308))
	thigh, shin, foot = [parts[key+suffix] for key in ("thigh_", "shin_", "boot_")]
	trousers(thigh, m.slate, .101 if elf else .139, .081 if elf else .109, -.641)
	if species == "minotaur":
		profile("fetlock", shin, m.skin, [(-.451, .094, .08, 0), (-.357, .068, .071, .016),
			(-.306, .077, .084, .018), (-.18, .071, .078, 0)])
		for sign in (-1, 1):
			profile("hoof", foot, m.dark, [(z-ANKLE, w, d, y, sign*offset)
				for z, w, d, y, offset in [(.0,.058,.144,-.055,.064),(.025,.061,.148,-.055,.064),
					(.073,.057,.136,-.041,.056),(.112,.051,.109,-.02,.049),(.147,.044,.083,0,.043)]])
	else:
		boot(foot, m.belt, m.dark, m.metal if elf else m.trim, .088 if elf else .105, .241)


def dress(parts, kit, species):
	m = Palette(kit, species)
	if species == "minotaur":
		_bull(parts["head"], m)
	else:
		human_head(parts["head"], m, species)
	_body(parts["chest"], parts["pelvis"], m, species)
	for suffix, side in SIDES.items():
		_limbs(parts, suffix, side, m, species)
