// Flecks twinkling on a rare vein's own surface (VeinSparkle), each at its own moment. Also stamps the stencil where
// the stone is, so vein_rim.gdshader only draws outside its outline.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, skip_vertex_transform;
stencil_mode write, compare_always, 6;

const int FLECK_COUNT = 14;  // must equal VeinSparkle.FLECK_COUNT
const vec3 COLOR_CROSS = vec3(1.0, 0.94, 0.68);  // warm white, rgb(255, 248, 215) in linear light
const vec3 COLOR_DOT = vec3(1.0, 1.0, 0.87);  // rgb(255, 255, 240) in linear light
const float RATE = 2.6;  // twinkle speed, radians per second
const float FLECK_STEP = 2.1;  // phase between one fleck and the next
const float SPREAD = 1.7;  // phase per metre, so veins don't twinkle together
const float SHARPNESS = 6.0;  // higher = shorter flash
const float ARM_M = 0.12;  // longest cross arm
const float ARM_MIN_M = 0.05;  // cross arm when a flash starts
const float LINE_M = 0.014;  // half width of an arm
const float DOT_M = 0.04;  // radius of the bright centre
const float LIFT_M = 0.01;  // toward the camera only, so the copy covers the stone without a crack between facets
const float GAIN = 2.0;  // keeps a fleck readable on a sunlit facet

uniform vec3 spots[FLECK_COUNT];  // model space, on the mesh
global uniform float anim_time;  // GameClock: stops on pause

varying vec3 local_pos;
varying flat mat3 to_view;  // model to view, rotation and scale
varying flat float phase;

void vertex() {
	local_pos = VERTEX;
	to_view = mat3(VIEW_MATRIX * MODEL_MATRIX);
	phase = (MODEL_MATRIX[3].x + MODEL_MATRIX[3].z) * SPREAD;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.z += LIFT_M;  // the camera is orthographic: this moves nothing on screen
}

void fragment() {
	float cross_light = 0.0;
	float dot_light = 0.0;
	for (int i = 0; i < FLECK_COUNT; i++) {
		float flash = pow(max(0.0, sin(anim_time * RATE + float(i) * FLECK_STEP + phase)), SHARPNESS);
		vec3 from_spot = to_view * (local_pos - spots[i]);  // metres on screen (x, y) and in depth (z)
		float arm = mix(ARM_MIN_M, ARM_M, flash);
		if (flash > 0.02 && length(from_spot) < arm) {
			vec2 p = abs(from_spot.xy);
			float thin = 1.0 - smoothstep(LINE_M * 0.5, LINE_M, min(p.x, p.y));
			cross_light = max(cross_light, flash * thin * (1.0 - length(p) / arm));
			dot_light = max(dot_light, flash * (1.0 - smoothstep(DOT_M * 0.4 * flash, DOT_M * flash, length(p))));
		}
	}
	ALBEDO = mix(COLOR_CROSS, COLOR_DOT, dot_light) * GAIN;
	ALPHA = clamp(cross_light * 1.5 + dot_light, 0.0, 1.0);
}
