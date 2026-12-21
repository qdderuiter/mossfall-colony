"""Shared descent capsule. Blender Z up, hatch facing -Y, one 1.47 m cell plus overhang."""
from math import asin, cos, pi, sin, tau

import bpy
from mathutils import Vector

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE, _batch

RADIUS = .84
HATCH_PITCH = .58
HATCH_OPEN = -2.12
CRASH_ROLL = -.25  # The start pose in scripts/buildings/crash_pod.gd.
FPS = 24
HEAT_STRENGTH = .95


def _clip(node, name, prop, keys):
	"""Mute the NLA strip so playback is optional and the state exports in its resting pose."""
	rest = getattr(node, prop)
	if not isinstance(rest, float):
		rest = rest.copy()
	# A shader socket's animation belongs to its node tree, while a transform owns its own.
	data = node.id_data.animation_data_create()
	data.action = bpy.data.actions.new(name + "_" + node.name)
	for frame, value in keys:
		setattr(node, prop, value)
		node.keyframe_insert(prop, frame=frame)
	track = data.nla_tracks.new()
	track.name = name
	track.strips.new(name, 0, data.action)
	data.action = None
	track.mute = True
	setattr(node, prop, rest)


def _shell(k, body, ivory, dark, crashed):
	"""Roll the hull inward at the hatch lip, ending in a closed, shaded cabin."""
	segments = 40
	lip_angle = asin(.35 / RADIUS)
	profile = [(.32, .40), (.32, .74), (.35, RADIUS * cos(lip_angle))]
	# Latitudes run from the hatch to the rear pole, in the inclined hatch frame.
	latitude_count = 21
	for step in range(1, latitude_count):
		angle = lip_angle + (pi - lip_angle) * step / latitude_count
		profile.append((RADIUS * sin(angle), RADIUS * cos(angle)))
	verts = [(r * cos(tau * i / segments), r * sin(tau * i / segments), z)
		for r, z in profile for i in range(segments)]
	verts.append((0, 0, -RADIUS))
	faces = [tuple(range(segments))]
	for row in range(len(profile) - 1):
		for i in range(segments):
			a = row * segments + i
			b = row * segments + (i + 1) % segments
			faces.append((a, a + segments, b + segments, b))
	last = (len(profile) - 1) * segments
	for i in range(segments):
		faces.append((last + i, len(verts) - 1, last + (i + 1) % segments))
	mesh = bpy.data.meshes.new("capsule")
	mesh.from_pydata(verts, [], faces)
	mesh.materials.append(dark)
	mesh.materials.append(ivory)
	for face in mesh.polygons:
		if face.index > 2 * segments:
			face.material_index = 1
			face.use_smooth = True
	hull = bpy.data.objects.new("hull", mesh)
	bpy.context.scene.collection.objects.link(hull)
	k.objs.append(hull)
	hull.parent = body
	hull.rotation_euler.x = pi / 2 - HATCH_PITCH
	# Keep the belly behind the shield, even at its centre.
	rotation = hull.rotation_euler.to_matrix()
	for vertex in mesh.vertices:
		point = rotation @ vertex.co
		if point.z < -.74:
			point.z = -.74
			vertex.co = rotation.transposed() @ point
	if crashed:
		# A broad inward dent on the starboard shoulder, clear of the door seal.
		impact = Vector((.66, .32, .41))
		for vertex in mesh.vertices:
			weight = max(0, 1 - (vertex.co - impact).length / .32)
			vertex.co *= 1 - .24 * weight
	mesh.update()
	return hull


