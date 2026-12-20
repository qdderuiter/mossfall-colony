"""#303 hovering companion. Resting envelope 0.882 x 0.72 x 0.96 m, ground pivot, front -Y."""
from math import cos, pi, sin, tau

import bpy

from building_models import CHARCOAL, CYAN, IVORY, ORANGE, Kit, _batch

SPAN = 0.6 * 1.47  # cell width in metres
REST_HEIGHT = 0.40
FACE_PITCH = -pi / 8  # tip the screen toward the elevated camera
FPS = 24
SHIVER_CYCLES = 6


def _face_center(distance):
	return (0, -distance * cos(FACE_PITCH), -distance * sin(FACE_PITCH))


def _chassis(k):
	paint = k.finish("buddy_ivory", IVORY)
	trim = k.finish("buddy_slate", CHARCOAL)
	safety = k.finish("buddy_orange", ORANGE)
	body = k.sphere("chassis", 0.36, (0, 0, 0), paint, scale=(1, 0.94, 0.93), seg=20)
	for side in (-1, 1):
		for name, x, radius, depth, material in (
			("housing", 0.338, 0.18, 0.09, trim),
			("ear_band", 0.39, 0.158, 0.06, safety),
			("ear_pad", (SPAN - 0.044) / 2, 0.105, 0.044, trim),
		):
			k.cyl(name, radius, depth, (side * x, 0, 0), material, rot=(0, pi / 2, 0), seg=16, bevel=0.007)
	k.cyl("nozzle", 0.143, 0.085, (0, 0, -0.32), trim, r2=0.19, seg=16)
	k.sphere("hover_light", 0.125, (0, 0, -0.35), k.finish("jet", CYAN), scale=(1, 1, 0.4), seg=16)
	k.cyl("mast_base", 0.08, 0.05, (0, 0, 0.33), trim, seg=12)
	k.beam("antenna", (0, 0, 0.34), (0, 0.055, 0.50), 0.022, trim)
	k.sphere("beacon", 0.06, (0, 0.055, 0.50), safety, seg=12)
	for name, width, height, distance, material in (
		("bezel", 0.55, 0.37, 0.26, paint),
		("screen", 0.49, 0.31, 0.29, trim),
	):
		panel = k.box(name, (width, 0.16, height), _face_center(distance), material, rot=(FACE_PITCH, 0, 0))
		# Nearly half the panel depth gives a pill-shaped edge around the display.
		panel.modifiers["bevel"].width = 0.078
	_batch(k, body, *k.objs[1:])
	return body


def _visor(k, bob):
	# Two half hoops share a pivot so a half turn changes smiles into worried eyes.
	light = k.finish("emit_visor", CYAN)
	parts = []
	steps = 8
	for x in (-0.10, 0.10):
		points = [(x + 0.055 * cos(pi * i / steps), 0, 0.053 * sin(pi * i / steps) - 0.026)
			for i in range(steps + 1)]
		for a, b in zip(points, points[1:]):
			parts.append(k.beam("arc", a, b, 0.02, light))
		for point in points:
			parts.append(k.sphere("round", 0.02, point, light, seg=8))
	eyes = parts.pop()
	_batch(k, eyes, *parts)
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	eyes.name = "emit_visor"
	mount = k.empty("display_mount", _face_center(0.38), bob)
	mount.rotation_euler.x = FACE_PITCH
	eyes.parent = mount
	return eyes


def _pose(bob, eyes, clip, duration):
	cold = clip == "shiver"
	for obj in (bob, eyes):
		obj.animation_data_create().action = bpy.data.actions.new(clip + "_" + obj.name)
	for frame in range(duration + 1):
		phase = tau * frame / duration
		bob.location.z = REST_HEIGHT + (0.025 if cold else 0.08) * (1 - cos(phase))
		bob.rotation_euler.x = 0.16 if cold else 0
		bob.rotation_euler.y = 0.09 * sin(phase * (SHIVER_CYCLES if cold else 1))
		eyes.rotation_euler.x = (pi if cold else 0) + 0.08 * sin(phase)
		bob.keyframe_insert("location", frame=frame)
		for obj in (bob, eyes):
			obj.keyframe_insert("rotation_euler", frame=frame)
	# glTF combines identically named NLA tracks into one playable clip.
	for obj in (bob, eyes):
		data = obj.animation_data
		track = data.nla_tracks.new()
		track.name = clip
		track.strips.new(clip, 0, data.action)
		data.action = None
		track.mute = True


def export(path):
	k = Kit()
	body = _chassis(k)
	bob = k.empty("anim_bob", (0, 0, REST_HEIGHT), k.empty("buddy_bot", (0, 0, 0)))
	body.parent = bob
	eyes = _visor(k, bob)
	scene = bpy.context.scene
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, 2 * FPS
	_pose(bob, eyes, "happy", 2 * FPS)
	_pose(bob, eyes, "shiver", FPS)
	eyes.rotation_euler.x = 0
	bob.rotation_euler = (0, 0, 0)
	scene.frame_set(0)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
		export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
		export_frame_range=False, export_optimize_animation_size=False)
