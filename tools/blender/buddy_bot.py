"""Buddy bot (#303). Ground pivot, 0.6-cell span (0.882 m), 0.72 m deep, 0.96 m tall."""
from math import cos, pi, sin, tau

import bpy

from building_models import CHARCOAL, CYAN, IVORY, ORANGE, Kit, _batch

HALF_SPAN = 0.6 * 1.47 / 2
CENTER = 0.4
FPS = 24


def _shell(k):
	hull = k.finish("buddy_shell", IVORY)
	dark = k.finish("buddy_trim", CHARCOAL)
	orange = k.finish("buddy_orange", ORANGE)
	body = k.sphere("shell", 0.36, (0, 0, 0), hull, scale=(1, 0.94, 0.92), seg=20)
	for side in (-1, 1):
		for name, x, radius, depth, mat in (
			("socket", 0.339, 0.177, 0.086, dark),
			("ear", 0.39, 0.157, 0.06, orange),
			("cap", HALF_SPAN - 0.022, 0.105, 0.044, dark),
		):
			k.cyl(name, radius, depth, (side*x, 0, 0), mat, rot=(0, pi/2, 0), seg=16, bevel=0.007)
	k.cyl("thruster", 0.15, 0.08, (0, 0, -0.326), dark, r2=0.19, seg=16)
	k.sphere("jet", 0.12, (0, 0, -0.36), k.finish("jet_glow", CYAN), scale=(1, 1, 1/3), seg=12)
	k.cyl("collar", 0.078, 0.05, (0, 0, 0.33), dark, seg=12)
	k.cyl("mast", 0.021, 0.16, (0, 0, 0.418), dark, seg=10, bevel=0)
	k.sphere("beacon", 0.06, (0, 0, 0.50), orange, seg=12)
	# Tilt the face towards the elevated gameplay camera.
	tilt = -pi/8
	for name, width, height, distance, mat in (
		("rim", 0.55, 0.36, 0.262, hull), ("display", 0.49, 0.30, 0.29, dark),
	):
		panel = k.box(name, (width, 0.16, height), (0, -distance*cos(tilt), -distance*sin(tilt)),
			mat, rot=(tilt, 0, 0), bevel=0.05)
		panel.modifiers["bevel"].width = 0.078
	_batch(k, body, *k.objs[1:])
	return body, tilt


def _eyes(k, tilt, parent):
	# A single pair of arches rolls over about its horizontal axis for the worried pose.
	light = k.finish("emit_visor", CYAN)
	parts = []
	for x in (-0.098, 0.098):
		points = [(x + 0.053*cos(i*pi/6), 0, 0.054*sin(i*pi/6) - 0.027) for i in range(7)]
		for a, b in zip(points, points[1:]):
			parts.append(k.beam("stroke", a, b, 0.02, light))
		for p in points:
			parts.append(k.sphere("joint", 0.02, p, light, seg=8))
	# Use a sphere as the anchor so the joined mesh has no beam rotation.
	anchor = parts.pop()
	_batch(k, anchor, *parts)
	eyes = anchor
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	eyes.name = "emit_visor"
	mount = k.empty("display_mount", (0, -0.378*cos(tilt), -0.378*sin(tilt)), parent)
	mount.rotation_euler.x = tilt
	eyes.parent = mount
	return eyes


def _animate(bob, eyes):
	scene = bpy.context.scene
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, 2*FPS
	for clip, frames in (("happy", 2*FPS), ("shiver", FPS)):
		for obj in (bob, eyes):
			obj.animation_data_create().action = bpy.data.actions.new(clip + "_" + obj.name)
		for frame in range(frames + 1):
			phase = tau * frame / frames
			cold = clip == "shiver"
			bob.location.z = CENTER + (0.02 if cold else 0.075) * (1 - cos(phase))
			bob.rotation_euler = (0.16 if cold else 0, 0.09*sin(6*phase if cold else phase), 0)
			# Keep a small animated nod so glTF retains both expression tracks.
			eyes.rotation_euler.x = (pi if cold else 0) + 0.08*sin(phase)
			bob.keyframe_insert("location", frame=frame)
			for obj in (bob, eyes):
				obj.keyframe_insert("rotation_euler", frame=frame)
		for obj in (bob, eyes):
			data = obj.animation_data
			track = data.nla_tracks.new()
			track.name = clip
			track.strips.new(clip, 0, data.action)
			data.action = None
			track.mute = True
	eyes.rotation_euler.x = 0
	bob.rotation_euler = (0, 0, 0)
	scene.frame_set(0)


def export(path):
	k = Kit()
	body, tilt = _shell(k)
	bob = k.empty("anim_bob", (0, 0, CENTER), k.empty("buddy_bot", (0, 0, 0)))
	body.parent = bob
	_animate(bob, _eyes(k, tilt, bob))
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
		export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
		export_frame_range=False, export_optimize_animation_size=False)