def _hatch(k, hull, dark, trim, steel, crashed):
	# The hull's local Z points out of the doorway. Local Y is the hinge axis.
	k.torus("seal", .352, .044, (0, 0, .76), dark, parent=hull)
	k.cyl("hinge", .052, .29, (-.38, 0, .825), steel, rot=(pi / 2, 0, 0), seg=12, parent=hull)
	hinge = k.empty("anim_hatch", (-.38, 0, .825), hull)
	hinge.rotation_euler.y = HATCH_OPEN if crashed else 0
	_clip(hinge, "open_hatch", "rotation_euler", [(0, (0, 0, 0)), (FPS, (0, HATCH_OPEN, 0))])
	glass = k.finish("emit_pod_window", ((.008, .135, .16), .32, .04, .26))
	_batch(k, k.cyl("door", .359, .075, (.38, 0, 0), trim, parent=hinge),
		k.cyl("gasket", .283, .10, (.38, 0, 0), dark, parent=hinge),
		k.sphere("porthole", .246, (.38, 0, 0), glass, scale=(1, 1, .34), seg=24, parent=hinge))
	seat = k.box("seat", (.38, .41, .09), (0, -.025, .42), steel, parent=hull, bevel=.04)
	straps = []
	for x in (-.10, .10):
		straps.append(k.box("harness", (.058, .335, .05), (x, -.025, .47), trim,
			rot=(0, 0, -3 * x), parent=hull, bevel=.008))
	_batch(k, seat, *straps, k.box("buckle", (.16, .08, .055), (0, -.15, .495), dark, parent=hull))


def _beacons(k, body, steel, dark):
	k.empty("lamp_pod", (0, -.90, .29), body)
	for name, x, height, finish, pulse in (
		("nav", .41, .80, CYAN, 4), ("warn", -.41, 1.10, (*ORANGE, .85), 15)
	):
		k.cyl("mast", .026, height - .56, (x, .285, (height + .56) / 2), steel, seg=8, parent=body)
		k.cyl("socket", .069, .08, (x, .285, height), dark, seg=12, parent=body)
		lamp = k.empty("lamp_" + name, (x, .285, height + .04), body)
		k.sphere("lens_" + name, .065, (0, 0, 0), k.finish("emit_" + name, finish), seg=12, parent=lamp)
		# Scale the lamp about its socket so the mast stays fixed.
		dim, lit = (.08, .08, .08), (1, 1, 1)
		_clip(lamp, "blink", "scale", [(0, dim), (pulse, lit), (pulse + 4, dim), (FPS, dim)])


def _chute(k, body, ivory, dark, steel, trim, pristine):
	k.cyl("drogue_bay", .275, .13, (0, .035, .827), dark, seg=24, parent=body)
	chute = k.empty("anim_chute", (0, .035, .87), body)
	_clip(chute, "release_chute", "location", [(0, chute.location.copy()), (12, (0, .035, 1.07))])
	_batch(k, k.cyl("canister", .19, .27, (0, 0, -.075), steel, seg=16, parent=chute),
		k.cyl("cap", .24, .085, (0, 0, .046), ivory, seg=24, parent=chute),
		k.box("release", (.29, .085, .06), (0, 0, .09), trim, parent=chute))
	# Flank the canister, keeping the open hatch clear of both service covers.
	for angle in (0, pi):
		axis = Vector((cos(angle), sin(angle), 0))
		mount = k.empty("service_bay", axis * .48 + Vector((0, 0, .67)), body)
		mount.rotation_euler = (0, .62, angle)
		k.box("recess", (.36, .34, .095), (0, 0, 0), dark, parent=mount)
		if angle == 0 and not pristine:
			for y in (-.085, .085):
				k.box("cleat", (.22, .05, .06), (0, y, .06), steel, parent=mount)
		else:
			k.box("panel", (.32, .30, .065), (0, 0, .063), ivory, parent=mount)


def _heat_bands(k, body):
	"""Mask emission across each band, fading from a hot centre to cooler edges."""
	heat = k.mat("emit_heat", (.49, .19, .09), .62, emit=HEAT_STRENGTH)
	width = 32
	mask = bpy.data.images.new("heat_mask", width=width, height=1, alpha=False)
	pixels = []
	for i in range(width):
		glow = sin(pi * i / (width - 1)) ** 2
		pixels.extend((glow, .24 * glow ** 2, .025 * glow, 1))
	mask.pixels[:] = pixels
	mask.pack()
	texture = heat.node_tree.nodes.new("ShaderNodeTexImage")
	texture.image = mask
	shader = heat.node_tree.nodes["Principled BSDF"]
	heat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Emission Color"])
	_clip(shader.inputs["Emission Strength"], "heat_ramp", "default_value", [(0, 0.0), (FPS, HEAT_STRENGTH)])
	front = k.empty("heat_front", (0, 0, 0), body)
	bands = []
	for radius, depth in ((.57, -.759), (.359, -.816)):
		thickness = .045
		band = k.torus("hot_band", radius, thickness, (0, 0, depth), heat, parent=front)
		mesh = band.data
		uv = mesh.uv_layers.active or mesh.uv_layers.new()
		for loop in mesh.loops:
			# The mask spans the band diameter, independent of angle around the pod.
			r = mesh.vertices[loop.vertex_index].co.xy.length
			uv.data[loop.index].uv = (.5 + (r - radius) / (2 * thickness), .5)
		bands.append(band)
	_batch(k, *bands)
	# Roll the hot bands out through the shield so the brightest part appears last.
	_clip(front, "heat_ramp", "location", [(0, (0, 0, .14)), (FPS, (0, 0, 0))])


