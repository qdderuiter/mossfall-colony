shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix;
// Soft see-through silhouette for a colonist hidden behind a tall machine or palm.
// Used as a material_overlay on the colonist meshes: it draws on top of everything, but
// keeps only the fragments that something nearer than the colonist covers (read from the
// depth texture), so a visible colonist is left untouched. Works in Forward+ and Compatibility.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 tint : source_color = vec4(0.45, 0.85, 0.95, 1.0);
uniform float strength = 1.0;  // 0..1, settlers use less than players
uniform float fill = 0.5;  // alpha of the see-through body
uniform float rim = 0.55;  // extra alpha along the silhouette edge
uniform float bias_m = 0.2;  // metres something must be in front before the silhouette shows

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float scene_dist = -view.z;
	float mine_dist = -VERTEX.z;
	float hidden = smoothstep(bias_m, bias_m * 2.5, mine_dist - scene_dist);
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), edge * 0.5);
	ALPHA = clamp((fill + rim * edge) * hidden * strength, 0.0, 1.0);
}
