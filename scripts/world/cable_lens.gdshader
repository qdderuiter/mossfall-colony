shader_type spatial;
// The status lens on a cable junction: glows and slowly pulses on a powered network, dark otherwise.
// One material for every post: the instance's custom data says whether it is powered.

uniform vec4 lit : source_color = vec4(0.36, 0.93, 1.0, 1.0);
uniform vec4 unlit : source_color = vec4(0.05, 0.20, 0.25, 1.0);
uniform float energy = 1.6;
uniform float pulse_low = 0.45;  // share of the glow left at the dimmest point
uniform float pulse_seconds = 2.8;

varying flat float powered;

void vertex() {
	powered = INSTANCE_CUSTOM.x;
}

void fragment() {
	float pulse = mix(pulse_low, 1.0, 0.5 + 0.5 * sin(TIME * TAU / pulse_seconds));
	ALBEDO = mix(unlit.rgb, lit.rgb, powered);
	EMISSION = lit.rgb * energy * pulse * powered;
	ROUGHNESS = 0.4;
}
