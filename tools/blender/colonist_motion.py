"""Bake in-place cycles on the explorer armature. Positions are metres, forward is -Y."""
from math import cos, sin, tau, pi, sqrt

import bpy
from mathutils import Euler, Matrix, Vector

FPS = 60
WALK_FRAMES = 24
SETTLER_CYCLES = {
	"idle_a": 240, "idle_b": 210, "sleep": 240, "eat": 150, "garden": 180,
	"carry": 144, "sit": 180, "wave": 120, "cheer": 108,
}
# The same idle and stride with the pick in both hands. The empty-handed clips stay for settlers and busy hands.
CARRY_CYCLES = {"idle_pick": 144, "walk_pick": WALK_FRAMES}
CYCLES = {"idle": 144, "walk": WALK_FRAMES, "mine": 48, **CARRY_CYCLES, **SETTLER_CYCLES}
# Player.SPEED in px/s, Space.PX_TO_M in metres/px. Test the imported track against both.
STRIDE = 240 * (1.47 / 64) * WALK_FRAMES / FPS
CONTACT = 0.40  # fraction of one stride with each boot fixed in world space
WEIGHT_SHIFT = 0.035  # metres toward the supporting boot at mid-stance
STANCE_DROP = 0.068  # metres below rest at mid-stance
STRIDE_DROP = 0.165  # preserve hip height at full leg extension
ARM_LAG = tau / WALK_FRAMES  # the forearm trails the shoulder by one baked frame
STRIKE = 0.52  # PickSwing.STRIKE, the pick leaves the top of the wind-up
IMPACT = 5.5 / 8  # Player.SWING_IMPACT
SIDES = {"r": -1, "l": 1}
ANKLE = 0.125
LEG = 0.42  # hip to knee and knee to ankle
ARM = 0.345  # shoulder to elbow and elbow to palm
HIP = ANKLE + 2 * LEG
SEATED_HIP = 0.49 + 0.142  # bench top plus depth below the pelvis pivot in colonist_model
PACK_DEPTH = 0.411  # the explorer rests on the backpack vents
SLEEP_HIP = 0.235  # clothed settlers lie directly on their backs
BOX_HALF_GRIP = 0.30  # metres to either side of the crate centre
REST_DROP = 0.017  # keep the knees slightly flexed
CHEER_DIP = 0.13  # metres of compression before the rebound
HIP_OFFSET = 0.129
SHOULDER_OFFSET = 0.303
PELVIS = Vector((0, 0, HIP))
SHOULDER = 0.455  # above pelvis
HELMET = 0.765
GRIP_SPACING = 0.265
CARRY_NOD = 0.03  # radians the carried pick dips
HEAD_DISTANCE = 0.83  # metres along the shaft from the rear hand
BLADE_SPAN = 0.265
BLADE_ROOT = 0.0525
SWEEP = 0.31  # metres back toward the grip per metre of blade
DOWN = Vector((0, 0, -1))
UP = -DOWN


def joints():
	"""Bone, parent, rest pivot. Attachment bones inherit the animated part's transform."""
	yield "anim_pelvis", None, PELVIS
	yield "anim_chest", "anim_pelvis", PELVIS
	yield "anim_head", "anim_chest", PELVIS + UP * HELMET
	yield "socket_backpack", "anim_chest", PELVIS + Vector((0, 0.165, 0.32))
	yield "lamp_chest", "anim_chest", PELVIS + Vector((-0.06, -0.216, 0.34))
	for suffix, side in SIDES.items():
		hip = Vector((side * HIP_OFFSET, 0, HIP))
		shoulder = Vector((side * SHOULDER_OFFSET, 0, HIP + SHOULDER))
		yield "anim_thigh_" + suffix, "anim_pelvis", hip
		yield "anim_shin_" + suffix, "anim_thigh_" + suffix, hip + DOWN * LEG
		yield "anim_boot_" + suffix, "anim_shin_" + suffix, hip + DOWN * (2 * LEG)
		yield "socket_boot_" + suffix, "anim_boot_" + suffix, hip + DOWN * HIP
		yield "anim_arm_" + suffix, "anim_chest", shoulder
		yield "anim_sleeve_" + suffix, "anim_arm_" + suffix, shoulder + DOWN * ARM
		yield "anim_glove_" + suffix, "anim_sleeve_" + suffix, shoulder + DOWN * (2 * ARM)
	grip = Vector((-SHOULDER_OFFSET, 0, HIP + SHOULDER - 2 * ARM))
	yield "socket_hand_tool", "anim_glove_r", grip
	yield "anim_pick", "socket_hand_tool", grip
	yield "socket_pick_tip", "anim_pick", grip + Vector((0, -BLADE_ROOT - BLADE_SPAN, HEAD_DISTANCE - BLADE_SPAN * SWEEP))


