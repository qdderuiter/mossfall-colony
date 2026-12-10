shader_type canvas_item;
// Recolors the rendered colonist sprite. The sprite was rendered with the suit,
// visor and accent trim in neutral grey; the mask sheet says which is which
// (R = suit, G = visor, B = accent trim and lights). See tools/blender/.

uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec4 suit_color : source_color = vec4(0.95, 0.92, 0.85, 1.0);
uniform vec4 accent_color : source_color = vec4(0.25, 0.75, 0.85, 1.0);

// Albedos used for the grey parts in Blender (linear).
const float SUIT_BASE = 0.78;
const float ACCENT_BASE = 0.8;

vec3 to_linear(vec3 c) { return pow(c, vec3(2.2)); }
vec3 to_srgb(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 m = texture(mask_tex, UV).rgb;
	vec3 lin = to_linear(c.rgb);
	vec3 suit = min(to_linear(suit_color.rgb) / SUIT_BASE, vec3(1.3));
	vec3 accent = to_linear(accent_color.rgb);
	vec3 tinted = lin * mix(vec3(1.0), suit, m.r);
	// Keep glossy highlights on the polished shell white instead of tinting them.
	float highlight = smoothstep(0.8, 1.0, max(max(c.r, c.g), c.b)) * m.r;
	tinted = mix(tinted, lin, highlight * 0.75);
	// Visor: mostly accent-tinted reflection, with some neutral gold-glass left in.
	tinted *= mix(vec3(1.0), mix(accent * 1.5, vec3(1.1, 0.95, 0.75), 0.3), m.g);
	tinted *= mix(vec3(1.0), accent / ACCENT_BASE, m.b);
	COLOR = vec4(to_srgb(tinted), c.a) * COLOR;
}
