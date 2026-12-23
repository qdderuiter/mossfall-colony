shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// The glowing air around the falling pod: a thin shell that wraps the shield, streaks that tear off it and a
// smoky wake. It walks through the volume per pixel, so the sheath has no surface that could show an edge.

#include "res://scripts/cinematic/volume.gdshaderinc"

const int STEPS = 40;
const float REACH = 4.4;  // Metres from the flight axis to the edge of the volume.
const float TAIL = 26.0;  // Metres of wake.
const float LEAD = 0.55;  // How far the shock stands off in front of the shield.
const float STREAM = 15.0;  // Metres per second the streaks run back.
const float ENERGY_CAP = 2.1;  // No pixel of plasma gets brighter than this, whatever the angle.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D flow_noise : repeat_enable, filter_linear;
uniform vec3 nose = vec3(0.0);  // Middle of the heat shield, in world space.
uniform vec3 wind = vec3(0.0, 1.0, 0.0);  // Unit vector, from the shield toward the wake.
uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float clock = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 burn(float hotness) {
	vec3 color = mix(vec3(0.42, 0.030, 0.050), vec3(1.0, 0.25, 0.040), smoothstep(0.0, 0.42, hotness));
	return mix(color, vec3(1.0, 0.78, 0.46), smoothstep(0.42, 1.0, hotness));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 spot = seen_point(depth_texture, SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float limit = length(spot - eye);
	vec3 ray = normalize(spot - eye);

	// Where the ray enters and leaves the cylinder that holds the wake.
	vec3 from_nose = eye - nose;
	float along_eye = dot(from_nose, wind);
	float along_ray = dot(ray, wind);
	vec3 across_eye = from_nose - wind * along_eye;
	vec3 across_ray = ray - wind * along_ray;
	float a = max(dot(across_ray, across_ray), 0.00001);
	float b = dot(across_eye, across_ray);
	float c = dot(across_eye, across_eye) - REACH * REACH;
	float root = b * b - a * c;
	vec3 glow = vec3(0.0);
	float smoke = 0.0;
	if (root > 0.0) {
		root = sqrt(root);
		float from = max((-b - root) / a, 0.05);
		float to = min((-b + root) / a, limit);
		float slope = abs(along_ray) < 0.0001 ? 0.0001 : along_ray;
		float front = (-LEAD - along_eye) / slope;
		float back = (TAIL - along_eye) / slope;
		from = max(from, min(front, back));
		to = min(to, max(front, back));
		float stride = max(to - from, 0.0) / float(STEPS);
		float at = from + stride * interleaved_noise(FRAGCOORD.xy);
		vec3 side = normalize(cross(wind, vec3(0.31, 0.17, 0.93)));
		vec3 up = cross(side, wind);
		for (int i = 0; i < STEPS && stride > 0.0; i++) {
			vec3 here = from_nose + ray * at;
			at += stride;
			float s = dot(here, wind);
			vec3 across = here - wind * s;
			float r = length(across);
			vec2 round = vec2(dot(across, side), dot(across, up));
			// Noise drawn out along the flow and carried back with it.
			vec3 flow = vec3(round * 0.21, s * 0.028 - clock * STREAM * 0.028);
			float streak = texture(flow_noise, flow).r;
			float lick = texture(flow_noise, flow * vec3(2.6, 2.6, 2.2) + 0.37).r;
			float shell = 1.22 * sqrt(max(s + LEAD, 0.0)) * (1.0 - 0.10 * smoothstep(2.0, 9.0, s));
			shell += (lick - 0.5) * 0.34 * smoothstep(0.0, 2.5, s);
			float thickness = 0.10 + 0.075 * max(s, 0.0);
			float off = (r - shell) / thickness;
			float sheath = exp(-off * off) * mix(1.0, smoothstep(0.44, 0.72, streak) * 1.9, smoothstep(-0.1, 1.1, s));
			sheath *= exp(-max(s, 0.0) * 0.19);
			float wake = exp(-r * r / (0.42 + 0.16 * max(s, 0.0))) * smoothstep(1.5, 3.4, s) * exp(-s * 0.13);
			wake *= smoothstep(0.36, 0.74, mix(streak, lick, 0.4));
			float hotness = clamp(1.05 - 0.13 * max(s, 0.0) - 0.30 * abs(off) + 0.7 * (lick - 0.5), 0.0, 1.0);
			glow += burn(hotness) * (sheath * 0.85 + wake * 0.75) * stride * (1.0 - smoke);
			smoke += (1.0 - smoke) * (1.0 - exp(-wake * smoothstep(3.0, 9.0, s) * stride * 0.35));
		}
	}
	glow *= heat;
	glow = glow / (1.0 + max(glow.r, max(glow.g, glow.b)) / ENERGY_CAP);
	ALBEDO = glow + vec3(0.050, 0.030, 0.030) * smoke * heat;
	ALPHA = smoke * heat * 0.7;
}
