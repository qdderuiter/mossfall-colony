"""Hand scanner and transparent pulse decal from mockup 238. Dimensions in metres."""
import math
from pathlib import Path

import bpy
import numpy as np

from building_models import CHARCOAL, IVORY, ORANGE, Kit, _batch

PULSE_SIZE = 512  # Preserve smooth arc edges when the pulse expands across several cells.
PIXEL_CENTRE = 0.5  # Sample halfway across each texel to keep opposite edges symmetric.
DISC_DIAMETER = 2  # Map the full texture width onto the unit disc from -1 to +1.
DISC_RADIUS = DISC_DIAMETER / 2  # Shift the origin to the centre of the texture.
INNER_RADIUS = 0.56  # Leave the centre clear so the scanned deposit stays visible.
OUTER_RADIUS = 0.92  # Leave a transparent margin around the echo to avoid clipping.
ARC_COUNT = 4  # Match the four breaks around the outer ring in mockup 238.
GAP_THRESHOLD = 0.96  # Limit gaps to the angles near each cosine peak.
ARC_FADE_SLOPE = 14  # Soften the arc ends without closing the gaps.
PULSE_RGB = (0.025, 0.84, 1)  # Use a more saturated cyan than the lens so the translucent ring stands out on grass.
RING_PEAK = 1.5  # Clipping above full opacity gives both rings a solid centre line.
CORE_FALLOFF = 90  # A steep fade keeps the targeting circle narrow and precise.
ECHO_FALLOFF = 35  # Broader arcs keep the broken outer ring visible at small scales.
HALO_OPACITY = 0.26  # Keep the glow faint enough to see the ground through it.
HALO_WIDTH = 0.08  # Confine the glow to the inner ring so the centre stays clear.
ECHO_OPACITY = 0.55  # Keep the outer echo dimmer than the targeting circle.

SHELL_SEGMENTS = 2  # Preserve broad highlights on the housing, grip and nose.
DETAIL_SEGMENTS = 1  # A single chamfer is enough for smaller parts at item scale.
EMISSION_RGB = (0.12, 0.88, 1.0)  # Tie the lens and screen together with the same cyan.
EMISSION_ROUGHNESS = 0.3  # Keep a soft reflection on the illuminated glass.
EMISSION_STRENGTH = 2.2  # Keep the display legible in daylight.

GRIP = (0, 0.12, 0.25)  # Keep the hand anchor centred in the rubber grip.
LEAN = math.radians(16)  # Rake the handle back from the housing toward the heel.
LENS_Y = -0.39  # Start the pulse at the front face of the lens.
LENS_DEPTH = 0.04  # Let the glass project slightly beyond the rim.
LENS_CENTRE_Y = LENS_Y + LENS_DEPTH / 2  # Keep the front face at the pulse anchor.
BACKPLATE_DEPTH = 0.06  # Close the rear of the housing with a charcoal cap.
BACKPLATE_CENTRE_Y = -LENS_Y - BACKPLATE_DEPTH / 2  # Mirror the lens extent to centre the footprint.
BARREL_Z = 0.57  # Align the lens and pulse anchor with the housing axis.
DISPLAY_CENTRE_Y = 0.09  # Centre the target and corner marks on the screen.
RETICLE_OFFSET = 0.028  # Join each vertical stroke to its horizontal corner mark.


# Box dimensions and centres in metres, grouped by assembly.
HANDLE_BOXES = {
	"hand_scanner_body": ((0.27, 0.26, 0.08), (0, 0.18, 0.04)),
	"heel": ((0.28, 0.27, 0.06), (0, 0.18, 0.096)),
	"grip": ((0.23, 0.21, 0.42), GRIP),
	"rubber": ((0.242, 0.15, 0.33), GRIP),
}
GRIP_BEVEL = 0.035  # Round the handle where the palm rests.
RIB_SIZE = (0.19, 0.045, 0.06)  # Leave a gap between adjacent raised pads.
RIB_HEIGHTS = (-0.08, 0, 0.08)  # Space three pads symmetrically around the grip anchor.
RIB_OFFSET = 0.1  # Seat the pads on the rear face of the handle.

