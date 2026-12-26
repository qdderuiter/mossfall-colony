"""Glimmerstag and Fawn (#316): low-poly shy roe deer with frosted-mint antlers and glowing tips.

Blender metres, Z up, front -Y (Godot +Z), hoof soles at Z = 0, pivot centred under the body.
Adult: ~1.30 m long, 0.58 m max width across antlers, 1.00 m shoulder, 1.50 m tallest bud.
Fawn: 60% scale (~0.78 m long, <= 0.35 m wide, 0.60 m shoulder), prominent ears, two brow nubs.
"""
from __future__ import annotations

from dataclasses import dataclass
from math import cos, pi, sin, tau
import os

from mathutils import Vector

from building_models import Kit
from fauna_models import (
	FaunaSkin,
	MaterialSpec,
	SIDES,
	X,
	Y,
	Z,
	bake_nla_clips,
	blend,
	build_armature,
	export_skinned_glb,
	hex_to_srgb,
	mix_hex,
	solve_leg_ik,
	step_cycle,
	turn,
)

FPS = 30
CLIPS = {
	"idle_stand": 4.0,
	"idle_graze": 6.0,
	"walk": 1.2,
	"flee": 0.7,
	"special_glow": 4.0,
}

# Approved wildlife palette sampled from docs/art-direction/mockups/316/game.png (sRGB hex).
SAND_FAWN = "cf935e"
SAND_LIGHT = "d89f6b"
SAND_WARM = "c3834f"
PALE_LILAC = "bc919c"
CREAM = "e9d4b7"
CREAM_BRIGHT = "f3e5cf"
SPECKLE_WHITE = "f7e6cd"
SPECKLE_LILAC = "e5d1d8"
ANKLE_TAN = "9b6b46"
DARK_UMBER = "5a4131"
EYE_DARK = "3b271c"
MILKY_MINT = "c7dbc5"
CYAN_WHITE = "d6f9fa"
WHITE = "ffffff"

COAT, DARK, ANTLER, EMIT_ANTLER = range(4)

MATERIALS = [
	MaterialSpec("glimmerstag_coat", (1.0, 1.0, 1.0), roughness=0.74, metallic=0.0, emit=0.0, smooth=False),
	MaterialSpec("glimmerstag_dark", (1.0, 1.0, 1.0), roughness=0.30, metallic=0.04, emit=0.0, smooth=False),
	MaterialSpec("antler_glass", hex_to_srgb(MILKY_MINT), roughness=0.26, metallic=0.04, emit=0.0, alpha=1.0, smooth=True),
	MaterialSpec("emit_antler", hex_to_srgb(CYAN_WHITE), roughness=0.20, metallic=0.0, emit=0.85, alpha=1.0, smooth=True),
]


@dataclass(frozen=True)
class AntlerBranch:
	points: tuple[tuple[float, float, float], ...]
	r_start: float
	r_end: float
	bud_pos: tuple[float, float, float]


@dataclass(frozen=True)
class CrownSpec:
	bud_radius: float
	antler_branches: tuple[AntlerBranch, ...] = ()
	nub_offsets: tuple[tuple[float, float, float], ...] = ()


@dataclass(frozen=True)
class GaitSpec:
	stride: float
	contact: float
	clearance: float


@dataclass(frozen=True)
class GlimmerstagSpec:
	name: str
	scale: float
	leg_min_radius: float
	ear_scale: float
	head_scale: tuple[float, float, float]
	eye_radius: float
	speckle_size: tuple[float, float]
	crown: CrownSpec
	walk: GaitSpec
	flee: GaitSpec


# Adult antler coordinates are in head-local metres (positive X = left side; mirrored for right).
# Head pivot sits at Z = 1.17 m, so the tall middle bud at z_rel = 0.300 + radius 0.030 reaches Z = 1.500 m,
# and the outer bud at x_rel = 0.256 + radius 0.030 reaches +-0.286 m (0.572 m span <= 0.58 m).
ADULT_ANTLERS = (
	AntlerBranch(
		points=(
			(0.044, -0.014, 0.072),
			(0.078, -0.004, 0.132),
			(0.128, 0.010, 0.188),
			(0.158, 0.014, 0.244),
			(0.174, 0.016, 0.294),
		),
		r_start=0.027,
		r_end=0.019,
		bud_pos=(0.174, 0.016, 0.300),
	),
	AntlerBranch(
		points=(
			(0.082, -0.004, 0.144),
			(0.106, -0.042, 0.192),
			(0.114, -0.068, 0.236),
		),
		r_start=0.022,
		r_end=0.018,
		bud_pos=(0.114, -0.070, 0.242),
	),
	AntlerBranch(
		points=(
			(0.128, 0.010, 0.188),
			(0.196, 0.026, 0.214),
			(0.246, 0.040, 0.246),
		),
		r_start=0.022,
		r_end=0.018,
		bud_pos=(0.256, 0.042, 0.254),
	),
)

