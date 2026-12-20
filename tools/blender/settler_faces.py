"""Sculpted human features and hair for the elf, dwarf and revision-two orc."""
from math import cos, exp, sin, tau

import colonist_sprites as shapes
from settler_forms import profile, strand

FACE = [
	(-.161, .028, .039, -.081), (-.154, .052, .068, -.066),
	(-.14, .077, .091, -.047), (-.114, .103, .109, -.031),
	(-.082, .119, .127, -.018), (-.043, .136, .144, -.008),
	(-.014, .14, .147, -.002), (.021, .138, .151, 0),
	(.058, .139, .154, .004), (.097, .129, .151, .012),
	(.13, .11, .13, .022), (.161, .083, .097, .03), (.18, .032, .046, .032)]


def _contour(x, y, z, angle):
	# A continuous bridge, cheek planes, eye sockets and chin instead of separate solids.
	def plane(centre, height, width, depth):
		return exp(-((abs(x)-centre)/width)**2-((z-height)/depth)**2)
	relief = (.036*plane(0, -.048, .021, .024)+.021*plane(0, -.018, .014, .055)
		+.013*plane(.077, -.044, .044, .032)+.008*plane(.059, .027, .048, .017)
		-.009*plane(.055, -.008, .041, .023)+.009*plane(0, -.091, .059, .026)
		+.009*plane(0, -.139, .033, .018))
	return x, y-max(0, cos(angle))*relief, z


def _face(head, m, species):
	rows = []
	for lo, hi in zip(FACE, FACE[1:]):
		for step in range(5):
			rows.append(tuple(a+(b-a)*step/5 for a, b in zip(lo, hi)))
	face = profile("complexion", head, m.skin, rows+[FACE[-1]], sculpt=_contour, count=72)
	colors = face.data.color_attributes.new(name="paint", type="BYTE_COLOR", domain="POINT")
	for v in face.data.vertices:
		x, y, z = v.co
		warm = exp(-((abs(x)-.076)/.036)**2-((z+.049)/.031)**2) if y < 0 else 0
		value = .84+.13*v.normal.z
		colors.data[v.index].color = (value, value-.27*warm, value-.23*warm, 1)
	for side in (-1, 1):
		# Tilt the eyes along the cheek plane and taper both lids at the corners.
		x = side*.054
		rot = (0, -side*.09, side*.32)
		shapes.sphere("sclera", 1, m.cream, head, (x, -.133, -.008), (.032, .013, .015), rot, seg=24)
		shapes.sphere("iris", 1, m.hair, head, (x, -.144, -.008), (.0135, .006, .014), rot, seg=20)
		shapes.sphere("pupil", 1, m.dark, head, (x, -.149, -.008), (.007, .003, .009), rot, seg=12)
		shapes.sphere("glint", .0037, m.cream, head, (x-.004, -.152, -.003), seg=10)
		for upper in (True, False):
			arc = []
			for i in range(11):
				t = i/10
				arc.append((side*(.022+.064*t), -.147+.023*t-.008*sin(t*tau/2),
						-.011+.006*t+(.015 if upper else -.013)*sin(t*tau/2), .001+.003*sin(t*tau/2)))
			strand(head, "lid", m.dark if upper else m.skin, arc)
		strand(head, "brow", m.hair, [(side*x, y, z, r) for x, y, z, r in [
			(.019, -.154, .028, .003), (.037, -.152, .032, .007), (.063, -.141, .036, .008),
			(.086, -.124, .033, .006), (.103, -.105, .021, .001)]])
		shapes.sphere("nostril", 1, m.lip, head, (side*.014, -.178, -.058), (.006, .004, .003), seg=10)
		strand(head, "upper_lip", m.lip, [(side*x, y, z, r) for x, y, z, r in [
			(0, -.155, -.088, .004), (.012, -.155, -.085, .006),
			(.025, -.151, -.087, .004), (.047, -.138, -.081, .001)]])
		if species == "orc":
			strand(head, "tusk", m.cream, [(side*x, y, z, r) for x, y, z, r in [
				(.041, -.14, -.093, .011), (.044, -.15, -.083, .012),
				(.048, -.153, -.069, .008), (.052, -.15, -.054, .001)]], count=16)
	strand(head, "lower_lip", m.lip, [(x, -.156+8*x*x, -.097+7*x*x, .0075-.15*abs(x))
		for x in (-.043, -.029, -.015, 0, .015, .029, .043)])
	strand(head, "smile", m.dark, [(x, -.16+9*x*x, -.091+5*x*x, .0018)
		for x in (-.046, -.026, 0, .026, .046)], count=6)


