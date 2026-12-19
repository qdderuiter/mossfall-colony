"""Luminant Hart rest pivots and in-place cycles. Blender metres, -Y forward."""
from math import cos, sin, tau, pi, sqrt, radians

import bpy
from mathutils import Euler, Vector

FPS = 30
SECONDS = {"idle": 5, "curious": 4, "grazing": 8, "walk": 1.2, "alert": 3, "gallop": 0.8, "rest": 6}
SIDES = {"r": -1, "l": 1}
# Travel per loop (m), contact fraction and maximum clearance (m).
GAITS = {"walk": (1.6, 0.59, 0.22), "gallop": (4.0, 0.25, 0.53)}
ROOT = Vector((0, 0, 2.2))
ANKLE = 0.22


def neck(side):
	return [Vector((side * x, y, z)) for x, y, z in
		[(0.27, -0.91, 2.32), (0.59, -1.17, 3.11), (0.83, -1.32, 3.94)]]


def leg(side, front):
	profile = [(-0.89, 2.23), (-0.71, 1.54), (-1.04, 0.98), (-1.22, ANKLE)] if front else [
		(0.97, 2.26), (0.70, 1.58), (1.18, 1.00), (1.22, ANKLE)]
	return [Vector((side * x, y, z)) for x, (y, z) in zip((0.39, 0.43, 0.46, 0.5), profile)]


def joints():
	yield "body", None, ROOT
	yield "tail", "body", Vector((0, 1.39, 2.49))
	for suffix, side in SIDES.items():
		base, bend, poll = neck(side)
		yield "neck_" + suffix, "body", base
		yield "nape_" + suffix, "neck_" + suffix, bend
		yield "head_" + suffix, "nape_" + suffix, poll
		for ear, sign in SIDES.items():
			yield f"ear_{suffix}_{ear}", "head_" + suffix, poll + Vector((sign * 0.17, 0.055, 0.08))
		for pair in ("front", "rear"):
			parent = "body"
			for part, pivot in zip(("upper", "middle", "lower", "hoof"), leg(side, pair == "front")):
				name = f"{part}_{pair}_{suffix}"
				yield name, parent, pivot
				parent = name


def armature():
	data = bpy.data.armatures.new("hart")
	rig = bpy.data.objects.new("luminant_hart", data)
	bpy.context.scene.collection.objects.link(rig)
	bpy.context.view_layer.objects.active = rig
	rig.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	for name, parent, pivot in joints():
		bone = data.edit_bones.new("anim_" + name)
		bone.head = pivot
		# Parallel rest axes let us bake the difference between adjacent world rotations.
		bone.tail = pivot + Vector((0, 0.1, 0))
		if parent:
			bone.parent = data.edit_bones["anim_" + parent]
	bpy.ops.object.mode_set(mode="OBJECT")
	return rig


def turn(pitch=0, roll=0, yaw=0):
	return Euler(tuple(map(radians, (pitch, roll, yaw)))).to_quaternion()


def _step(clip, phase, front, side):
	if clip == "rest":
		return (0.65 if front else -0.65), 0, (73 if front else -90)
	if clip not in GAITS:
		return 0, 0, 0
	stride, contact, clearance = GAITS[clip]
	# Four evenly spaced contacts at a walk. At speed the hind pair leads the fore pair.
	offset = (0.25 * front + 0.5 * (side > 0)) if clip == "walk" else (0.39 * front + 0.12 * (side > 0))
	t = (phase - offset + 0.5) % 1 - 0.5
	if abs(t) <= contact / 2:
		return stride * t, 0, 0
	u = ((t % 1) - contact / 2) / (1 - contact)
	# Hermite return matches ground speed on either side of the swing.
	travel = stride * (contact / 2 + (1 - contact) * u - u*u*(3 - 2*u))
	return travel, clearance * sin(pi*u)**2, 24 * sin(tau*u)


