shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

#include "res://scripts/cinematic/field.gdshaderinc"

// Motes that fill a box around the camera and wrap at its walls, so the camera never flies out of them.

uniform float box = 60.0;
uniform vec3 travel = vec3(0.0);  // How far the pod has flown past the motes.
uniform vec3 streak = vec3(0.0);  // Stretch along the direction of flight, in metres.
uniform float energy = 1.0;
varying float power;

void vertex() {
	// The number of the mote is all it needs for a fixed place, size and brightness.
	float id = float(INSTANCE_ID);
	vec3 home = box * vec3(hash_cell(vec3(id, 3.0, 7.0)), hash_cell(vec3(id, 11.0, 5.0)), hash_cell(vec3(id, 2.0, 13.0))) + travel;
	vec2 traits = vec2(hash_cell(vec3(id, 17.0, 1.0)), hash_cell(vec3(id, 1.0, 19.0)));
	vec3 spot = CAMERA_POSITION_WORLD + (fract((home - CAMERA_POSITION_WORLD) / box) - 0.5) * box;
	vec3 centre = (VIEW_MATRIX * vec4(spot, 1.0)).xyz;
	vec3 along = mat3(VIEW_MATRIX) * streak;
	float size = mix(0.010, 0.034, pow(traits.x, 3.0));
	vec2 aim = length(along.xy) > 0.0001 ? normalize(along.xy) : vec2(1.0, 0.0);
	vec3 side = vec3(-aim.y, aim.x, 0.0);
	VERTEX = centre + vec3(aim, 0.0) * VERTEX.x * size + along * VERTEX.x + side * VERTEX.y * size;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	float reach = length(centre) / (box * 0.5);
	power = (1.0 - smoothstep(0.45, 0.95, reach)) * smoothstep(0.03, 0.14, reach) * mix(0.25, 1.0, traits.y);
	// The same light spread over a longer streak is dimmer.
	power *= size / (size + 0.35 * length(along));
}

void fragment() {
	float away = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.62, 0.80, 1.0) * exp(-4.0 * away * away) * power * energy;
}