SPECS: dict[str, GlimmerstagSpec] = {
	"adult": GlimmerstagSpec(
		name="glimmerstag",
		scale=1.0,
		leg_min_radius=0.036,
		ear_scale=1.0,
		head_scale=(1.0, 1.0, 1.0),
		eye_radius=0.027,
		speckle_size=(0.068, 0.046),
		crown=CrownSpec(bud_radius=0.030, antler_branches=ADULT_ANTLERS),
		walk=GaitSpec(stride=0.68, contact=0.60, clearance=0.11),
		flee=GaitSpec(stride=1.50, contact=0.26, clearance=0.22),
	),
	"fawn": GlimmerstagSpec(
		name="glimmerstag_fawn",
		scale=0.60,
		leg_min_radius=0.022,
		ear_scale=1.08,
		head_scale=(1.06, 0.98, 1.05),
		eye_radius=0.020,
		speckle_size=(0.046, 0.040),
		crown=CrownSpec(
			bud_radius=0.025,
			nub_offsets=((-0.038, -0.018, 0.058), (0.038, -0.018, 0.058)),
		),
		walk=GaitSpec(stride=0.68 * 0.60, contact=0.60, clearance=0.11 * 0.60),
		flee=GaitSpec(stride=1.50 * 0.60, contact=0.26, clearance=0.22 * 0.60),
	),
}


# ---------------------------------------------------------------- skeleton layout

def _root_pos(spec: GlimmerstagSpec) -> Vector:
	return Vector((0.0, 0.02, 0.79)) * spec.scale


def _neck_pos(spec: GlimmerstagSpec) -> Vector:
	return Vector((0.0, -0.29, 0.83)) * spec.scale


def _head_pos(spec: GlimmerstagSpec) -> Vector:
	return Vector((0.0, -0.44, 1.17)) * spec.scale


def _tail_pos(spec: GlimmerstagSpec) -> Vector:
	return Vector((0.0, 0.47, 0.95)) * spec.scale


def _ear_pos(spec: GlimmerstagSpec, side: int) -> Vector:
	hx, hy, hz = spec.head_scale
	offset = Vector((side * 0.066 * hx, 0.022 * hy, 0.058 * hz)) * spec.scale
	return _head_pos(spec) + offset


def _leg_joints(spec: GlimmerstagSpec, side: int, front: bool) -> tuple[Vector, Vector, Vector, Vector]:
	s = spec.scale
	if front:
		pts = (
			(0.114, -0.27, 0.72),
			(0.108, -0.21, 0.50),
			(0.104, -0.24, 0.28),
			(0.104, -0.25, 0.08),
		)
	else:
		pts = (
			(0.124, 0.28, 0.78),
			(0.114, 0.16, 0.56),
			(0.106, 0.34, 0.34),
			(0.104, 0.32, 0.08),
		)
	return tuple(Vector((side * x * s, y * s, z * s)) for x, y, z in pts)  # type: ignore[return-value]


def _joints(spec: GlimmerstagSpec) -> list[tuple[str, str | None, Vector]]:
	out: list[tuple[str, str | None, Vector]] = [
		("body", None, _root_pos(spec)),
		("tail", "body", _tail_pos(spec)),
		("neck", "body", _neck_pos(spec)),
		("head", "neck", _head_pos(spec)),
	]
	for suffix, side in SIDES.items():
		out.append((f"ear_{suffix}", "head", _ear_pos(spec, side)))
	for suffix, side in SIDES.items():
		for pair in ("front", "rear"):
			parent = "body"
			for part, pivot in zip(("upper", "middle", "lower", "hoof"), _leg_joints(spec, side, pair == "front")):
				name = f"{part}_{pair}_{suffix}"
				out.append((name, parent, pivot))
				parent = name
	return out


