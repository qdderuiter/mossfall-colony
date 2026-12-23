shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// Walks through the cloud layer for every pixel, so the pod and the camera can plunge into it without a card
// ever showing its edge.

#include "res://scripts/cinematic/cloud_deck.gdshaderinc"
#include "res://scripts/cinematic/volume.gdshaderinc"

const int STEPS = 44;
const int LIGHT_STEPS = 3;
const float LIGHT_STEP = 26.0;  // Metres between two looks toward the sun.
const float REACH = 1500.0;  // Clouds past this are left to the sky.
const float THICKNESS = 0.050;  // Light lost per metre of full density.
const vec3 LIT = vec3(1.06, 0.92, 0.74);
const vec3 SHADE = vec3(0.23, 0.33, 0.53);

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sunlight = vec3(0.0, 1.0, 0.0);
uniform float clock = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 spot = seen_point(depth_texture, SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float limit = min(length(spot - eye), REACH);
	vec3 ray = normalize(spot - eye);
	float rise = abs(ray.y) < 0.0001 ? 0.0001 : ray.y;
	float to_bottom = (DECK_BOTTOM - eye.y) / rise;
	float to_top = (DECK_TOP - eye.y) / rise;
	float from = max(min(to_bottom, to_top), 0.0);
	float to = min(max(to_bottom, to_top), limit);

	vec3 light = vec3(0.0);
	float clear = 1.0;
	if (to > from) {
		// Short steps close to the camera, where the eye can follow the wisps.
		float jitter = interleaved_noise(FRAGCOORD.xy);
		float before = from;
		float toward_sun = 0.5 + 0.5 * pow(max(dot(ray, sunlight), 0.0), 4.0);
		for (int i = 0; i < STEPS && clear > 0.02; i++) {
			float share = (float(i) + jitter) / float(STEPS);
			float at = from + (to - from) * share * share;
			vec3 here = eye + ray * at;
			float density = cloud_density(here, clock);
			float stride = at - before;
			before = at;
			if (density > 0.001) {
				float above = 0.0;
				for (int j = 1; j <= LIGHT_STEPS; j++) {
					above += cloud_density(here + sunlight * LIGHT_STEP * float(j), clock);
				}
				float sun = exp(-above * 1.25) * (0.62 + 0.38 * toward_sun);
				float kept = exp(-density * THICKNESS * stride);
				float haze = 1.0 - exp(-at * 0.0011);
				vec3 color = mix(mix(SHADE, LIT, sun), vec3(0.62, 0.66, 0.70), haze);
				light += clear * (1.0 - kept) * color;
				clear *= kept;
			}
		}
	}
	float fade = 1.0 - smoothstep(REACH * 0.45, REACH, from);
	ALBEDO = light * fade;
	ALPHA = (1.0 - clear) * fade;
}
