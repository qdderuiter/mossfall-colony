shader_type spatial;
// One dust puff per instance (FootprintView): a soft disc that grows, rises and thins out. The camera looks
// down, so a flat quad needs no billboard. INSTANCE_CUSTOM.r is the game second it was made.
render_mode blend_mix, depth_draw_never, shadows_disabled, specular_disabled;

uniform float now = 0.0;  // game seconds (GameClock.elapsed)
uniform float life_seconds = 0.8;

const float START_SCALE = 0.4;  // of the quad, growing to 1
const float RISE_M = 0.3;
const float OPACITY = 0.45;

varying float life;  // 0 new, 1 gone

void vertex() {
	float age = now - INSTANCE_CUSTOM.r;
	life = clamp(age / life_seconds, 0.0, 1.0);
	VERTEX.xz *= mix(START_SCALE, 1.0, life);
	VERTEX.y += RISE_M * life;
	if (age < 0.0 || age >= life_seconds) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float disc = 1.0 - smoothstep(0.3, 1.0, length(UV - vec2(0.5)) * 2.0);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = disc * (1.0 - life) * OPACITY;
}
