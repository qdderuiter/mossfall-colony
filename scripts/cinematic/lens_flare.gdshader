shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// A full-screen pass before tonemapping, so the flare rolls off softly like the rest of the light.

uniform vec2 sun_uv = vec2(0.5);  // Screen position of the sun, 0 to 1.
uniform float strength = 0.0;  // Visible share of the sun, 0 to 1.

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float ghost(vec2 p, vec2 centre, float size, float rim) {
	float away = length(p - centre) / size;
	return (1.0 - smoothstep(0.70, 1.0, away)) * mix(1.0, smoothstep(0.35, 1.0, away), rim);
}

void fragment() {
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 stretch = vec2(aspect, 1.0);
	vec2 p = (SCREEN_UV - 0.5) * stretch;
	vec2 sun = (sun_uv - 0.5) * stretch;
	vec2 away = p - sun;
	float distance_to_sun = length(away);

	vec3 light = vec3(1.0, 0.50, 0.20) * 0.115 * exp(-3.2 * distance_to_sun);
	// An anamorphic streak, warm at the sun and cooling toward the frame edge.
	float reach = exp(-1.9 * abs(away.x));
	float line = exp(-abs(away.y) * 210.0) + 0.16 * exp(-abs(away.y) * 34.0);
	light += mix(vec3(0.30, 0.50, 1.0), vec3(1.0, 0.66, 0.34), reach) * line * reach * 0.42;
	// Reflections inside the lens line up through the middle of the frame.
	light += vec3(1.0, 0.45, 0.16) * 0.020 * ghost(p, sun * 0.46, 0.055, 0.5);
	light += vec3(0.95, 0.62, 0.30) * 0.012 * ghost(p, sun * 0.18, 0.105, 0.8);
	light += vec3(0.30, 0.85, 0.80) * 0.013 * ghost(p, -sun * 0.34, 0.040, 0.3);
	light += vec3(0.95, 0.50, 0.28) * 0.011 * ghost(p, -sun * 0.72, 0.150, 0.9);
	light += vec3(0.35, 0.60, 1.0) * 0.009 * ghost(p, -sun * 1.15, 0.240, 0.95);
	ALBEDO = light * strength;
}