def _thrusters(k, body, dark, steel, trim, reentry, pristine):
	k.cyl("belt", .858, .16, (0, 0, -.15), trim, seg=40, parent=body)
	shield = steel if pristine else k.mat("scorched_tiles", (.34, .26, .22), .85)
	k.cyl("heat_shield", .54, .48, (0, 0, -.56), shield, r2=.81, seg=40, parent=body)
	ring = k.empty("anim_thruster_ring", (0, 0, -.33 if pristine else -.46), body)
	_clip(ring, "deploy_ring", "location", [(0, (0, 0, -.33)), (16, (0, 0, -.46))])
	parts = [k.cyl("collar", .79, .20, (0, 0, 0), dark, r2=.85, seg=40, parent=ring)]
	for i in range(6):
		a = tau * i / 6
		x, y = .715 * cos(a), .715 * sin(a)
		parts.append(k.cyl("bell", .137, .235, (x, y, -.075), steel, r2=.10, seg=12, parent=ring))
		parts.append(k.cyl("throat", .091, .052, (x, y, -.188), dark, seg=12, bevel=0, parent=ring))
	_batch(k, *parts)
	if reentry:
		_heat_bands(k, body)


def _scorch(k):
	# A vertex-alpha falloff keeps the terrain visible through the edge of the scorch.
	soil = k.mat("pod_scorch_ground", (.28, .21, .16), .95, alpha=.85)
	disc = k.cyl("scorch", 1.16, .04, (0, .1, .02), soil, r2=.72, seg=40, bevel=0)
	colors = disc.data.color_attributes.new(name="falloff", type="BYTE_COLOR", domain="POINT")
	for vertex in disc.data.vertices:
		colors.data[vertex.index].color = (1, 1, 1, 1 if vertex.co.z > 0 else 0)
	disc.data.color_attributes.active_color_index = 0


def build(k, state):
	pristine = state == "pod_pristine"
	crashed = state == "pod_crashed"
	bpy.context.scene.render.fps = FPS
	ivory = k.finish("pod_hull", IVORY)
	dark = k.finish("pod_frame", CHARCOAL)
	trim = k.finish("paint_pod_trim" if crashed else "pod_trim", ORANGE)
	steel = k.finish("pod_steel", BRUSHED)
	body = k.empty("capsule", (0, .1 if crashed else 0, .66 if crashed else RADIUS))
	if crashed:
		body.rotation_euler.y = CRASH_ROLL
		_scorch(k)
	hull = _shell(k, body, ivory, dark, crashed)
	_hatch(k, hull, dark, trim, steel, crashed)
	_beacons(k, body, steel, dark)
	_chute(k, body, ivory, dark, steel, trim, pristine)
	_thrusters(k, body, dark, steel, trim, state == "pod_reentry", pristine)
	# Batch fixed fittings into the body frame without swallowing pivots or lamp anchors.
	fixed = [o for o in k.objs if o.type == "MESH" and o.parent == body and o != hull]
	fixed += [o for o in k.objs if o.type == "MESH" and o.parent and o.parent.name.startswith("service_bay")]
	_batch(k, *fixed)
	for mount in [o for o in k.objs if o.name.startswith("service_bay")]:
		k.objs.remove(mount)
		bpy.data.objects.remove(mount, do_unlink=True)
	bpy.context.scene.frame_set(0)


def export(path):
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
		export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
		export_frame_range=False, export_vertex_color="ACTIVE", export_pointer_animation=True)