def armature():
	data = bpy.data.armatures.new("explorer")
	rig = bpy.data.objects.new("colonist", data)
	bpy.context.scene.collection.objects.link(rig)
	bpy.context.view_layer.objects.active = rig
	rig.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	for name, parent, pivot in joints():
		bone = data.edit_bones.new(name)
		bone.head = pivot - PELVIS
		# Parallel rest axes let each baked rotation be relative to the parent directly.
		bone.tail = bone.head + Vector((0, 0.08, 0))
		if parent:
			bone.parent = data.edit_bones[parent]
	bpy.ops.object.mode_set(mode="OBJECT")
	return rig


def _rotation(x=0, y=0, z=0):
	return Euler((x, y, z)).to_quaternion()


def _bend(start, end, pole, length):
	"""Two equal links meet on the perpendicular bisector, toward the knee/elbow pole."""
	span = end - start
	axis = span.normalized()
	out = (pole - axis * pole.dot(axis)).normalized()
	height = sqrt(max(0, length ** 2 - span.length_squared / 4))
	joint = (start + end) / 2 + out * height
	return DOWN.rotation_difference(joint - start), DOWN.rotation_difference(end - joint)


def _step(phase):
	"""Return ankle travel, lift and pitch. The passing pose starts the cycle close to idle."""
	t = (phase + 0.5) % 1 - 0.5
	if abs(t) <= CONTACT / 2:
		return STRIDE * t, 0, 0
	# Cubic Hermite return stroke matches the belt speed at both ends of contact.
	u = ((t % 1) - CONTACT / 2) / (1 - CONTACT)
	y = STRIDE * (CONTACT / 2 + (1 - CONTACT) * u - u * u * (3 - 2 * u))
	lift = sin(pi * u) ** 2
	return y, 0.19 * lift, lift * (0.32 + 0.5 * sin(tau * u))


def _smooth(t):
	return t * t * (3 - 2 * t)


def _accelerate(t):
	"""Reach full speed at the end, so the pick doesn't brake before it bites."""
	return t ** 2.4


class Hold:
	"""Rear hand and handle angles, with the torso that supports them."""
	FIELDS = ("elevation", "tilt", "across", "depth", "height", "pitch", "twist", "drop")

	def __init__(self, *values):
		self.values = values
		for name, value in zip(self.FIELDS, values):
			setattr(self, name, value)

	def mix(self, other, t):
		return Hold(*[a + (b - a) * t for a, b in zip(self.values, other.values)])

	def grip(self):
		return Vector((self.across, -self.depth, self.height))

	def tool(self):
		# Tilt across the body so the leading hand closes around the same handle.
		return _rotation(pi / 2 - self.elevation) @ _rotation(y=self.tilt)


# Radians: elevation (above the horizon), tilt (towards the left shoulder), pitch, twist. The rest are metres.
#            elev   tilt  across depth height pitch  twist  drop
CARRY = Hold(1.19, 0.93, -0.23, 0.34, 1.05, 0.018, 0.00, REST_DROP)
READY = Hold(0.62, 0.40, -0.13, 0.41, 1.03, 0.10, -0.06, 0.045)
RAISED = Hold(1.72, 0.36, -0.07, 0.44, 1.36, -0.10, 0.20, 0.022)
COILED = Hold(1.86, 0.38, -0.06, 0.42, 1.38, -0.13, 0.25, 0.030)
STRUCK = Hold(-0.42, 0.34, -0.14, 0.45, 0.90, 0.42, -0.35, 0.145)
BITTEN = Hold(-0.38, 0.34, -0.14, 0.445, 0.905, 0.41, -0.34, 0.150)


