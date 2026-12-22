shader_type spatial;
// One footprint per instance (FootprintView): a sole and a heel multiplied over the ground, so it keeps the
// surface's colour and light. COLOR is the surface tint, INSTANCE_CUSTOM.r the game second it was made.
render_mode blend_mul, unshaded, depth_draw_never, fog_disabled, shadows_disabled;

uniform float now = 0.0;  // game seconds (GameClock.elapsed)
uniform float fade_seconds = 90.0;
uniform float fade_hold = 0.5;  // share of fade_seconds at full strength

const vec2 SOLE_AT = vec2(0.5, 0.66);  // UV; +v is the walking direction
const vec2 SOLE_RADIUS = vec2(0.46, 0.32);
const vec2 HEEL_AT = vec2(0.5, 0.17);
const vec2 HEEL_RADIUS = vec2(0.36, 0.16);
const float SOFT_EDGE = 0.3;  // share of a radius that feathers out

varying float strength;

void vertex() {
	float age = now - INSTANCE_CUSTOM.r;
	strength = 1.0 - smoothstep(fade_hold * fade_seconds, fade_seconds, age);
	if (age < 0.0 || age >= fade_seconds) {
		VERTEX = vec3(0.0);  // faded out: draw nothing
	}
}

float oval(vec2 uv, vec2 at, vec2 radius) {
	return 1.0 - smoothstep(1.0 - SOFT_EDGE, 1.0, length((uv - at) / radius));
}

void fragment() {
	float shape = max(oval(UV, SOLE_AT, SOLE_RADIUS), oval(UV, HEEL_AT, HEEL_RADIUS));
	ALBEDO = mix(vec3(1.0), COLOR.rgb, shape * strength);
}
