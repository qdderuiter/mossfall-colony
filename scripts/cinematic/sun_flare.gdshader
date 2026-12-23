shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// The disc and its corona. lens_flare.gdshader adds what happens inside the lens.

void vertex() {
	// Face the camera but retain world depth so the planet can eclipse the sun.
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0),
			vec4(0, 0, size, 0), MODELVIEW_MATRIX[3]);
}

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(0.6, 1.0, radius);
	float disc = 1.0 - smoothstep(0.034, 0.066, radius);
	float corona = 0.55 * exp(-13.0 * radius) + 0.075 * exp(-3.6 * radius);
	ALBEDO = edge * (vec3(1.0, 0.90, 0.70) * disc * 9.0 + vec3(1.0, 0.55, 0.22) * corona * 1.6);
}
