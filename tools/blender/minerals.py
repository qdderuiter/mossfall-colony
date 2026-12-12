"""Low-poly mineral clusters. Metres, Z up, -Y towards the gameplay camera."""
import math
import random

import bpy

# Main block, fracture colour (sRGB), silhouette. Order matches Items.DEPOSIT_SHEET.
MINERALS = {
	"rock": ("78838a", "99948a", "ridge"),
	"iron": ("71504a", "bf6943", "split"),
	"copper": ("236571", "49a59c", "shelf"),
	"coal": ("33343d", "525765", "shelf"),
	"bauxite": ("b66942", "de9355", "ridge"),
	"sulfur": ("98804a", "e6cb51", "split"),
	"crystal": ("775044", "f69239", "spire"),
	"gold": ("76767a", "efb745", "shelf"),
	"titanium": ("4e526c", "939cbe", "split"),
	"salt": ("acafb2", "e2dace", "split"),
	"lithium": ("766780", "c08ad8", "spire"),
	"uranium": ("395153", "93bc51", "ridge"),
}

# Centre, half-width, half-depth, height and yaw of the principal stones.
LAYOUTS = {
	"ridge": [(-.09, .07, .52, .43, .64, -.32), (.37, -.12, .26, .24, .33, .3)],
	"split": [(.17, .08, .39, .39, .73, .4), (-.31, -.04, .31, .33, .48, -.6)],
	"shelf": [(-.06, -.06, .55, .35, .43, .24), (.23, .23, .34, .27, .61, -.2)],
	"spire": [(0, .04, .53, .42, .32, .1)],
}


def build(kind):
	"""One opaque surface. Corner colours keep neighbouring faces sharply separated."""
	body, ore, layout = MINERALS[kind]
	rng = random.Random(kind)
	verts, faces, colours = [], [], []

	def face(indices, colour):
		faces.append(indices)
		value = rng.uniform(.86, 1.08)
		colours.append(tuple((v / 255) ** 2.2 * value for v in bytes.fromhex(colour)) + (1.0,))

	def stone(x, y, rx, ry, height, yaw, colour, *, seam=False, lean=None):
		# A broad shoulder and an off-centre crown, or a long prism with a cut tip.
		prism = lean is not None
		n = 5 if prism else rng.choice((5, 6, 7))
		start = len(verts)
		angles = [math.tau * i / n + rng.uniform(-.13, .13) for i in range(n)]
		outline = [(math.cos(a) * rx, math.sin(a) * ry) for a in angles]
		dx = lean if prism else rng.uniform(-.32, .32) * rx
		dy = rng.uniform(-.24, .24) * ry
		c, s = math.cos(yaw), math.sin(yaw)
		for u, v in outline:
			for radius, z in ((.85, 0), (1, rng.uniform(.72, .83) if prism else rng.uniform(.33, .65))):
				r = radius * rng.uniform(.91, 1.09)
				verts.append((x + (u*c - v*s)*r + dx*z, y + (u*s + v*c)*r + dy*z, height*z))
		tip = len(verts)
		verts.append((x + dx, y + dy, height))
		face(tuple(reversed(range(start, tip, 2))), colour)
		vein = rng.randrange(n)
		for i in range(n):
			a, b = start + i*2, start + ((i+1) % n)*2
			face((a, b, b+1, a+1), colour)
			face((a+1, b+1, tip), ore if seam and (i-vein) % n < 2 else colour)

	for index, block in enumerate(LAYOUTS[layout]):
		stone(*block, body, seam=index == 0 and layout != "spire")
	if layout == "spire":
		for x, y, h, lean in [(-.19, .06, .70, -.23), (.04, .12, .99, .07), (.22, -.09, .58, .22)]:
			stone(x, y, .15, .16, h, x, ore, lean=lean)

	# Broken pieces collect on one flank, with a smaller chip across the gap.
	side = rng.choice((-1, 1))
	for x, y, r, colour in [(.38, -.31, .17, ore), (.59, -.22, .10, body),
			(.21, -.43, .08, body), (-.54, -.13, .13, ore), (-.64, .02, .055, body)]:
		stone(side*x, y, r, r*.84, r*rng.uniform(.85, 1.6), rng.random()*math.tau, colour)

	mesh = bpy.data.meshes.new(kind)
	mesh.from_pydata(verts, [], faces)
	attr = mesh.color_attributes.new(name="Stone", type="FLOAT_COLOR", domain="CORNER")
	for poly, colour in zip(mesh.polygons, colours):
		for loop in poly.loop_indices:
			attr.data[loop].color = colour
	mat = bpy.data.materials.new(kind)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes.get("Principled BSDF")
	bsdf.inputs["Roughness"].default_value = .88
	vertex = mat.node_tree.nodes.new("ShaderNodeVertexColor")
	vertex.layer_name = attr.name
	mat.node_tree.links.new(vertex.outputs["Color"], bsdf.inputs["Base Color"])
	mesh.materials.append(mat)
	obj = bpy.data.objects.new(kind, mesh)
	bpy.context.scene.collection.objects.link(obj)
	return obj
