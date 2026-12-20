"""Unhelmeted heads on the explorer rig and transparent settler-card renders."""
from math import cos, sin, tau

import bpy
from mathutils import Vector

from building_models import _lin
import colonist_sprites as shapes
from colonist_motion import HIP, HELMET

# Skin, hair, suit and piping in mockup 177 order.
PALETTES = {
	"settler_curls": ("965437", "352732", "f7e6c6", "ff8027"),
	"settler_bun": ("ffc298", "b74721", "f7e6c6", "348882"),
	"settler_bob": ("df9258", "242332", "747682", "ffbd22"),
}
PORTRAIT_SIZE = 256
FRAME_METRES = 0.96


def _rgb(value):
	return tuple(channel / 255 for channel in bytes.fromhex(value))


def build_head(head, kit, suit, variant):
	skin_hex, hair_hex, _, _ = PALETTES[variant]
	skin = kit.mat("skin", _rgb(skin_hex))
	hair = kit.mat(variant, _rgb(hair_hex))
	ink = kit.mat("espresso", _rgb("351f24"))
	shapes.sphere("face", 1, skin, head, scale=(0.206, 0.208, 0.235))
	shapes.sphere("nose", 0.032, skin, head, (0, -0.202, -0.042))
	for side in (-1, 1):
		shapes.sphere("ear", 0.042, skin, head, (side*0.197, 0, -0.032), (1, 0.7, 1.36))
		x = side * 0.079
		shapes.sphere("eye", 0.026, ink, head, (x, -0.19, 0), (1, 0.61, 1.37), seg=16)
		shapes.sphere("spark", 0.008, suit.glint, head, (x-0.007, -0.205, 0.012), seg=12)
		shapes.sphere("brow", 1, ink, head, (x, -0.181, 0.056),
					  (0.046, 0.012, 0.011), (0, side*0.08, side*0.43), seg=16)
		shapes.sphere("smile", 1, ink, head, (side*0.023, -0.186, -0.097),
					  (0.027, 0.007, 0.006), (0, -side*0.24, side*0.16), seg=16)
	shapes.sphere("cap", 1, hair, head, (0, 0.055, 0.072), (0.23, 0.211, 0.209))
	if variant == "settler_curls":
		for count, radius, height in [(12, 0.181, 0.142), (7, 0.11, 0.224)]:
			for i in range(count):
				angle = tau*i/count
				shapes.sphere("curl", 0.083, hair, head,
							  (radius*cos(angle), radius*sin(angle), height + 0.016*sin(3*angle)), seg=12)
	elif variant == "settler_bun":
		shapes.sphere("knot", 0.143, hair, head, (0, 0.215, 0.211), seg=20)
		shapes.torus("tie", 0.111, 0.022, suit.pipe, head, (0, 0.155, 0.173), (-1, 0, 0))
	else:
		shapes.box("bob", (0.505, 0.32, 0.451), hair, head, (0, 0.095, 0), round_=0.43)
		for side in (-1, 1):
			shapes.sphere("lock", 1, hair, head, (side*0.203, -0.06, -0.031),
						  (0.072, 0.11, 0.225), (0, -side*0.22, 0), seg=16)
	if variant != "settler_curls":
		shapes.sphere("sweep", 1, hair, head, (-0.075, -0.128, 0.154),
					  (0.174, 0.088, 0.085), (0, -0.61, -0.31), seg=20)
		shapes.sphere("part", 1, hair, head, (0.121, -0.11, 0.138),
					  (0.126, 0.08, 0.067), (0, 0.84, 0.2), seg=20)


def portrait(variant, path):
	# Tint after export so the GLB retains neutral, runtime-colourable materials.
	_, _, shell, accent = PALETTES[variant]
	for mat in bpy.data.materials:
		if mat.name.startswith(("tint_suit", "tint_accent")):
			color = accent if mat.name.startswith("tint_accent") else shell
			socket = mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"]
			socket.default_value = (*_lin(_rgb(color)), 1)
	scene = bpy.context.scene
	bpy.data.objects["pick_axe"].hide_render = True
	target = Vector((0, 0, HIP + HELMET - 0.07))
	bpy.ops.object.camera_add(location=target + Vector((-1.4, -4, 0.56)))
	scene.camera = bpy.context.object
	scene.camera.rotation_euler = (target - scene.camera.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera.data.type = "ORTHO"
	scene.camera.data.ortho_scale = FRAME_METRES
	for location, power in [((-3, -4, 5), 365), ((3, -2, 3), 165), ((1, 3, 5), 520)]:
		bpy.ops.object.light_add(type="AREA", location=location)
		light = bpy.context.object
		light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()
		light.data.energy = power
		light.data.size = 3
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 12
	scene.render.film_transparent = True
	scene.render.resolution_x = scene.render.resolution_y = PORTRAIT_SIZE
	scene.render.resolution_percentage = 100
	scene.render.image_settings.file_format = "PNG"
	scene.render.image_settings.color_mode = "RGBA"
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
