shader_type canvas_item;
// Washes out and shades the frozen world while the game is paused, darker towards the edges.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float saturation = 0.45;
uniform float brightness = 0.92;
uniform vec4 centre_shade : source_color;
uniform vec4 edge_shade : source_color;
uniform vec2 centre = vec2(0.5, 0.45);

void fragment() {
	vec3 col = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, saturation) * brightness;
	// 0 at the centre, 1 at the farthest corner.
	float d = length((UV - centre) / max(centre, 1.0 - centre)) / sqrt(2.0);
	vec4 shade = mix(centre_shade, edge_shade, clamp(d, 0.0, 1.0));
	COLOR = vec4(mix(col, shade.rgb, shade.a), 1.0);
}
