shader_type canvas_item;
// Blurs, darkens and warm-tints the live game behind the pause menu, with a vignette at the edges.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_lod = 2.5;
uniform float blur_radius = 6.0; // px, spread of the extra taps
uniform float darken = 0.55;
uniform vec3 tint : source_color = vec3(0.06, 0.07, 0.16);
uniform float tint_amount = 0.25;
uniform float vignette = 0.4;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur_radius;
	vec3 sum = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += textureLod(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * px, blur_lod).rgb;
		}
	}
	vec3 col = sum / 9.0 * darken;
	col = mix(col, tint, tint_amount);
	float d = distance(SCREEN_UV, vec2(0.5)) * 1.4142;
	col *= 1.0 - vignette * smoothstep(0.45, 1.0, d);
	col += vec3(0.1, 0.05, 0.02) * smoothstep(0.55, 1.0, d) * 0.3; // warm edge glow
	COLOR = vec4(col, 1.0);
}
