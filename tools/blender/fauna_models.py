"""Shared low-poly quadruped fauna kit: faceted skinning, analytic IK and NLA export.

Blender metres, Z up, front -Y (Godot +Z), right -X, left +X.
Species modules register builders in FAUNA so `export_glb.py --asset fauna` exports all wildlife.
"""
from __future__ import annotations

from dataclasses import dataclass
from math import cos, pi, radians, sin, sqrt, tau
from typing import Callable

import bmesh
import bpy
from mathutils import Euler, Quaternion, Vector

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
SIDES = {"r": -1, "l": 1}


def hex_to_srgb(code: str) -> tuple[float, float, float]:
	raw = bytes.fromhex(code.lstrip("#"))
	return (raw[0] / 255.0, raw[1] / 255.0, raw[2] / 255.0)


def mix_hex(a: str, b: str, t: float) -> str:
	t = max(0.0, min(1.0, t))
	ca = bytes.fromhex(a.lstrip("#"))
	cb = bytes.fromhex(b.lstrip("#"))
	return bytes(round(ca[i] + (cb[i] - ca[i]) * t) for i in range(3)).hex()


def blend(parent: str, child: str, weight: float) -> dict[str, float]:
	weight = max(0.0, min(1.0, weight))
	return {parent: 1.0 - weight, child: weight}


def turn(pitch: float = 0.0, roll: float = 0.0, yaw: float = 0.0) -> Quaternion:
	return Euler((radians(pitch), radians(roll), radians(yaw))).to_quaternion()


@dataclass(frozen=True)
class MaterialSpec:
	name: str
	color: tuple[float, float, float]
	roughness: float = 0.72
	metallic: float = 0.0
	emit: float = 0.0
	alpha: float = 1.0
	smooth: bool = False


