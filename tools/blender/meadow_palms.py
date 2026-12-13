"""Run blender -b -P tools/blender/meadow_palms.py to build all six tree models."""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from export_glb import _export, _out

# Crown height, horizontal offset, frond length, stem radius in metres.
PALMS = {
	"palm_tall": (3.95, .34, 1.73, .15),
	"palm_leaning": (3.42, 1.12, 1.84, .16),
	"palm_pup": (.38, .06, .74, .087),
}


FRONDS = 12  # Keep the outline and all wind-driven tips at both resolutions.


def palm(name, far):
	h, lean, length, radius = PALMS[name]
	kind = name + ("_lod" if far else "")
	verts, colours, faces, bend_weights = [], [], [], []
	up = Vector((0, 0, 1))

	def point(p, rgb, bend=0.0):
		verts.append(p)
		colours.append((*rgb, 1))
		bend_weights.append(bend)
		return len(verts)-1

	def bridge(a, b):
		for j in range(len(a)):
			faces.append((a[j-1], a[j], b[j], b[j-1]))

	# Continuous flared stem with raised growth rings.
	steps = max(3, round(h/.3))
	sides = 5 if far else 8
	prev = None
	for i in range(steps+1):
		for delta in ((0,) if i == 0 else (-.15, 0)):
			t = (i+delta)/steps
			c = Vector((lean*t*t, 0, (h+.05)*t-.05))
			r = radius*(1-.32*t+.46*(1-t)**9)*(1.12 if delta else 1)
			ring = []
			for j in range(sides):
				a = math.tau*j/sides
				p = c + r*Vector((math.cos(a), math.sin(a), 0))
				ring.append(point(p, (.54,.32,.16) if delta else (.29,.15,.082)))
			if prev is None:
				faces.append(tuple(reversed(ring)))
			else:
				bridge(prev, ring)
			prev = ring
	faces.append(tuple(prev))

	# Closed diamond sections keep the teal underside distinct from the sunlit fold.
	crown = Vector((lean, 0, h))
	for i in range(FRONDS):
		a = i*2.39996
		out = Vector((math.cos(a), math.sin(a), 0))
		side = up.cross(out)
		tier = i%3
		span = length*(1-.17*tier)
		rise = .95+.29*tier
		drop = (.12 if h < 1 else .49)-.34*tier
		root = point(crown-up*.045, (.023,.19,.126))
		prev = None
		for t in ((.33,.68) if far else (.14,.33,.52,.71,.87)):
			centre = crown + span*(out*t + up*(rise*t*(1-t)-drop*t*t))
			w = length*.153*math.sin(math.pi*t)**.68
			green = (.048+.36*t*t, .32+.33*t, .086)
			ring = [point(centre+side*w, green, t), point(centre+up*w*.34, green, t),
				point(centre-side*w, green, t), point(centre-up*w*.09, (.022,.235,.174), t)]
			if prev is None:
				for j in range(4):
					faces.append((root,ring[j],ring[j-1]))
			else:
				bridge(prev,ring)
			prev = ring
		tip = point(crown+span*(out-up*drop), (.56,.78,.105), 1.0)
		for j in range(4):
			faces.append((prev[j-1],prev[j],tip))

	mesh = bpy.data.meshes.new(kind)
	mesh.from_pydata(verts, [], faces)
	assert not mesh.validate()
	# glTF flips V. Godot reads zero at the stem and crown, one at the frond tips.
	wind = mesh.uv_layers.new(name="Wind")
	for loop in mesh.loops:
		wind.data[loop.index].uv = (0, 1 - bend_weights[loop.vertex_index])
	attr = mesh.color_attributes.new(name="Palm", type="FLOAT_COLOR", domain="POINT")
	for v, colour in zip(attr.data, colours):
		v.color = colour
	mat = bpy.data.materials.get("palm")
	if mat is None:
		mat = bpy.data.materials.new("palm")
		mat.use_nodes = True
		mat.use_backface_culling = True
		shader = mat.node_tree.nodes.get("Principled BSDF")
		shader.inputs["Roughness"].default_value = .84
		vertex = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		vertex.layer_name = attr.name
		mat.node_tree.links.new(vertex.outputs["Color"], shader.inputs["Base Color"])
	mesh.materials.append(mat)
	obj = bpy.data.objects.new(kind, mesh)
	bpy.context.scene.collection.objects.link(obj)
	return obj


if __name__ == "__main__":
	for name in PALMS:
		for far in ((True,) if "--lod-only" in sys.argv else (False, True)):
			obj = palm(name, far)
			_export([obj], _out("trees", obj.name))
