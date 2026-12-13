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
uniform float self_radius_m = 0.9;  // the colonist's own limbs and pack lie this close to its origin: never an occluder

// View-space distance of a depth-buffer value at this pixel. The colonist's own depth (FRAGCOORD.z) goes through the
// same function, so a projection or depth-convention quirk (lavapipe, reverse-Z, orthographic) cancels out.
float linear_dist(vec2 uv, float depth, mat4 inv_projection) {
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return -view.z / view.w;
}

void fragment() {
	float scene_dist = linear_dist(SCREEN_UV, texture(depth_tex, SCREEN_UV).x, INV_PROJECTION_MATRIX);
	float mine_dist = linear_dist(SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX);
	// Only something nearer than the whole colonist counts, not one of its own limbs: measure from the model origin.
	float origin_dist = -(VIEW_MATRIX * MODEL_MATRIX[3]).z;
	float margin = origin_dist - scene_dist - self_radius_m;
	float hidden = smoothstep(bias_m, bias_m * 2.5, min(mine_dist - scene_dist, margin + bias_m));
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), edge * 0.5);
	ALPHA = clamp((fill + rim * edge) * hidden * strength, 0.0, 1.0);
}