def _swing(phase):
	"""A deliberate wind-up, quick strike and slower recovery. Both palms follow one shaft."""
	keys = [(0, READY, None), (0.40, RAISED, _smooth), (STRIKE, COILED, _smooth),
			(IMPACT, STRUCK, _accelerate), (0.77, BITTEN, _smooth), (1, READY, _smooth)]
	for (start, a, _), (end, b, ease) in zip(keys, keys[1:]):
		if phase <= end:
			return a.mix(b, ease((phase - start) / (end - start)))


def _fist(haft, forearm):
	"""Close the glove around the haft: thumb side towards the pick head, wrist towards the elbow."""
	wrist = (haft * forearm.dot(haft) - forearm).normalized()
	return Matrix((wrist.cross(haft), -haft, wrist)).transposed().to_quaternion()


def _settler_body(clip, phase, pelvis, sleep_height):
	"""World-space torso poses. Keep the stance centred over the same boot sockets as idle."""
	beat = tau * phase
	lift = sin(pi * phase) ** 2
	if clip == "idle_a":
		# The eyes lead the shoulders as weight transfers from one leg to the other.
		sway = sin(beat)
		pelvis.x += WEIGHT_SHIFT * sway
		chest = _rotation(0.02, -0.07 * sway, 0.14 * sway)
		return pelvis, chest, _rotation(-0.09 * lift, 0, 0.62 * sin(beat + 0.3))
	if clip == "idle_b":
		return pelvis, _rotation(0.13 * lift, 0, -0.12 * lift), _rotation(0.49 * lift, 0, -0.33 * lift)
	if clip == "sleep":
		# Recline behind the planted heels, with the head turned and a slow rise of the chest.
		pelvis.y, pelvis.z = 0.50, sleep_height
		return pelvis, _rotation(-pi / 2 + 0.025 * lift), _rotation(-1.42, 0.36 + 0.055 * sin(beat))
	if clip == "eat":
		# Look down at the cupped hand, then nod into the bite.
		return pelvis, _rotation(0.10 - 0.08 * lift), _rotation(0.46 - 0.37 * lift + 0.09 * lift ** 8)
	if clip == "garden":
		# Sit back into the heels to counterbalance the forward reach.
		pelvis.y = 0.12 + 0.18 * lift
		pelvis.z = 0.81 - 0.25 * lift
		return pelvis, _rotation(0.38 + 0.83 * lift, 0, -0.14 * lift), _rotation(0.74 + 0.64 * lift)
	if clip == "carry":
		pelvis.y = 0.05
		pelvis.z -= 0.04 * lift
		return pelvis, _rotation(-0.09 + 0.05 * lift), _rotation(0.16 * lift)
	if clip == "sit":
		# Move the hips back a thigh length, keeping the shins upright and the boots at rest.
		pelvis.y, pelvis.z = LEG, SEATED_HIP
		return pelvis, _rotation(0.13 + 0.05 * lift), _rotation(0.09 * lift, 0, 0.29 * sin(beat))
	if clip == "wave":
		return pelvis, _rotation(0, 0.1 * lift, -0.11 * lift), _rotation(0, 0.16 * lift, -0.24 * lift)
	# Compress at the knees before throwing both fists up, then rebound once.
	dip = sin(beat) ** 2
	pelvis.z = HIP - REST_DROP - CHEER_DIP * dip
	return pelvis, _rotation(0.24 * dip - 0.08 * lift), _rotation(0.18 * dip - 0.29 * lift)


