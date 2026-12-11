shader_type canvas_item;
// Sits the rendered deposits and trees into the ground instead of on top of it:
// the lowest pixels of each silhouette pick up soil colour and fray into the
// dirt patch the terrain shader paints underneath, and the studio-lit render
// is graded toward the softer light of the painted world.

uniform vec3 soil = vec3(0.30, 0.24, 0.18);
uniform float sink_px = 34.0;      // how far up from the bottom edge the soil reaches, in sheet pixels
uniform float saturation = 0.88;
uniform bool baked_ground = false;  // deposits carry their own soil mound and grass in the render
uniform float cell_h = 640.0;       // sheet cell height in px
uniform float ground = 560.0;       // ground point of the sprite inside its cell, from the cell top
uniform float reach_px = 70.0;      // how far above the ground point the soil reaches
uniform vec3 ambient = vec3(0.96, 1.0, 0.95);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.01) discard;
	if (baked_ground) {
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		COLOR = vec4(mix(vec3(lum), c.rgb, saturation) * ambient, c.a);
	} else {
	// How much of the silhouette lies below this pixel: little = near the bottom edge.
	float below = 0.0;
	for (int i = 1; i <= 6; i++) {
		float k = float(i) / 6.0;
		below += texture(TEXTURE, UV + vec2(0.0, k * sink_px) * TEXTURE_PIXEL_SIZE).a;
	}
	below /= 6.0;
	float contact = 1.0 - smoothstep(0.15, 0.95, below);
	// Only the base near the ground line takes soil; overhanging leaves stay clean.
	vec2 tex_px = 1.0 / TEXTURE_PIXEL_SIZE;
	float y = mod(UV.y * tex_px.y, cell_h);
	contact *= smoothstep(ground - reach_px, ground - 8.0, y);
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	float n = vnoise(px * 0.18) * 0.65 + vnoise(px * 0.6) * 0.35;
	// soil creeps up the base unevenly
	float dirt = smoothstep(0.25, 0.75, contact + (n - 0.5) * 0.7);
	vec3 rgb = c.rgb;
	float l = dot(rgb, vec3(0.299, 0.587, 0.114));
	rgb = mix(vec3(l), rgb, saturation) * ambient;
	rgb = mix(rgb, soil * (0.7 + 0.6 * n), dirt * 0.8);
	rgb *= 1.0 - contact * 0.45;  // ambient occlusion where it meets the ground
	// the very bottom edge breaks up into the soil instead of a clean cut-out
	float fray = smoothstep(0.75, 1.0, contact) * smoothstep(0.35, 0.75, n);
	COLOR = vec4(rgb, c.a * (1.0 - fray));
	}
}
