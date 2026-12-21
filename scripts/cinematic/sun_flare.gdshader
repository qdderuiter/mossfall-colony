shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

void vertex() {
	// Face the camera but retain world depth so the planet can eclipse the sun.
	MODELVIEW_MATRIX = mat4(vec4(1, 0, 0, 0), vec4(0, 1, 0, 0),
			vec4(0, 0, 1, 0), MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float halo = exp(-5.0 * radius);
	float streak = exp(-abs(p.y) * 110.0 - abs(p.x) * 3.0);
	float disc = 1.0 - smoothstep(0.064, 0.075, radius);
	ALBEDO = mix(vec3(0.98, 0.39, 0.095), vec3(1.0, 0.93, 0.71), disc + halo * (1.0 - disc));
	ALPHA = (1.0 - smoothstep(0.65, 1.0, radius)) * max(disc, 0.84 * halo + 0.15 * streak);
}