# ---------------------------------------------------------------- geometry builders

# Torso stations in adult metres: (y, z_center, half_width, half_height)
TORSO_STATIONS = (
	(-0.43, 0.74, 0.055, 0.075),
	(-0.36, 0.76, 0.140, 0.160),
	(-0.25, 0.79, 0.168, 0.210),  # shoulder / withers top reaches Z = 1.000 m
	(-0.10, 0.795, 0.160, 0.195),
	(0.06, 0.810, 0.154, 0.175),  # slender waist tuck
	(0.22, 0.815, 0.184, 0.195),  # rounded haunches (0.368 m wide)
	(0.36, 0.820, 0.174, 0.185),
	(0.45, 0.840, 0.122, 0.132),
	(0.50, 0.860, 0.048, 0.055),
)


def _torso_shape(angle: float) -> tuple[float, float]:
	cx, cy = cos(angle), sin(angle)
	# Slight chest/belly taper and gentle rounded upper back, matching a slender roe deer.
	if cy < 0.0:
		cx *= 1.0 + 0.10 * cy
	return cx, cy


def _torso_color(y_norm: float, angle: float) -> str:
	s = sin(angle)
	# Broad cream chest bib sweeping into the cream belly.
	belly_cut = -0.18 if y_norm < 0.24 else (-0.42 if y_norm < 0.42 else -0.56)
	if s < belly_cut and y_norm < 0.84:
		return CREAM
	if s < belly_cut + 0.14 and y_norm < 0.82:
		t = (s - belly_cut) / 0.14
		return mix_hex(CREAM, SAND_FAWN, t)
	base = mix_hex(SAND_WARM, SAND_LIGHT, 0.5 + 0.5 * s)
	if y_norm > 0.52:
		# Smooth soft lilac fade over the rounded haunches and rump.
		lilac_t = min(1.0, (y_norm - 0.52) / 0.34)
		haunch_mask = 1.0 if s < 0.70 else max(0.35, 1.0 - (s - 0.70) * 2.0)
		return mix_hex(base, PALE_LILAC, lilac_t * haunch_mask * 0.88)
	return base


def _sample_torso(y_adult: float) -> tuple[float, float, float]:
	"""Interpolate (z_center, half_width, half_height) at adult Y along TORSO_STATIONS."""
	for a, b in zip(TORSO_STATIONS, TORSO_STATIONS[1:]):
		if a[0] <= y_adult <= b[0]:
			t = (y_adult - a[0]) / max(1e-6, b[0] - a[0])
			return (
				a[1] + (b[1] - a[1]) * t,
				a[2] + (b[2] - a[2]) * t,
				a[3] + (b[3] - a[3]) * t,
			)
	s = TORSO_STATIONS[-1]
	return s[1], s[2], s[3]


