shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// The path the pod has flown. UV.x is the distance along it, UV.y the side of the strip.

uniform float head = 0.0;  // Distance the pod has covered.
uniform float tail = 40.0;  // Length of trail that stays visible.
uniform float width = 0.3;
uniform float energy = 1.0;
uniform vec3 tint : source_color = vec3(0.25, 0.85, 1.0);
varying float near_fade;

void vertex() {
	vec3 spot = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = normalize(cross(along, spot));
	// Never thinner than a pixel or two, or the far side of an orbit breaks into dots.
	float half_width = max(width, -spot.z * 0.0016);
	near_fade = smoothstep(1.0, 9.0, -spot.z);
	VERTEX = spot + side * UV.y * half_width;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float behind = head - UV.x;
	float age = clamp(behind / tail, 0.0, 1.0);
	float across = abs(UV.y);
	float edge = exp(-across * across * 3.6) * (1.0 - smoothstep(0.5, 1.0, across));
	// A few loose strands drift across the band, so it reads as thin gas and not as a beam.
	float strands = 0.80 + 0.20 * sin(UV.y * 9.0 + 1.6 * sin(UV.x / width * 0.05));
	float core = exp(-across * across * 40.0) * exp(-3.0 * behind / tail);
	float fade = pow(1.0 - age, 1.25) * step(0.0, behind);
	// Leave a small gap behind the pod, so the ribbon does not cut into the hull.
	fade *= smoothstep(0.0, width * 5.0, behind);
	vec3 color = mix(tint, vec3(0.75, 0.97, 1.0), core * 0.6);
	ALBEDO = color * (core * 0.18 + edge * strands * 0.12) * fade * near_fade * energy;
}
