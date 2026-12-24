// One band of the warm rim round a rare vein (VeinSparkle): the model, flattened and widened on screen, drawn only
// where the stencil is still below its value, which is outside the stone and the inner bands.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
stencil_mode read, write, compare_greater, 1;  // VeinSparkle swaps in each band's value

const vec3 COLOR_RIM = vec3(1.0, 0.56, 0.08);  // warm amber, deeper than the mockup so it also shows on pale sand
const float PULSE_MID = 0.65;
const float PULSE_SWING = 0.35;
const float PULSE_RATE = 2.0;  // radians per second: one slow pulse every 3 seconds
const float SPREAD = 1.7;  // phase per metre, so veins don't pulse together
const float BURIED_M = 0.1;  // height above the model's origin under which its base is underground

uniform vec3 centre;  // model space
uniform float reach_m;  // half the model's footprint: the rim is drawn this far in front of its centre
uniform float width_m;
uniform float strength;
global uniform float anim_time;  // GameClock: stops on pause

void vertex() {
	vec3 centre_view = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_pos.y = max(world_pos.y, MODEL_MATRIX[3].y + BURIED_M);  // or the buried base glows as blocks on the ground
	vec3 pos = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	pos.xy += normalize(pos.xy - centre_view.xy + vec2(0.0, 0.0001)) * width_m;
	pos.z = centre_view.z + reach_m * length(MODEL_MATRIX[0].xyz);  // in front of the ground round its base
	VERTEX = pos;
}

void fragment() {
	float phase = (MODEL_MATRIX[3].x + MODEL_MATRIX[3].z) * SPREAD;
	ALBEDO = COLOR_RIM;
	ALPHA = strength * (PULSE_MID + PULSE_SWING * sin(anim_time * PULSE_RATE + phase));
}
