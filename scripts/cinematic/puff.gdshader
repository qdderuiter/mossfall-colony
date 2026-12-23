shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// A soft ball of dust or smoke that faces the camera. It is shaded like a round cloud, frayed by noise and
// thinned out where it meets the ground, so it never shows the edge of its card. Colour alpha is its strength.

#include "res://scripts/cinematic/field.gdshaderinc"
#include "res://scripts/cinematic/volume.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sunlight = vec3(0.0, 1.0, 0.0);
uniform vec3 shade : source_color = vec3(0.80, 0.76, 0.78);  // Multiplies the colour on the side away from the sun.
uniform float contact = 0.5;  // Metres over which a puff thins out in front of something solid.
varying vec4 tint;
varying float seed;
varying vec3 spot;  // In view space. VERTEX itself goes through the model-view matrix once more after vertex().

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	spot = MODELVIEW_MATRIX[3].xyz + VERTEX * size;
	POSITION = PROJECTION_MATRIX * vec4(spot, 1.0);
	tint = COLOR;
	seed = hash_cell(vec3(float(INSTANCE_ID), 4.0, 9.0)) * 40.0;
}

void fragment() {
	vec2 flat_spot = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	float away = length(flat_spot);
	float bulge = sqrt(max(1.0 - away * away, 0.0));
	vec3 normal = vec3(flat_spot, bulge);
	// The billows belong to the puff, so they turn and grow with it.
	float billow = layers(vec3(flat_spot * 1.9, seed) + bulge * 0.6, 4);
	float body = smoothstep(0.98, 0.25, away + (billow - 0.5) * 1.15);
	vec3 light = normalize(mat3(VIEW_MATRIX) * sunlight);
	float lit = smoothstep(-0.55, 0.95, dot(normalize(normal + vec3(billow - 0.5) * 1.6), light));
	vec3 solid = seen_point(depth_texture, SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float gap = length(solid - CAMERA_POSITION_WORLD) - length(spot);
	ALBEDO = tint.rgb * mix(shade, vec3(1.0), lit);
	ALPHA = clamp(tint.a * body * smoothstep(0.0, contact, gap), 0.0, 1.0);
}