def _settler_arm(clip, phase, side, shoulder, pelvis, chest):
	beat = tau * phase
	lift = sin(pi * phase) ** 2
	arm = _rotation(0.15, -side * 0.13)
	sleeve = _rotation(-0.17 - 0.07 * lift, -side * 0.15)
	if clip == "idle_a":
		arm = _rotation(0.14 - side * 0.18 * sin(beat), -side * 0.16)
	elif clip == "idle_b" and side < 0:
		# Raise the right cuff into the line of sight, then turn it inward.
		arm = _rotation(0.15 - 0.74 * lift, 0.13)
		sleeve = _rotation(-0.17 - 2.08 * lift, 0.15, 0.58 * lift)
	elif clip == "sleep":
		# Rest both hands across the abdomen, elbows splayed out on either side.
		hand = pelvis + chest @ Vector((side * 0.105, -0.26, 0.20 + side * 0.04))
		return _bend(shoulder, hand, Vector((side, -0.5, -1)), ARM)
	elif clip == "eat":
		hand = pelvis + Vector((side * 0.105, -0.40, 0.19))
		if side < 0:
			# Raise the right hand from the left palm to the mouth, pausing for a bite.
			bite = _smooth(lift)
			hand += Vector((0.07 * bite, 0.12 * bite - 0.08 * sin(pi * bite), 0.09 + 0.34 * bite))
		return _bend(shoulder, hand, Vector((side, 0, -1)), ARM)
	elif clip == "garden":
		# Brace with the left arm while the right presses the soil.
		arm = _rotation(-0.42, -side * 0.22)
		sleeve = _rotation(-1.36 + (0.96 if side < 0 else 0.38) * lift, 0, -side * 0.35)
	elif clip == "carry":
		# The load stays level as the knees flex. Its centre is midway between the grips.
		hand = pelvis + Vector((side * BOX_HALF_GRIP, -0.53, 0.12 + 0.09 * lift))
		return _bend(shoulder, hand, Vector((side, 0, -1)), ARM)
	elif clip == "sit":
		arm = _rotation(-0.23, -side * 0.14)
		sleeve = _rotation(-1.49, 0, -side * 0.49)
	elif clip == "wave" and side < 0:
		# Hold the elbow high while the forearm sweeps twice across the greeting.
		raise_arm = 1 - (1 - lift) ** 4
		arm = _rotation(0.15 - 0.47 * raise_arm, 0.13 + 1.65 * raise_arm)
		sleeve = _rotation(-0.18, 0.15 + raise_arm * (2.91 + 0.48 * sin(4 * beat)))
	elif clip == "cheer":
		# Stagger the fists slightly and let the forearms lead out of the crouch.
		punch = sin(pi * (phase + side * 0.022)) ** 6
		arm = _rotation(0.15 - 0.51 * lift, -side * (0.16 + 2.06 * punch))
		sleeve = _rotation(-0.17 - 1.29 * (lift - punch), -side * (0.15 + 2.79 * punch))
	return arm, sleeve