class FaunaSkin:
	"""Closed low-poly mesh builder with per-vertex sRGB colours, multi-bone weights and per-face shading."""

	def __init__(self) -> None:
		self.vertices: list[Vector] = []
		self.colors: list[str] = []
		self.weights: list[str | dict[str, float]] = []
		self.faces: list[tuple[int, ...]] = []
		self.surfaces: list[int] = []
		self.smooth_flags: list[bool | None] = []
		self.origin: Vector = Vector()
		self.bone: str = "body"

	def _add_face(self, verts: tuple[int, ...], material: int, smooth: bool | None) -> None:
		self.faces.append(verts)
		self.surfaces.append(material)
		self.smooth_flags.append(smooth)

	def loft(
		self,
		rings: list[tuple],
		axes: tuple[Vector, Vector] | None = (X, Y),
		count: int = 10,
		material: int = 0,
		smooth: bool | None = None,
		shape: Callable[[float], tuple[float, float]] | None = None,
		cap_start: bool = True,
		cap_end: bool = True,
	) -> None:
		first = len(self.vertices)
		previous = None
		for index, ring in enumerate(rings):
			point, width, depth, color, *binding = ring
			u, v = axes if axes is not None else self._frame(rings, index, previous)
			previous = u
			weight = binding[0] if binding else self.bone
			center = self.origin + Vector(point)
			for i in range(count):
				angle = tau * i / count
				cx, cy = shape(angle) if shape is not None else (cos(angle), sin(angle))
				self.vertices.append(center + u * (width * cx) + v * (depth * cy))
				self.colors.append(color if isinstance(color, str) else color(angle))
				self.weights.append(weight)
			if index:
				start = first + index * count
				for i in range(count):
					a, b = start + i, start + (i + 1) % count
					self._add_face((a - count, b - count, b, a), material, smooth)
		last = len(self.vertices)
		if cap_start:
			self._add_face(tuple(range(first, first + count)), material, smooth)
		if cap_end:
			self._add_face(tuple(range(last - count, last)), material, smooth)

	@staticmethod
	def _frame(rings: list[tuple], index: int, previous: Vector | None) -> tuple[Vector, Vector]:
		before = Vector(rings[max(0, index - 1)][0])
		after = Vector(rings[min(len(rings) - 1, index + 1)][0])
		axis = (after - before).normalized()
		if previous is None:
			ref = Y if abs(axis.y) < 0.94 else X
			u = axis.cross(ref).normalized()
		else:
			proj = previous - axis * previous.dot(axis)
			u = proj.normalized() if proj.length > 1e-6 else axis.cross(X).normalized()
		return u, axis.cross(u)

	def oval(
		self,
		center: Vector | tuple[float, float, float],
		size: tuple[float, float, float],
		color: str | Callable[[float], str],
		material: int = 0,
		axes: tuple[Vector, Vector, Vector] = (X, Y, Z),
		count: int = 10,
		bands: int = 7,
		smooth: bool | None = None,
	) -> None:
		u, v, w = axes
		a, b, c = size
		half = bands // 2
		rings = []
		for step in range(-half, half + 1):
			angle = step * (pi * 0.46) / max(1, half)
			rings.append((Vector(center) + w * (c * sin(angle)), a * cos(angle), b * cos(angle), color))
		self.loft(rings, (u, v), count=count, material=material, smooth=smooth)

	def diamond_plaque(
		self,
		center: Vector,
		normal: Vector,
		forward: Vector,
		length: float,
		width: float,
		thickness: float,
		color: str,
		bone: str,
		material: int = 0,
		smooth: bool = False,
	) -> None:
		"""Closed 3D diamond tile slightly proud of the coat surface so it never z-fights."""
		n = normal.normalized()
		f = (forward - n * forward.dot(n)).normalized()
		r = f.cross(n).normalized()
		hl = length * 0.5
		hw = width * 0.5
		offsets = (f * hl, r * hw, -f * hl, -r * hw)
		base = len(self.vertices)
		# Inner ring recessed slightly inside the coat; outer ring raised proud with a subtle bevel.
		for scale_xy, lift in ((1.0, -thickness * 0.45), (0.86, thickness)):
			for off in offsets:
				self.vertices.append(self.origin + center + off * scale_xy + n * lift)
				self.colors.append(color)
				self.weights.append(bone)
		self._add_face((base, base + 3, base + 2, base + 1), material, smooth)
		self._add_face((base + 4, base + 5, base + 6, base + 7), material, smooth)
		for i in range(4):
			j = (i + 1) % 4
			self._add_face((base + i, base + j, base + 4 + j, base + 4 + i), material, smooth)

	def ear_cup(
		self,
		rings: list[tuple[Vector, float, float, str | dict[str, float]]],
		forward_axis: Vector,
		up_axis: Vector,
		outer_color: str,
		inner_color: str,
		material: int = 0,
		smooth: bool = False,
	) -> None:
		"""Cupped leaf-shaped ear with outer coat shell and concave cream inner hollow."""
		# 8 perimeter offsets in (back_y, up_z): outer convex shell (0..4) + inner concave cup (5..7).
		profile = (
			(-0.22, 1.00, outer_color),
			(0.32, 0.66, outer_color),
			(0.56, 0.00, outer_color),
			(0.32, -0.66, outer_color),
			(-0.22, -1.00, outer_color),
			(-0.04, -0.58, inner_color),
			(0.14, 0.00, inner_color),
			(-0.04, 0.58, inner_color),
		)
		count = len(profile)
		first = len(self.vertices)
		for index, (point, width, depth, weight) in enumerate(rings):
			center = self.origin + Vector(point)
			for py, pz, col in profile:
				self.vertices.append(center + forward_axis * (depth * py) + up_axis * (width * pz))
				self.colors.append(col)
				self.weights.append(weight)
			if index:
				start = first + index * count
				for i in range(count):
					a, b = start + i, start + (i + 1) % count
					self._add_face((a - count, b - count, b, a), material, smooth)
		last = len(self.vertices)
		self._add_face(tuple(range(first, first + count)), material, smooth)
		self._add_face(tuple(range(last - count, last)), material, smooth)

	def bind(
		self,
		name: str,
		rig: bpy.types.Object,
		kit,
		materials: list[MaterialSpec],
		joints: list[tuple[str, str | None, Vector]],
	) -> bpy.types.Object:
		mesh = bpy.data.meshes.new(name + "_mesh")
		mesh.from_pydata([tuple(v) for v in self.vertices], [], self.faces)

		used_indices = sorted(set(self.surfaces))
		remap = {old: new for new, old in enumerate(used_indices)}
		for idx in used_indices:
			spec = materials[idx]
			mesh.materials.append(
				kit.mat(spec.name, spec.color, spec.roughness, spec.metallic, spec.emit, spec.alpha)
			)

		for face, mat_idx, smooth_override in zip(mesh.polygons, self.surfaces, self.smooth_flags):
			face.material_index = remap[mat_idx]
			face.use_smooth = materials[mat_idx].smooth if smooth_override is None else smooth_override

		colors = mesh.color_attributes.new(name="coat", type="BYTE_COLOR", domain="POINT")
		for vertex, code in zip(colors.data, self.colors):
			r, g, b = hex_to_srgb(code)
			vertex.color_srgb = (r, g, b, 1.0)

		obj = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		groups = {jname: obj.vertex_groups.new(name="anim_" + jname) for jname, _, _ in joints}
		for i, weights in enumerate(self.weights):
			if isinstance(weights, str):
				weights = {weights: 1.0}
			total = sum(w for w in weights.values() if w > 0.0)
			if total <= 0.0:
				continue
			for jname, w in weights.items():
				if w > 0.0:
					groups[jname].add([i], w / total, "REPLACE")

		# Mirroring left/right shells reverses winding. Recalculate outward normals on every closed piece.
		bm = bmesh.new()
		bm.from_mesh(mesh)
		bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
		bm.to_mesh(mesh)
		bm.free()

		mesh.color_attributes.active_color_index = 0
		mesh.color_attributes.render_color_index = 0
		obj.parent = rig
		obj.modifiers.new(name + "_armature", "ARMATURE").object = rig
		return obj