BARREL_BOXES = {
	"rail": ((0.33, 0.62, 0.18), (0, 0.08, 0.495)),
	"backplate": ((0.32, BACKPLATE_DEPTH, 0.235), (0, BACKPLATE_CENTRE_Y, BARREL_Z)),
	"housing": ((0.36, 0.63, 0.27), (0, 0.06, BARREL_Z)),
	"band": ((0.34, 0.07, 0.245), (0, -0.26, BARREL_Z)),
	"nose": ((0.32, 0.1, 0.23), (0, -0.325, BARREL_Z)),
	"rim": ((0.285, 0.06, 0.185), (0, -0.35, BARREL_Z)),
	"switch": ((0.115, 0.08, 0.045), (0, -0.17, 0.71)),
	"screen": ((0.28, 0.34, 0.055), (0, DISPLAY_CENTRE_Y, 0.707)),
	"emit_scanner": ((0.2, LENS_DEPTH, 0.085), (0, LENS_CENTRE_Y, BARREL_Z)),
}
RAIL_BEVEL = 0.04  # Keep a visible seam under the housing.
HOUSING_BEVEL = 0.05  # Soften the main silhouette at the barrel corners.
# Separate the short front key from the longer rear key so both read at item scale.
SIDE_KEY_BOXES = (
	((0.37, 0.13, 0.075), (0, -0.14, 0.545)),
	((0.37, 0.21, 0.075), (0, 0.22, 0.545)),
)

# Torus radii and centre, followed by the corner strokes that frame it.
TARGET_TORUS = (0.05, 0.009, (0, DISPLAY_CENTRE_Y, 0.736))
RETICLE_X = (-0.09, 0.09)  # Mirror the corner marks across the screen.
RETICLE_Y = (-0.01, 0.19)  # Leave equal margins above and below the target.
RETICLE_Z = 0.737  # Lift the strokes clear of the screen surface.
RETICLE_STROKES = {
	"horizontal": (0.05, 0.016, 0.012),
	"vertical": (0.016, 0.045, 0.012),
}


def _pulse(path):
	# Sample pixel centres in a unit disc so a decal can scale to either scan range.
	axis = (np.arange(PULSE_SIZE) + PIXEL_CENTRE) * DISC_DIAMETER / PULSE_SIZE - DISC_RADIUS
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
	for part in [anchor, *details]:
		for modifier in part.modifiers:
			if modifier.type == "BEVEL":
				modifier.segments = SHELL_SEGMENTS if part.name in ("housing", "grip", "nose") else DETAIL_SEGMENTS
	_batch(k, anchor, *details)


def export(path):
	k = Kit()
	hull = k.finish("ivory", IVORY)
	dark = k.finish("charcoal", CHARCOAL)
	trim = k.finish("orange", ORANGE)
	light = k.mat("emit_scanner", EMISSION_RGB, rough=EMISSION_ROUGHNESS, emit=EMISSION_STRENGTH)
	base = k.box("hand_scanner_body", *HANDLE_BOXES["hand_scanner_body"], dark)
	k.box("heel", *HANDLE_BOXES["heel"], trim)
	k.box("grip", *HANDLE_BOXES["grip"], hull, (LEAN, 0, 0), bevel=GRIP_BEVEL)
	k.box("rubber", *HANDLE_BOXES["rubber"], dark, (LEAN, 0, 0))
	for offset in RIB_HEIGHTS:
		# Follow the tilted spine along the back of the handle.
		y = GRIP[1] + RIB_OFFSET - offset * math.tan(LEAN)
		k.box("rib", RIB_SIZE, (0, y, GRIP[2] + offset), trim, (LEAN, 0, 0))
	k.box("rail", *BARREL_BOXES["rail"], dark, bevel=RAIL_BEVEL)
	k.box("backplate", *BARREL_BOXES["backplate"], dark)
	k.box("housing", *BARREL_BOXES["housing"], hull, bevel=HOUSING_BEVEL)
	for size, centre in SIDE_KEY_BOXES:
		k.box("side_key", size, centre, trim)
	k.box("band", *BARREL_BOXES["band"], trim)
	k.box("nose", *BARREL_BOXES["nose"], hull)
	k.box("rim", *BARREL_BOXES["rim"], dark)
	k.box("switch", *BARREL_BOXES["switch"], dark)
	k.box("screen", *BARREL_BOXES["screen"], dark)
	# Keep the base at index 0 as the anchor for the static shell.
	_batch_scanner(k, base, k.objs[1:])

	lens = k.box("emit_scanner", *BARREL_BOXES["emit_scanner"], light)
	k.torus("target", *TARGET_TORUS, light)
	for x in RETICLE_X:
		for y in RETICLE_Y:
			k.box("reticle", RETICLE_STROKES["horizontal"], (x, y, RETICLE_Z), light)
			# Choose the offset sign so each corner extends toward the display centre.
			stroke_y = y + math.copysign(RETICLE_OFFSET, DISPLAY_CENTRE_Y - y)
			k.box("reticle", RETICLE_STROKES["vertical"], (x, stroke_y, RETICLE_Z), light)
	# The lens at index 1 anchors the glowing details separately from the shell at index 0.
	_batch_scanner(k, lens, k.objs[2:])
	k.empty("anchor_grip", GRIP)
	k.empty("anchor_pulse", (0, LENS_Y, BARREL_Z))
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_animations=False)
	_pulse(Path(path).with_name("pulse_ring.png"))
