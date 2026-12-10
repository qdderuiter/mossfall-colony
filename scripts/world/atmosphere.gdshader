shader_type canvas_item;
render_mode blend_premul_alpha;
// Screen-space air: a warm sun glow from the upper left, slow soft light shafts,
// and a gentle teal haze toward the edges. Tranquil, never in the way.

uniform float sun = 1.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	vec2 sun_pos = vec2(-0.1, -0.15);
	float to_sun = length((uv - sun_pos) * vec2(1.0, 0.75));

	// warm glow that falls off across the screen
	vec3 light = vec3(1.0, 0.93, 0.72) * smoothstep(1.25, 0.0, to_sun) * 0.10 * sun;

	// light shafts fanning out from the sun
	vec2 d = uv - sun_pos;
	float ang = atan(d.y, d.x);
	float shafts = noise1(ang * 22.0 + t * 0.05) * noise1(ang * 9.0 - t * 0.03 + 4.0);
	shafts = smoothstep(0.2, 0.75, shafts) * smoothstep(1.4, 0.25, to_sun);
	light += vec3(1.0, 0.95, 0.78) * shafts * 0.07 * sun;

	// edges sink into a soft teal haze (deep blue at night)
	float edge = smoothstep(0.45, 1.05, length((uv - 0.5) * vec2(1.25, 1.0)));
	vec3 haze = mix(vec3(0.02, 0.06, 0.16), vec3(0.10, 0.30, 0.32), sun);
	float a = edge * mix(0.35, 0.22, sun);

	COLOR = vec4(light + haze * a, a);
}