def _pose(clip, phase, sleep_height):
	walk = clip in ("walk", "walk_pick")
	mining = clip == "mine"
	carrying = clip in CARRY_CYCLES
	breath = 1 - cos(tau * phase)
	stride = sin(tau * phase) if walk else 0
	pitch = 0.095 if walk else 0.018
	drop = STANCE_DROP + (STRIDE_DROP - STANCE_DROP) * stride ** 2 if walk else REST_DROP + 0.006 * breath
	twist = -0.095 * stride
	hold = _swing(phase) if mining else CARRY
	if mining:
		pitch, twist, drop = hold.pitch, hold.twist, hold.drop
	pelvis = PELVIS - UP * drop
	if walk:
		pelvis.x -= WEIGHT_SHIFT * cos(tau * phase)
	if clip in SETTLER_CYCLES:
		pelvis, chest, head = _settler_body(clip, phase, pelvis, sleep_height)
	else:
		chest = _rotation(pitch, 0, twist)
		head = _rotation(pitch * 0.55, 0, 0.035 * stride)
	pose = {"anim_pelvis": _rotation(), "anim_chest": chest, "anim_head": head}
	if clip == "sleep":
		pose["anim_pelvis"] = _rotation(-pi / 2)
	grip, tool = hold.grip(), hold.tool()
	if carrying:
		# The hands ride on the torso, and the heavy end nods with each breath or step.
		nod = CARRY_NOD * (cos(2 * tau * phase) if walk else 0.5 * breath)
		grip = pelvis + chest @ (grip - PELVIS)
		tool = chest @ _rotation(nod) @ tool
	for suffix, side in SIDES.items():
		hip = pelvis + Vector((side * HIP_OFFSET, 0, 0))
		y, lift, toe = _step(phase + (0.5 if side > 0 else 0)) if walk else (0, 0, 0)
		if mining:
			y = -side * 0.156
		# Plant in model space so the new hip sway doesn't drag the supporting foot.
		ankle = Vector((side * (HIP_OFFSET + (0.07 if mining else 0.012)), y, ANKLE + lift))
		# Lying down, the knees point up instead of forward so the shins meet the boot cuffs.
		knee = UP if clip == "sleep" else Vector((side * 0.13, -1, 0))
		thigh, shin = _bend(hip, ankle, knee, LEG)
		# Rotation-only limb chains conserve link lengths. Only the root needs translation keys.
		pose["anim_thigh_" + suffix] = thigh
		pose["anim_shin_" + suffix] = shin
		pose["anim_boot_" + suffix] = _rotation(toe, 0, side * 0.08)

		shoulder = pelvis + chest @ Vector((side * SHOULDER_OFFSET, 0, SHOULDER))
		glove = None
		if mining or carrying:
			haft = tool @ UP
			hand = grip if side < 0 else grip + haft * GRIP_SPACING
			# The rear elbow swings wide, so the butt of the handle passes the cuff.
			pole = Vector((side, 0, -0.1)) if side < 0 else Vector((side, 0.32, -0.85))
			arm, sleeve = _bend(shoulder, hand, pole, ARM)
			glove = _fist(haft, sleeve @ DOWN)
		elif clip in SETTLER_CYCLES:
			arm, sleeve = _settler_arm(clip, phase, side, shoulder, pelvis, chest)
		else:
			swing = side * stride
			follow = side * sin(tau * phase - ARM_LAG) if walk else 0
			arm = _rotation(0.15 + 0.65 * swing, -side * 0.13)
			sleeve = _rotation(-0.17 + 0.75 * follow - (0.32 if walk else 0.018 * breath), -side * 0.15)
		pose["anim_arm_" + suffix] = arm
		pose["anim_sleeve_" + suffix] = sleeve
		pose["anim_glove_" + suffix] = glove or sleeve
	pose["socket_hand_tool"] = tool if mining or carrying else pose["anim_glove_r"]
	return pelvis, pose


def animate(rig, *, has_backpack):
	scene = bpy.context.scene
	sleep_height = PACK_DEPTH if has_backpack else SLEEP_HIP
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, max(CYCLES.values())
	ad = rig.animation_data_create()
	for clip, frames in CYCLES.items():
		ad.action = bpy.data.actions.new(clip)
		for frame in range(frames + 1):
			pelvis, pose = _pose(clip, (frame % frames) / frames, sleep_height)
			root = rig.pose.bones["anim_pelvis"]
			root.location = pelvis - PELVIS
			root.keyframe_insert("location", frame=frame)
			for name, rotation in pose.items():
				bone = rig.pose.bones[name]
				parent = pose[bone.parent.name] if bone.parent else _rotation()
				bone.rotation_quaternion = parent.inverted() @ rotation
				bone.keyframe_insert("rotation_quaternion", frame=frame)
			# Settlers play idle/walk without toggling pick_* visibility.
			pick = rig.pose.bones["anim_pick"]
			pick.scale = (1.0 if clip == "mine" or clip in CARRY_CYCLES else 0.001,) * 3
			pick.keyframe_insert("scale", frame=frame)
		track = ad.nla_tracks.new()
		track.name = clip
		track.strips.new(clip, 0, ad.action)
		ad.action = None
		track.mute = True
	scene.frame_set(0)