def build_armature(name: str, joints: list[tuple[str, str | None, Vector]]) -> bpy.types.Object:
	data = bpy.data.armatures.new(name + "_rig")
	rig = bpy.data.objects.new(name, data)
	bpy.context.scene.collection.objects.link(rig)
	bpy.context.view_layer.objects.active = rig
	rig.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	for jname, parent, pivot in joints:
		bone = data.edit_bones.new("anim_" + jname)
		bone.head = Vector(pivot)
		# Parallel +Y rest axes align bone local axes with world axes so rotations compose cleanly.
		bone.tail = Vector(pivot) + Vector((0.0, 0.08, 0.0))
		if parent is not None:
			bone.parent = data.edit_bones["anim_" + parent]
	bpy.ops.object.mode_set(mode="OBJECT")
	return rig


def step_cycle(
	phase: float,
	stride: float,
	contact: float,
	clearance: float,
	offset: float,
	swing_deg: float = 20.0,
) -> tuple[float, float, float]:
	"""In-place quadruped foot trajectory: planted linear stance + Hermite swing matching ground speed."""
	t = (phase - offset + 0.5) % 1.0 - 0.5
	if abs(t) <= contact * 0.5:
		return stride * t, 0.0, 0.0
	u = ((t % 1.0) - contact * 0.5) / (1.0 - contact)
	travel = stride * (contact * 0.5 + (1.0 - contact) * u - u * u * (3.0 - 2.0 * u))
	lift = clearance * sin(pi * u) ** 2
	return travel, lift, swing_deg * sin(tau * u)