def _legs(pose, clip, phase, shift, suffix, side):
	for pair in ("front", "rear"):
		front = pair == "front"
		hip, knee, hock, foot = leg(side, front)
		travel, lift, swing = _step(clip, phase, front, side)
		target = foot + Vector((0, travel, lift))
		start = hip + shift
		# Aim the cannon back towards the hip at full extension. Solve the other
		# two links in the sagittal plane, preserving the elbow/stifle bend direction.
		pitch = swing if clip == "rest" else swing + 34 * travel
		lower = turn(pitch)
		span = target - lower @ (foot - hock) - start
		a, b = (knee - hip).length, (hock - knee).length
		if span.length > a + b:
			lower = (foot - hock).rotation_difference(target - start)
			span = target - lower @ (foot - hock) - start
		axis = span.normalized()
		pole = Vector((0, 1 if front else -1, 0))
		out = (pole - axis * pole.dot(axis)).normalized()
		along = (a*a - b*b + span.length_squared) / (2 * span.length)
		bend = axis * along + out * sqrt(max(0, a*a - along*along))
		key = "_" + pair + "_" + suffix
		pose["upper" + key] = (knee - hip).rotation_difference(bend)
		pose["middle" + key] = (hock - knee).rotation_difference(span - bend)
		pose["lower" + key] = lower
		# Pitch must ease out as quickly as clearance, or the toe digs in near touchdown.
		pose["hoof" + key] = turn(swing * 0.65 * lift / GAITS[clip][2] if lift else 0)


def _look(pose, clip, phase, suffix, side):
	t = phase * tau
	wave = sin(t + side)
	tilt = (1 - cos(t)) / 2
	bow = 4 + 2 * wave
	pitch, roll, yaw = -6 + 4*wave, 2*wave, side * 12 + 8*sin(t)
	if side > 0:
		bow += 16
		pitch, roll, yaw = 12 + 5*wave, 12 + 4*wave, 26 + 9*sin(t)
	if clip == "grazing":
		if side > 0:
			# Ease in, browse for half the loop, then return to the idle pose.
			feed = 0.5 - 0.5 * cos(pi * min(1, phase*4, (1-phase)*4))
			bow += (114 + 2*sin(4*t)) * feed
			pitch += (49 + 4*sin(5*t)) * feed
			roll *= 1 - feed
			yaw -= 18 * feed
		else:
			yaw += 34 * tilt
			pitch += 15 * tilt
	elif clip == "curious":
		bow += (24 if side < 0 else 8) * tilt
		roll += side * 19 * tilt
		yaw -= side * 22 * tilt
	elif clip == "alert":
		bow *= 1 - tilt
		pitch -= 14 * tilt
		yaw += (22 if side < 0 else -22) * tilt
	elif clip in GAITS:
		bow += (26 if clip == "gallop" else 6) + 5*sin(t)
		pitch += 7 * cos(t)
	elif clip == "rest":
		bow += 21
		pitch += 17
	pose["neck_" + suffix] = turn(bow, side * 2)
	pose["nape_" + suffix] = turn(bow * 1.04, side * 2)
	pose["head_" + suffix] = turn(pitch, roll, yaw)
	for ear, sign in SIDES.items():
		flick = max(0, cos(3*t + side + sign*2))**12
		pose[f"ear_{suffix}_{ear}"] = pose["head_" + suffix] @ turn(
			0, sign * (6*wave - 21*flick), sign * (9*sin(2*t + sign) - 25*flick))


def _pose(clip, phase):
	t = tau * phase
	shift = Vector((0, 0, 0.016 * sin(t)))
	if clip == "rest":
		shift.z -= 1.22
	elif clip == "walk":
		shift = Vector((0.045*sin(t), 0, -0.08 + 0.035*cos(2*t)))
	elif clip == "gallop":
		shift.z = -0.16 - 0.14*cos(t - 1.5)
	pose = {"body": turn(), "tail": turn(-6*cos(2*t), 0, 17*sin(t))}
	for suffix, side in SIDES.items():
		_legs(pose, clip, phase, shift, suffix, side)
		_look(pose, clip, phase, suffix, side)
	return shift, pose


def animate(rig):
	scene = bpy.context.scene
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, int(max(SECONDS.values()) * FPS)
	ad = rig.animation_data_create()
	for clip, seconds in SECONDS.items():
		frames = round(seconds * FPS)
		ad.action = bpy.data.actions.new(clip)
		for frame in range(frames + 1):
			shift, pose = _pose(clip, (frame % frames) / frames)
			body = rig.pose.bones["anim_body"]
			body.location = shift
			body.keyframe_insert("location", frame=frame)
			for name, rotation in pose.items():
				bone = rig.pose.bones["anim_" + name]
				parent = pose[bone.parent.name.removeprefix("anim_")] if bone.parent else turn()
				bone.rotation_quaternion = parent.inverted() @ rotation
				bone.keyframe_insert("rotation_quaternion", frame=frame)
		track = ad.nla_tracks.new()
		track.name = clip
		track.strips.new(clip, 0, ad.action)
		ad.action = None
		track.mute = True
	scene.frame_set(0)