def _ears(head, m, species):
	length = {"elf": .28, "dwarf": .043, "orc": .084}[species]
	for side in (-1, 1):
		for inset in (False, True):
			points = []
			for t, radius in [(0, .034), (.19, .05), (.41, .043), (.66, .029), (.88, .014), (1, .001)]:
				x = .119+length*t
				z = -.035+(length*.54+.026)*t
				if species == "dwarf":
					z -= .03*t
				points.append((side*x, .016*t-(.015 if inset else 0), z, radius*(.64 if inset else 1)))
			strand(head, "ear", m.lip if inset else m.skin, points, .18 if inset else .43, 16)


def _bun(head, m):
	shapes.torus("ribbon", .074, .018, m.trim, head, (0, .116, .166), (-.67, 0, 0))
	for i in range(15):
		a = tau*i/15
		path = []
		for j in range(11):
			t = j/10
			b = a+1.6*t
			r = .041+.048*sin(t*tau/2)
			path.append((r*sin(b), .148+r*cos(b)+.05*t, .151+.139*t-.038*cos(b),
						 .009+.029*sin(t*tau/2)))
		strand(head, "twist", m.lock if i%4 == 0 else m.hair, path, .85)
	for side in (-1, 1):
		for i in range(6):
			strand(head, "wave", m.lock if i%3 == 0 else m.hair, [
				(-.017+.003*i, -.062, .135+i*.006, .022), (.042*side, -.118+i*.008, .108+i*.009, .039),
				(.102*side, -.117+i*.006, .071+i*.009, .031), (.139*side, -.072, .052+i*.008, .022),
				(.137*side, -.01, .082+i*.008, .008)])
		strand(head, "tendril", m.lock, [(side*x, y, z, r) for x,y,z,r in [
			(.124, -.068, .069, .017), (.136, -.083, .009, .014), (.122, -.089, -.048, .011),
			(.132, -.067, -.112, .007), (.114, -.072, -.146, .001)]])


def _beard(head, m):
	for i in range(-10, 11):
		t = i/10
		points = []
		for j in range(9):
			f = j/8
			points.append((t*(.124-.027*f)+.008*sin(j+i), -.119+.066*t*t-.078*f,
				-.066+.047*t*t-f*(.195-.078*t*t)+.011*sin(i*3)*f, .004+.024*(1-f**4)))
		strand(head, "beard", m.lock if i%4 == 0 else m.hair, points)
	for side in (-1, 1):
		for i in range(5):
			strand(head, "moustache", m.lock if i%2 else m.hair, [(side*x, y, z-.006*i, r)
				for x,y,z,r in [(.003,-.162,-.067,.008),(.032,-.174,-.07,.014),
				(.067,-.173,-.084,.013),(.108,-.14,-.083,.01),(.134,-.116,-.061,.001)]])
	shapes.cyl("headband", .166, .049, m.belt, head, (0, .009, .083)).scale.y = 1.08
	for r, y, mat in [(.069, -.177, m.belt), (.059, -.193, m.trim), (.045, -.205, m.light)]:
		shapes.cyl("lamp", r, .026, mat, head, (0, y, .084), (tau/4, 0, 0), seg=24)


def human_head(head, m, species):
	_face(head, m, species)
	_ears(head, m, species)
	shapes.sphere("hair", 1, m.hair, head, (0, .049, .044), (.154, .157, .163), seg=32)
	if species == "orc":
		_bun(head, m)
		return
	# Compensate for the short, wide dwarf proportions without flattening the face.
	head.scale = (1.14, 1.13, 1.38) if species == "dwarf" else (1.04, 1, 1)
	for i in range(19):
		a = tau*i/19
		x, y = sin(a), cos(a)
		length = .15+.19*max(0, y)+.024*sin(i*4)
		if species == "dwarf":
			# Short, swept-back curls clear the headlamp and wrap around both ears.
			strand(head, "curl", m.lock if i%4 == 0 else m.hair, [
				(.015*x, .046+.029*y, .182, .034), (.067*x-.026, .035+.096*y, .201+.016*sin(i), .047),
				(.138*x, .033+.135*y, .158+.026*cos(i*3), .043),
				(.156*x+.019, .042+.146*y, .135, .028), (.145*x+.037, .059+.14*y, .143, .003)])
			continue
		strand(head, "lock", m.lock if i%3 else m.hair, [
			(.034*x+.023, .046+.034*y, .193, .036), (.105*x+.024, .04+.12*y, .169+.017*sin(i), .055),
			(.133*x, .039+.144*y, .117, .045), (.167*x-.044, .044+.166*y, .178-length*.65, .031),
			(.194*x-.07, .049+.182*y, .19-length, .001)])
	if species == "dwarf":
		_beard(head, m)