def _build_body(skin: FaunaSkin, spec: GlimmerstagSpec) -> None:
	s = spec.scale
	skin.origin = Vector()
	skin.bone = "body"
	y0, y1 = TORSO_STATIONS[0][0], TORSO_STATIONS[-1][0]
	rings = []
	for y, z, w, h in TORSO_STATIONS:
		y_norm = (y - y0) / (y1 - y0)
		rings.append((
			(0.0, y * s, z * s),
			w * s,
			h * s,
			lambda angle, yn=y_norm: _torso_color(yn, angle),
		))
	skin.loft(rings, axes=(X, Z), count=12, material=COAT, shape=_torso_shape)

	# Broken staggered rows of low-poly diamond back speckles fading to pale lilac near the rump.
	sp_len, sp_wid = spec.speckle_size
	sp_thick = 0.0055 * (0.78 + 0.22 * s)
	# (y_adult, angle_from_top_deg, size_scale, lilac_mix)
	inner_row = (
		(-0.18, 22.0, 0.84, 0.0),
		(-0.06, 25.0, 1.00, 0.0),
		(0.07, 24.0, 1.04, 0.05),
		(0.20, 26.0, 1.00, 0.25),
		(0.32, 27.0, 0.88, 0.60),
	)
	outer_row = (
		(-0.12, 48.0, 0.86, 0.0),
		(0.01, 51.0, 0.98, 0.05),
		(0.14, 52.0, 0.96, 0.20),
		(0.26, 50.0, 0.86, 0.55),
	)
	for side in SIDES.values():
		for row in (inner_row, outer_row):
			for y_a, deg, sz, lilac_t in row:
				zc, hw, hh = _sample_torso(y_a)
				theta = pi * 0.5 - (deg * pi / 180.0)
				cx, cy = _torso_shape(theta)
				pos = Vector((side * hw * cx * s, y_a * s, (zc + hh * cy) * s))
				normal = Vector((side * cx / max(hw, 1e-4), 0.0, cy / max(hh, 1e-4))).normalized()
				# Ensure minimum 0.04 m dimension on both adult and fawn speckles.
				length = max(0.040, sp_len * sz)
				width = max(0.040, sp_wid * sz)
				col = mix_hex(SPECKLE_WHITE, SPECKLE_LILAC, lilac_t)
				skin.diamond_plaque(pos, normal, Vector((0.0, -1.0, 0.0)), length, width, sp_thick, col, "body", COAT)

	# Short plump tufted deer tail high on the lilac rump.
	tail_rings = (
		((0.0, 0.44 * s, 0.93 * s), 0.036 * s, 0.036 * s, mix_hex(SAND_FAWN, PALE_LILAC, 0.5), blend("body", "tail", 0.45)),
		((0.0, 0.49 * s, 0.97 * s), 0.046 * s, 0.044 * s, SAND_FAWN, "tail"),
		((0.0, 0.54 * s, 1.01 * s), 0.048 * s, 0.046 * s, CREAM, "tail"),
		((0.0, 0.58 * s, 1.05 * s), 0.032 * s, 0.032 * s, CREAM_BRIGHT, "tail"),
		((0.0, 0.60 * s, 1.07 * s), 0.012 * s, 0.012 * s, CREAM_BRIGHT, "tail"),
	)
	skin.loft(list(tail_rings), axes=(X, Z), count=8, material=COAT)


def _build_limb(skin: FaunaSkin, spec: GlimmerstagSpec, suffix: str, side: int, pair: str) -> None:
	s = spec.scale
	front = pair == "front"
	hip, knee, hock, foot = _leg_joints(spec, side, front)
	upper = f"upper_{pair}_{suffix}"
	middle = f"middle_{pair}_{suffix}"
	lower = f"lower_{pair}_{suffix}"
	hoof = f"hoof_{pair}_{suffix}"
	r_min = spec.leg_min_radius

	def r(val: float) -> float:
		return max(r_min, val * s)

	# Rear haunches transition smoothly from lilac-fawn at the hip to warm sand down the leg.
	hip_col = mix_hex(SAND_FAWN, PALE_LILAC, 0.65) if not front else SAND_FAWN
	thigh_col = mix_hex(SAND_FAWN, PALE_LILAC, 0.30) if not front else SAND_FAWN

	if front:
		profile = [
			(hip + Z * (0.10 * s), r(0.068), r(0.088), SAND_FAWN, blend("body", upper, 0.35)),
			(hip, r(0.064), r(0.078), SAND_FAWN, upper),
			(hip.lerp(knee, 0.50), r(0.054), r(0.062), SAND_FAWN, upper),
			(knee, r(0.044), r(0.048), SAND_FAWN, blend(upper, middle, 0.5)),
			(knee.lerp(hock, 0.55), r(0.039), r(0.042), SAND_FAWN, middle),
			(hock, r(0.038), r(0.041), SAND_FAWN, blend(middle, lower, 0.5)),
			(hock.lerp(foot, 0.50), r(0.036), r(0.038), mix_hex(SAND_FAWN, ANKLE_TAN, 0.35), lower),
			(hock.lerp(foot, 0.85), r(0.036), r(0.038), ANKLE_TAN, lower),
			(foot + Z * (0.008 * s), r(0.037), r(0.040), mix_hex(ANKLE_TAN, DARK_UMBER, 0.55), blend(lower, hoof, 0.5)),
		]
	else:
		profile = [
			(hip + Z * (0.09 * s), r(0.086), r(0.118), hip_col, blend("body", upper, 0.35)),
			(hip, r(0.082), r(0.112), hip_col, upper),
			(hip.lerp(knee, 0.52), r(0.064), r(0.086), thigh_col, upper),
			(knee, r(0.050), r(0.064), SAND_FAWN, blend(upper, middle, 0.5)),
			(knee.lerp(hock, 0.50), r(0.042), r(0.050), SAND_FAWN, middle),
			(hock, r(0.040), r(0.048), SAND_FAWN, blend(middle, lower, 0.5)),
			(hock.lerp(foot, 0.48), r(0.036), r(0.039), mix_hex(SAND_FAWN, ANKLE_TAN, 0.35), lower),
			(hock.lerp(foot, 0.84), r(0.036), r(0.039), ANKLE_TAN, lower),
			(foot + Z * (0.008 * s), r(0.037), r(0.040), mix_hex(ANKLE_TAN, DARK_UMBER, 0.55), blend(lower, hoof, 0.5)),
		]
	skin.origin = Vector()
	skin.loft(profile, axes=(X, Y), count=8, material=COAT)

	# Faceted dark-umber hooves with flat soles sitting strictly at Z = 0.0.
	# Adult: 0.10 m long x 0.08 m wide x 0.08 m high; Fawn: 0.06 x 0.05 x 0.05 m.
	hw = max(0.025, 0.040 * s)
	hl = max(0.030, 0.050 * s)
	h_top = foot.z + 0.005 * s
	skin.bone = hoof
	hoof_rings = [
		(Vector((foot.x, foot.y - 0.012 * s, 0.0)), hw, hl, DARK_UMBER),
		(Vector((foot.x, foot.y - 0.010 * s, 0.024 * s)), hw * 0.98, hl * 0.96, DARK_UMBER),
		(Vector((foot.x, foot.y - 0.003 * s, h_top * 0.72)), hw * 0.86, hl * 0.80, mix_hex(DARK_UMBER, ANKLE_TAN, 0.18)),
		(Vector((foot.x, foot.y, h_top)), hw * 0.76, hl * 0.70, DARK_UMBER),
	]
	skin.loft(hoof_rings, axes=(X, Y), count=8, material=DARK, smooth=False)


