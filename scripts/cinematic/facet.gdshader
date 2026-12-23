shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Flat-shaded bits in the colour of their instance: clods, leaves and twigs.

void fragment() {
	ALBEDO = COLOR.rgb;
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ROUGHNESS = 1.0;
}
