shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

// A second skin over the hull that glows where it faces the wind: dull red first, then orange, then nearly white.

uniform vec3 wind = vec3(0.0, 1.0, 0.0);  // Unit vector the air streams along, in world space.
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float flicker = 1.0;
varying vec3 normal_world;

void vertex() {
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float facing = dot(normalize(normal_world), -wind);
	float hot = heat * smoothstep(0.05, 1.0, facing);
	vec3 color = mix(vec3(0.55, 0.035, 0.010), vec3(1.0, 0.30, 0.045), smoothstep(0.10, 0.55, hot));
	color = mix(color, vec3(1.0, 0.72, 0.42), smoothstep(0.60, 1.0, hot));
	ALBEDO = color * hot * hot * 0.85 * flicker;
}