def _build_neck_and_head(skin: FaunaSkin, spec: GlimmerstagSpec) -> None:
	s = spec.scale
	head_pivot = _head_pos(spec)

	# Tapered neck loft with continuous cream throat bib along the front (-Y -> sin(angle) < 0).
	skin.origin = Vector()
	neck_rings = []
	base_pt = Vector((0.0, -0.26 * s, 0.76 * s))
	top_pt = head_pivot + Vector((0.0, 0.01 * s, 0.01 * s))
	steps = 6
	for i in range(steps + 1):
		t = i / steps
		p = base_pt.lerp(top_pt, t) + Y * (-0.016 * s * sin(pi * t))
		w = (0.105 - 0.043 * t) * s
		d = (0.128 - 0.052 * t) * s
		if t <= 0.18:
			weight = blend("body", "neck", 0.25)
		elif t <= 0.36:
			weight = blend("body", "neck", 0.65)
		elif t >= 0.92:
			weight = blend("neck", "head", 0.50)
		else:
			weight = "neck"

		def neck_col(angle: float, frac: float = t) -> str:
			# Front throat bib tapers slightly from broad chest bib toward the chin.
			cut = -0.18 - 0.18 * frac
			if sin(angle) < cut:
				return CREAM
			if sin(angle) < cut + 0.18:
				return mix_hex(CREAM, SAND_FAWN, (sin(angle) - cut) / 0.18)
			return mix_hex(SAND_FAWN, SAND_LIGHT, max(0.0, sin(angle)) * 0.4)

		neck_rings.append((p, w, d, neck_col, weight))
	skin.loft(neck_rings, axes=(X, Y), count=10, material=COAT)

	# Wedge-shaped head with tapered muzzle, cream chin and cheek framing.
	hx, hy, hz = spec.head_scale
	sx, sy, sz = s * hx, s * hy, s * hz
	skin.origin = head_pivot
	skin.bone = "head"

	def head_col(angle: float, front_frac: float) -> str:
		sn = sin(angle)
		if sn < -0.22 and front_frac > 0.25:
			return CREAM
		if sn < 0.05 and front_frac > 0.58:
			return mix_hex(CREAM, SAND_FAWN, (sn + 0.22) / 0.27)
		if sn > 0.50:
			return SAND_LIGHT
		return SAND_FAWN

	head_stations = (
		(0.075, 0.018, 0.052, 0.054, 0.0),
		(0.020, 0.032, 0.082, 0.076, 0.18),
		(-0.048, 0.022, 0.080, 0.070, 0.42),
		(-0.118, -0.008, 0.056, 0.052, 0.65),
		(-0.184, -0.036, 0.042, 0.040, 0.84),
		(-0.236, -0.048, 0.032, 0.031, 0.96),
		(-0.254, -0.050, 0.018, 0.019, 1.0),
	)
	head_rings = [
		((0.0, y * sy, z * sz), w * sx, h * sz, lambda a, f=frac: head_col(a, f))
		for y, z, w, h, frac in head_stations
	]
	skin.loft(head_rings, axes=(X, Z), count=10, material=COAT)

	# Cream chin cushion under the muzzle.
	skin.oval((0.0, -0.175 * sy, -0.068 * sz), (0.030 * sx, 0.052 * sy, 0.020 * sz), CREAM, COAT, count=8, bands=5)

	# Rounded dark-umber nose pad at the tip of the muzzle.
	nose_w = max(0.024, 0.036 * sx)
	skin.oval(
		(0.0, -0.250 * sy, -0.044 * sz),
		(nose_w, nose_w * 0.68, nose_w * 0.64),
		DARK_UMBER,
		DARK,
		count=10,
		bands=5,
		smooth=True,
	)

	# Expressive almond eyes tilted forward so both read cleanly in front, 3/4 and game views.
	er = spec.eye_radius
	for suffix, side in SIDES.items():
		normal = Vector((side * 0.74, -0.66, 0.12)).normalized()
		tangent = Vector((side * 0.66, 0.74, 0.0)).normalized()
		up = tangent.cross(normal).normalized() * side
		axes = (tangent, normal, up)
		center = Vector((side * 0.066 * sx, -0.076 * sy, 0.014 * sz))
		skin.bone = "head"
		# Cream lower eye-ring accent + dark-umber almond lash + glossy dark eye + tiny catchlight.
		skin.oval(center - normal * (er * 0.42) - up * (er * 0.12), (er * 1.38, er * 0.55, er * 1.15), CREAM, COAT, axes, count=8, bands=5, smooth=False)
		skin.oval(center - normal * (er * 0.10), (er * 1.12, er * 0.48, er * 0.92), DARK_UMBER, DARK, axes, count=10, bands=5, smooth=True)
		skin.oval(center + normal * (er * 0.16), (er * 0.88, er * 0.44, er * 0.80), EYE_DARK, DARK, axes, count=10, bands=5, smooth=True)
		skin.oval(
			center + normal * (er * 0.50) + up * (er * 0.28) - tangent * (er * 0.20),
			(er * 0.24, er * 0.12, er * 0.24),
			WHITE,
			DARK,
			axes,
			count=6,
			bands=3,
			smooth=True,
		)

		# Cupped leaf-shaped ears with cream interior, clearly separated below the crown.
		es = spec.scale * spec.ear_scale
		ear_bone = f"ear_{suffix}"
		ear_root = Vector((side * 0.066 * sx, 0.022 * sy, 0.058 * sz))
		# Direction sweeping outward and upward (~36 deg above horizontal) so antlers stay clear above.
		ear_dir = Vector((side * 0.78, 0.16, 0.60)).normalized()
		ear_fwd = Vector((-side * 0.20, 0.97, 0.08)).normalized()
		ear_up = ear_dir.cross(ear_fwd).normalized() * side
		ear_len = 0.195 * es
		ear_w = 0.048 * es  # half-width -> 0.096 m wide on adult, ~0.062 m on fawn
		ear_d = 0.036 * es
		ear_rings = [
			(ear_root + ear_dir * (ear_len * 0.00), ear_w * 0.42, ear_d * 0.60, blend("head", ear_bone, 0.45)),
			(ear_root + ear_dir * (ear_len * 0.26), ear_w * 0.88, ear_d * 0.92, ear_bone),
			(ear_root + ear_dir * (ear_len * 0.56), ear_w * 1.00, ear_d * 0.96, ear_bone),
			(ear_root + ear_dir * (ear_len * 0.82), ear_w * 0.70, ear_d * 0.72, ear_bone),
			(ear_root + ear_dir * (ear_len * 1.00), ear_w * 0.14, ear_d * 0.20, ear_bone),
		]
		skin.ear_cup(ear_rings, ear_fwd, ear_up, SAND_FAWN, CREAM_BRIGHT, material=COAT, smooth=False)


