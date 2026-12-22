shader_type spatial;
// Ground cable: a dark jacket, with a soft light travelling along it while its network has a power source.
// One material for every run: the instance's custom data says whether it is powered.

uniform vec4 jacket : source_color = vec4(0.09, 0.11, 0.14, 1.0);
uniform vec4 lit : source_color = vec4(0.36, 0.93, 1.0, 1.0);
uniform float energy = 1.3;
uniform float spacing_m = 2.9;  // between two lights
uniform float metres_per_second = 1.1;

varying flat float powered;
varying float along;

void vertex() {
	powered = INSTANCE_CUSTOM.x;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	along = at.x + at.z;  // runs on either axis, and curves, share one travelling wave
}

void fragment() {
	float wave = 0.5 + 0.5 * cos((along - TIME * metres_per_second) * TAU / spacing_m);
	float glow = powered * (0.12 + pow(wave, 8.0));
	ALBEDO = jacket.rgb;
	EMISSION = lit.rgb * energy * glow;
	ROUGHNESS = 0.7;
}
