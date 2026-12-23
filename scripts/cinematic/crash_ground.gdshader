shader_type spatial;
render_mode specular_disabled;

// The meadow the pod lands in. It opens the furrow behind the pod, pushes a wall of soil in front of it and
// rises into hills far behind.

#include "res://scripts/cinematic/field.gdshaderinc"

const float FURROW_HALF_WIDTH = 0.80;
const float FURROW_DEPTH = 0.30;
const float BANK_HEIGHT = 0.34;  // Soil thrown up along both sides.
const float BANK_OFFSET = 1.05;  // Metres from the middle of the furrow to the top of its bank.
const float PUSHED_HEIGHT = 0.42;  // Soil heaped up in front of the pod.

uniform float head = -1000.0;  // How far along x the pod has ploughed.
uniform vec4 cuts = vec4(0.0);  // Where the furrow starts and stops: the first touch in xy, the slide in zw.
uniform float push = 0.0;  // 0 to 1, how much soil rides ahead of the pod.
uniform sampler2D detail : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 spot;
varying float dug;  // Share of bare soil, 0 to 1.

float open_between(float x, float from, float to) {
	return smoothstep(from - 0.1, from + 0.9, x) * (1.0 - smoothstep(to - 0.7, to + 0.2, x));
}

float rolling(vec2 p) {
	float near = 0.5 * (layers(vec3(p.x, 0.0, p.y) * 0.05, 3) - 0.5) * smoothstep(2.0, 12.0, abs(p.y));
	float far = smoothstep(-45.0, -330.0, p.y);
	float hills = layers(vec3(p.x * 0.010, 3.0, p.y * 0.010), 4);
	float crags = layers(vec3(p.x * 0.034, 8.0, p.y * 0.034), 3);
	return near + far * (2.0 + 46.0 * hills * hills + 15.0 * crags);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float clods = layers(spot * vec3(2.3, 0.0, 2.3), 3);
	float done = 1.0 - smoothstep(head - 0.3, head + 0.3, spot.x);
	float cut = max(open_between(spot.x, cuts.x, cuts.y) * 0.75, open_between(spot.x, cuts.z, cuts.w)) * done;
	float side = abs(spot.z);
	float channel = 1.0 - smoothstep(FURROW_HALF_WIDTH * 0.6, FURROW_HALF_WIDTH, side);
	float bank = bump(side - BANK_OFFSET, 0.30);
	float wall = push * bump(spot.x - head - 0.75, 0.42) * bump(spot.z, 0.95);
	float height = cut * (BANK_HEIGHT * bank * (0.25 + 1.5 * clods) - FURROW_DEPTH * channel);
	height += wall * PUSHED_HEIGHT * (0.5 + clods);
	dug = clamp(cut * (channel + 1.4 * bank) + 1.6 * wall, 0.0, 1.0);
	VERTEX.y += height + rolling(spot.xz);
	spot.y = VERTEX.y;
}

void fragment() {
	vec3 p = vec3(spot.x, 0.0, spot.z);
	float broad = layers(p * 0.16, 3);
	float fine = layers(p * 1.7, 3);
	vec4 turf = texture(detail, spot.xz / 5.88);  // One tile of MeadowDetail spans four cells of 1.47 m.
	vec3 meadow = mix(vec3(0.075, 0.215, 0.052), vec3(0.225, 0.36, 0.072), smoothstep(0.3, 0.7, broad));
	meadow *= 0.72 + 0.56 * turf.r;
	// The hills carry jungle, and gold where they stand highest.
	float woods = smoothstep(-55.0, -110.0, spot.z);
	vec3 hills = mix(vec3(0.020, 0.13, 0.062), vec3(0.075, 0.23, 0.062), layers(p * 0.11, 3));
	hills = mix(hills, vec3(0.62, 0.42, 0.13), smoothstep(13.0, 24.0, spot.y + 7.0 * (layers(p * 0.05, 3) - 0.5)));
	vec3 soil = mix(vec3(0.125, 0.062, 0.030), vec3(0.34, 0.185, 0.090), fine);
	float bare = smoothstep(0.30, 0.62, dug + 0.5 * (fine - 0.5));
	ALBEDO = mix(mix(meadow, hills, woods), soil, bare);
	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = normalize(mix(NORMAL, facet, max(bare, woods)));
	ROUGHNESS = 1.0;
}