def _build_crown(skin: FaunaSkin, spec: GlimmerstagSpec) -> None:
	skin.origin = _head_pos(spec)
	skin.bone = "head"
	crown = spec.crown
	s = spec.scale

	# Adult frosted-glass antlers (non-emissive MILKY_MINT) + 6 glowing CYAN_WHITE buds.
	for side in SIDES.values():
		for branch in crown.antler_branches:
			rings = []
			last_i = len(branch.points) - 1
			for i, (x, y, z) in enumerate(branch.points):
				t = i / max(1, last_i)
				rad = (branch.r_start + (branch.r_end - branch.r_start) * t) * s
				rings.append(((side * x * s, y * s, z * s), rad, rad, WHITE))
			skin.loft(rings, axes=None, count=8, material=ANTLER, smooth=True)
			bx, by, bz = branch.bud_pos
			br = crown.bud_radius
			skin.oval((side * bx * s, by * s, bz * s), (br, br, br * 0.96), WHITE, EMIT_ANTLER, count=10, bands=7, smooth=True)

	# Fawn brow nubs (glowing CYAN_WHITE, 0.05 m dia x 0.05 m high, clear gap between them).
	for x, y, z in crown.nub_offsets:
		br = crown.bud_radius
		skin.oval((x, y, z), (br, br, br), WHITE, EMIT_ANTLER, count=10, bands=7, smooth=True)


