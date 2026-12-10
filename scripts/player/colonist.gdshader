shader_type canvas_item;
// Recolors the rendered colonist sprite. The sprite was rendered with the suit,
// visor and accent trim in neutral grey; the mask sheet says which is which
// (R = suit, G = visor, B = accent trim and lights). See tools/blender/.

uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec4 suit_color : source_color = vec4(0.95, 0.92, 0.85, 1.0);
uniform vec4 accent_color : source_color = vec4(0.25, 0.75, 0.85, 1.0);
uniform float outline_px = 3.0;  // soft dark edge so the colonist reads against busy ground
uniform vec4 outline_color : source_color = vec4(0.06, 0.08, 0.10, 0.55);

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
	vec3 rgb = to_srgb(tinted);
	// Only the body counts for the outline, not the soft baked ground shadow.
	float body = smoothstep(0.6, 0.9, c.a);
	float near = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 dir = vec2(cos(float(i) * 0.785398), sin(float(i) * 0.785398));
		near = max(near, smoothstep(0.6, 0.9, texture(TEXTURE, UV + dir * outline_px * TEXTURE_PIXEL_SIZE).a));
	}
	float edge = near * (1.0 - body);
	vec4 outc = vec4(rgb, c.a);
	outc = mix(outc, vec4(outline_color.rgb, max(c.a, outline_color.a)), edge);
	COLOR = outc * COLOR;
}
