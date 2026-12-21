shader_type spatial;
render_mode unshaded, depth_draw_never;

#include "res://scripts/cinematic/field.gdshaderinc"

instance uniform vec3 sunlight;
varying vec3 globe;

void vertex() {
	globe = normalize(VERTEX);
}

void fragment() {
	vec3 p = normalize(globe);
	vec3 radial = normalize(mat3(MODEL_MATRIX) * p);
	float day = smoothstep(-0.26, 0.37, dot(radial, sunlight));
	// Shear the banks into broad ribbons, with a little curl along each edge.
	float drift = TIME * 0.006;
	p.xz = mat2(vec2(cos(drift), sin(drift)), vec2(-sin(drift), cos(drift))) * p.xz;
	p.y += 0.17 * field(p * 5.0);
	vec3 wind = p * vec3(5.5, 17.0, 5.5);
	float vapor = field(wind) + 0.44 * field(wind * 2.4) + 0.19 * field(wind * 5.0);
	float cloud = smoothstep(0.99, 1.22, vapor);

	// Fade both edges of the shell. Its brightest band lies just over the ground limb.
	float facing = max(dot(NORMAL, VIEW), 0.0);
	float edge = smoothstep(0.0, 0.26, facing);
	float rim = 1.0 - smoothstep(0.20, 0.42, facing);
	vec3 air = mix(vec3(0.045, 0.24, 0.54), vec3(0.33, 0.82, 0.97), day);
	vec3 mist = mix(vec3(0.083, 0.14, 0.25), vec3(0.94, 0.88, 0.75), day);
	ALBEDO = mix(mist, air, rim);
	ALPHA = edge * mix(cloud * 0.78, 0.52 + day * 0.37, rim);
}
