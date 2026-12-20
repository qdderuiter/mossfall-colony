"""Hand scanner and transparent pulse decal from mockup 238. Dimensions in metres."""
import math
from pathlib import Path

import bpy
import numpy as np

from building_models import CHARCOAL, IVORY, ORANGE, Kit, _batch

PULSE_SIZE = 512  # Preserve smooth arc edges when the pulse expands across several cells.
INNER_RADIUS = 0.56  # Leave the centre clear so the scanned deposit stays visible.
OUTER_RADIUS = 0.92  # Leave a transparent margin around the echo to avoid clipping.
ARC_COUNT = 4  # Match the four breaks around the outer ring in mockup 238.
GAP_THRESHOLD = 0.96  # Limit gaps to the angles near each cosine peak.
ARC_FADE_SLOPE = 14  # Soften the arc ends without closing the gaps.
PULSE_RGB = (0.025, 0.84, 1)  # Match the cyan light from the scanner lens.
RING_PEAK = 1.5  # Clipping above full opacity gives both rings a solid centre line.
CORE_FALLOFF = 90  # A steep fade keeps the targeting circle narrow and precise.
ECHO_FALLOFF = 35  # Broader arcs keep the broken outer ring visible at small scales.
HALO_OPACITY = 0.26  # Keep the glow faint enough to see the ground through it.
HALO_WIDTH = 0.08  # Confine the glow to the inner ring so the centre stays clear.
ECHO_OPACITY = 0.55  # Keep the outer echo dimmer than the targeting circle.
GRIP = (0, 0.12, 0.25)  # Keep the hand anchor centred in the rubber grip.
LEAN = math.radians(16)  # Rake the handle back from the housing toward the heel.
LENS_Y = -0.39  # Start the pulse at the front face of the lens.
BARREL_Z = 0.57  # Align the lens and pulse anchor with the housing axis.
DISPLAY_CENTRE_Y = 0.09  # Centre the target and corner marks on the screen.
RETICLE_OFFSET = 0.028  # Join each vertical stroke to its horizontal corner mark.


def _pulse(path):
	# Sample pixel centres in a unit disc so a decal can scale to either scan range.
	axis = (np.arange(PULSE_SIZE) + 0.5) * 2 / PULSE_SIZE - 1
	radius = np.hypot(axis[:, None], axis)
	angle = np.arctan2(axis[:, None], axis)
	# A broken outer echo surrounds the brighter, continuous targeting circle.
	arcs = np.clip(ARC_FADE_SLOPE * (GAP_THRESHOLD - np.cos(ARC_COUNT * angle)), 0, 1)
	core = np.clip(RING_PEAK - abs(radius - INNER_RADIUS) * CORE_FALLOFF, 0, 1)
	echo = np.clip(RING_PEAK - abs(radius - OUTER_RADIUS) * ECHO_FALLOFF, 0, 1)
	halo = HALO_OPACITY * np.exp(-((radius - INNER_RADIUS) / HALO_WIDTH) ** 2)
	pixels = np.empty((PULSE_SIZE, PULSE_SIZE, 4), dtype=np.float32)
	pixels[:, :, :3] = PULSE_RGB
	pixels[:, :, 3] = np.minimum(1, core + halo + ECHO_OPACITY * echo * arcs)
	image = bpy.data.images.new("pulse_ring", PULSE_SIZE, PULSE_SIZE, alpha=True)
	image.pixels.foreach_set(pixels.ravel())
	image.filepath_raw = str(path)
	image.file_format = "PNG"
	image.save()


def _batch_scanner(k, anchor, details):
	# A single chamfer reads at item scale. Keep broader highlights on the housing.
	for part in [anchor, *details]:
		for modifier in part.modifiers:
			if modifier.type == "BEVEL":
				modifier.segments = 2 if part.name in ("housing", "grip", "nose") else 1
	_batch(k, anchor, *details)


def export(path):
	k = Kit()
	hull = k.finish("ivory", IVORY)
	dark = k.finish("charcoal", CHARCOAL)
	trim = k.finish("orange", ORANGE)
	light = k.mat("emit_scanner", (0.12, 0.88, 1.0), rough=0.3, emit=2.2)
	base = k.box("hand_scanner_body", (0.27, 0.26, 0.08), (0, 0.18, 0.04), dark)
	k.box("heel", (0.28, 0.27, 0.06), (0, 0.18, 0.096), trim)
	k.box("grip", (0.23, 0.21, 0.42), GRIP, hull, (LEAN, 0, 0), bevel=0.035)
	k.box("rubber", (0.242, 0.15, 0.33), GRIP, dark, (LEAN, 0, 0))
	for offset in (-0.08, 0, 0.08):
		# Follow the tilted spine along the back of the handle.
		y = GRIP[1] + 0.1 - offset * math.tan(LEAN)
		k.box("rib", (0.19, 0.045, 0.06), (0, y, GRIP[2] + offset), trim, (LEAN, 0, 0))
	k.box("rail", (0.33, 0.62, 0.18), (0, 0.08, 0.495), dark, bevel=0.04)
	# Match the lens extent at the rear to centre the footprint.
	k.box("backplate", (0.32, 0.06, 0.235), (0, -LENS_Y - 0.03, BARREL_Z), dark)
	k.box("housing", (0.36, 0.63, 0.27), (0, 0.06, BARREL_Z), hull, bevel=0.05)
	for y, length in ((-0.14, 0.13), (0.22, 0.21)):
		k.box("side_key", (0.37, length, 0.075), (0, y, 0.545), trim)
	k.box("band", (0.34, 0.07, 0.245), (0, -0.26, BARREL_Z), trim)
	k.box("nose", (0.32, 0.1, 0.23), (0, -0.325, BARREL_Z), hull)
	k.box("rim", (0.285, 0.06, 0.185), (0, -0.35, BARREL_Z), dark)
	k.box("switch", (0.115, 0.08, 0.045), (0, -0.17, 0.71), dark)
	k.box("screen", (0.28, 0.34, 0.055), (0, DISPLAY_CENTRE_Y, 0.707), dark)
	_batch_scanner(k, base, k.objs[1:])

	lens = k.box("emit_scanner", (0.2, 0.04, 0.085), (0, LENS_Y + 0.02, BARREL_Z), light)
	k.torus("target", 0.05, 0.009, (0, DISPLAY_CENTRE_Y, 0.736), light)
	for x in (-0.09, 0.09):
		for y in (-0.01, 0.19):
			k.box("reticle", (0.05, 0.016, 0.012), (x, y, 0.737), light)
			# Choose the offset sign so each corner extends toward the display centre.
			k.box("reticle", (0.016, 0.045, 0.012), (x, y + math.copysign(RETICLE_OFFSET, DISPLAY_CENTRE_Y - y), 0.737), light)
	_batch_scanner(k, lens, k.objs[2:])
	k.empty("anchor_grip", GRIP)
	k.empty("anchor_pulse", (0, LENS_Y, BARREL_Z))
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_animations=False)
	_pulse(Path(path).with_name("pulse_ring.png"))
