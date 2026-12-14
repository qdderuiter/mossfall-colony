// Ripe berries and petals (ForageView): the plant's colour with a slow glow that travels across it.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 tint : source_color = vec4(1.0);

global uniform float anim_time;  // GameClock: stops on pause

const float RATE = 2.4;  // glow speed, radians per second
const float SPREAD = 3.0;  // phase change per metre, so neighbouring berries don't pulse together
const float GLOW_BASE = 0.12;  // steady glow that keeps the colour readable at night
const float GLOW_PEAK = 0.45;  // extra glow at the top of a pulse

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float pulse = pow(0.5 + 0.5 * sin(anim_time * RATE + (world_pos.x + world_pos.z) * SPREAD), 3.0);
	ALBEDO = tint.rgb;
	ROUGHNESS = 0.55;
	EMISSION = tint.rgb * (GLOW_BASE + GLOW_PEAK * pulse);
}