# ---------------------------------------------------------------- animations

def _pose(spec: GlimmerstagSpec, clip: str, phase: float) -> tuple[Vector, dict[str, object]]:
	s = spec.scale
	t = tau * phase
	root = _root_pos(spec)

	shift = Vector((0.0, 0.0, 0.008 * s * sin(t)))
	body_pitch = 0.0
	body_roll = 0.0
	body_yaw = 0.0

	# Default alert roe-deer head & neck posture.
	neck_pitch = 2.0 * sin(t)
	neck_yaw = 4.0 * sin(t)
	head_pitch = -2.0 + 3.0 * sin(t)
	head_roll = 2.0 * sin(t)
	head_yaw = 8.0 * sin(t)
	tail_pitch = -4.0 * cos(2.0 * t)
	tail_yaw = 10.0 * sin(t)
	ear_base_pitch = 0.0
	ear_flick_amp = 1.0

	if clip == "idle_stand":
		body_pitch = 0.8 * sin(t)
		head_yaw = 10.0 * sin(t)
		head_pitch = -1.5 + 3.0 * cos(t)
		head_roll = 2.5 * sin(t + 0.6)
		ear_flick_amp = 1.4
	elif clip == "idle_graze":
		# Smooth ease-in -> nibble plateau -> smooth ease-out back to standing.
		if phase < 0.22:
			feed = 0.5 - 0.5 * cos(pi * phase / 0.22)
		elif phase > 0.78:
			feed = 0.5 - 0.5 * cos(pi * (1.0 - phase) / 0.22)
		else:
			feed = 1.0
		nibble = sin(6.0 * t) * feed
		shift.z = (-0.042 * feed + 0.005 * sin(t)) * s
		body_pitch = 10.0 * feed
		neck_pitch = 108.0 * feed + 3.0 * nibble
		neck_yaw = 5.0 * sin(2.0 * t) * feed
		head_pitch = 14.0 * feed + 6.0 * nibble
		head_roll = 3.0 * sin(2.0 * t) * feed
		head_yaw = 6.0 * sin(2.0 * t) * feed
		tail_yaw = 14.0 * sin(2.0 * t)
		ear_base_pitch = -10.0 * feed
		ear_flick_amp = 0.9
	elif clip == "walk":
		shift = Vector((0.016 * s * sin(t), 0.0, (-0.022 + 0.014 * cos(2.0 * t)) * s))
		body_pitch = 2.0 * sin(2.0 * t)
		body_roll = 2.2 * sin(t)
		neck_pitch = 8.0 + 4.5 * sin(2.0 * t - 0.4)
		neck_yaw = -3.0 * sin(t)
		head_pitch = -5.0 + 4.0 * cos(2.0 * t)
		head_roll = -1.5 * sin(t)
		head_yaw = 2.5 * sin(t)
		tail_pitch = -5.0 + 5.0 * cos(2.0 * t)
		tail_yaw = 14.0 * sin(t)
		ear_flick_amp = 0.5
	elif clip == "flee":
		# Bounding deer gallop: hind pair drives off -> airborne reach -> front pair catches.
		# Keep vertical excursion moderate so planted feet remain comfortably inside leg reach.
		shift = Vector((0.0, 0.0, (-0.032 + 0.042 * sin(t - 0.75)) * s))
		body_pitch = -9.0 * cos(t - 0.45)
		neck_pitch = 24.0 + 6.0 * sin(t)
		neck_yaw = 0.0
		head_pitch = -14.0 - 4.0 * sin(t)
		head_roll = 0.0
		head_yaw = 0.0
		tail_pitch = 32.0 + 10.0 * sin(t)  # raised alert white deer flag
		tail_yaw = 6.0 * sin(t)
		ear_base_pitch = -18.0
		ear_flick_amp = 0.3
	elif clip == "special_glow":
		# Proud poised stance with slow rhythmic crown lift and calm breath wave.
		lift = 0.5 - 0.5 * cos(t)
		shift = Vector((0.0, 0.0, 0.012 * s * sin(t)))
		body_pitch = -2.2 * lift
		neck_pitch = -6.0 - 7.0 * lift
		neck_yaw = 5.0 * sin(t)
		head_pitch = -4.0 - 6.0 * lift
		head_roll = 4.0 * sin(t)
		head_yaw = 8.0 * sin(t)
		tail_pitch = 8.0 * lift
		tail_yaw = 8.0 * sin(t)
		ear_base_pitch = 6.0 * lift
		ear_flick_amp = 0.7

	body_rot = turn(body_pitch, body_roll, body_yaw)
	neck_rot = body_rot @ turn(neck_pitch, 0.0, neck_yaw)
	head_rot = neck_rot @ turn(head_pitch, head_roll, head_yaw)
	pose = {
		"body": body_rot,
		"tail": body_rot @ turn(tail_pitch, 0.0, tail_yaw),
		"neck": neck_rot,
		"head": head_rot,
	}

	for suffix, side in SIDES.items():
		# Crisp occasional asymmetric ear flicks (clearly visible in idle_stand).
		flick = max(0.0, cos(2.0 * t + side * 1.4)) ** 10
		ear_local = turn(
			ear_base_pitch - 12.0 * flick * ear_flick_amp,
			side * (4.0 * sin(t) - 18.0 * flick * ear_flick_amp),
			side * (5.0 * sin(2.0 * t + side) - 22.0 * flick * ear_flick_amp),
		)
		pose[f"ear_{suffix}"] = head_rot @ ear_local

	gait = spec.walk if clip == "walk" else (spec.flee if clip == "flee" else None)
	for suffix, side in SIDES.items():
		for pair in ("front", "rear"):
			front = pair == "front"
			if gait is not None:
				if clip == "walk":
					offset = 0.25 * front + 0.50 * (side > 0)
				else:
					offset = 0.42 * front + 0.10 * (side > 0)
				travel, lift, swing = step_cycle(phase, gait.stride, gait.contact, gait.clearance, offset)
				max_clear = gait.clearance
			else:
				travel, lift, swing, max_clear = 0.0, 0.0, 0.0, 0.0
			solve_leg_ik(
				pose,
				f"_{pair}_{suffix}",
				_leg_joints(spec, side, front),
				root,
				shift,
				body_rot,
				travel,
				lift,
				swing,
				front,
				max_clear,
				cannon_gain=26.0 / s,
			)

	return shift, pose


def export(variant: str, path: str) -> None:
	spec = SPECS[variant]
	kit = Kit()
	joints = _joints(spec)
	rig = build_armature(spec.name, joints)
	skin = FaunaSkin()
	_build_body(skin, spec)
	for suffix, side in SIDES.items():
		for pair in ("front", "rear"):
			_build_limb(skin, spec, suffix, side, pair)
	_build_neck_and_head(skin, spec)
	_build_crown(skin, spec)
	mesh_obj = skin.bind(spec.name, rig, kit, MATERIALS, joints)
	bake_nla_clips(rig, CLIPS, FPS, lambda clip, phase: _pose(spec, clip, phase))
	export_skinned_glb(path)
	tris = sum(len(p.vertices) - 2 for p in mesh_obj.data.polygons)
	print(f"exported {path} {os.path.getsize(path) // 1024} KB {tris} tris")
