shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// A round glow that faces the camera: lamp halos and thruster gas. Alpha is its strength.

uniform float falloff = 5.0;
uniform float hot_core = 0.0;  // Share of a small white centre.
uniform float lift = 0.0;  // Metres toward the camera, to clear the lamp it sits on.
instance uniform vec4 tint = vec4(1.0);  // For a single card. The cards of a MultiMesh use their own colour.
varying vec4 light;

void vertex() {
	vec3 centre = MODELVIEW_MATRIX[3].xyz;
	centre += normalize(-centre) * lift;
	float size = length(MODEL_MATRIX[0].xyz);
	VERTEX = centre + VERTEX * size;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	light = COLOR * tint;
}

void fragment() {
	float away = length(UV * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(0.55, 1.0, away);
	vec3 color = light.rgb * exp(-falloff * away * away) + vec3(hot_core) * exp(-90.0 * away * away);
	ALBEDO = color * edge * light.a;
}