def solve_leg_ik(
	pose: dict[str, Quaternion],
	key: str,
	rest_joints: tuple[Vector, Vector, Vector, Vector],
	root: Vector,
	shift: Vector,
	body_rot: Quaternion,
	travel: float,
	lift: float,
	swing: float,
	front: bool,
	max_clearance: float,
	cannon_gain: float = 28.0,
) -> None:
	"""3-link sagittal quadruped IK that keeps hooves planted even while anim_body pitches or rolls."""
	hip, knee, hock, foot = rest_joints
	start = root + shift + body_rot @ (hip - root)
	target = foot + Vector((0.0, travel, lift))
	pitch = swing + cannon_gain * travel
	lower = turn(pitch)
	span = target - lower @ (foot - hock) - start
	a = (knee - hip).length
	b = (hock - knee).length
	max_span = (a + b) * 0.998
	if span.length > max_span:
		lower = (foot - hock).rotation_difference(target - start)
		span = target - lower @ (foot - hock) - start
		if span.length > max_span:
			span = span.normalized() * max_span
	axis = span.normalized()
	pole = Vector((0.0, 1.0 if front else -1.0, 0.0))
	out_vec = pole - axis * pole.dot(axis)
	out = out_vec.normalized() if out_vec.length > 1e-6 else Vector((0.0, 1.0, 0.0))
	along = (a * a - b * b + span.length_squared) / (2.0 * max(span.length, 1e-6))
	bend_h = sqrt(max(0.0, a * a - along * along))
	bend = axis * along + out * bend_h
	pose["upper" + key] = (knee - hip).rotation_difference(bend)
	pose["middle" + key] = (hock - knee).rotation_difference(span - bend)
	pose["lower" + key] = lower
	# Keep hoof flat (identity world rotation) whenever lift == 0 so soles stay flush with Z = 0.
	hoof_pitch = (swing * 0.55 * lift / max_clearance) if (lift > 0.0 and max_clearance > 0.0) else 0.0
	pose["hoof" + key] = turn(hoof_pitch)


def bake_nla_clips(
	rig: bpy.types.Object,
	clips: dict[str, float],
	fps: int,
	pose_fn: Callable[[str, float], tuple[Vector, dict[str, Quaternion]]],
) -> None:
	scene = bpy.context.scene
	scene.render.fps = fps
	scene.frame_start = 0
	scene.frame_end = int(round(max(clips.values()) * fps))
	ad = rig.animation_data_create()
	for clip, seconds in clips.items():
		frames = round(seconds * fps)
		action = bpy.data.actions.new(clip)
		ad.action = action
		for frame in range(frames + 1):
			shift, pose = pose_fn(clip, (frame % frames) / frames)
			body = rig.pose.bones["anim_body"]
			body.location = shift
			body.keyframe_insert("location", frame=frame)
			for jname, rotation in pose.items():
				bone = rig.pose.bones["anim_" + jname]
				parent = pose[bone.parent.name.removeprefix("anim_")] if bone.parent else Quaternion()
				bone.rotation_quaternion = parent.inverted() @ rotation
				bone.keyframe_insert("rotation_quaternion", frame=frame)
		track = ad.nla_tracks.new()
		track.name = clip
		track.strips.new(clip, 0, action)
		ad.action = None
		track.mute = True
	scene.frame_set(0)


def export_skinned_glb(path: str) -> None:
	bpy.ops.export_scene.gltf(
		filepath=path,
		export_format="GLB",
		export_yup=True,
		export_animations=True,
		export_animation_mode="NLA_TRACKS",
		export_force_sampling=True,
		export_frame_range=False,
		export_def_bones=False,
		export_vertex_color="ACTIVE",
	)


def _glimmerstag(variant: str, path: str) -> None:
	import glimmerstag_model
	glimmerstag_model.export(variant, path)


FAUNA: dict[str, Callable[[str], None]] = {
	"glimmerstag": lambda path: _glimmerstag("adult", path),
	"glimmerstag_fawn": lambda path: _glimmerstag("fawn", path),
}


def export(name: str, path: str) -> None:
	FAUNA[name](path)
