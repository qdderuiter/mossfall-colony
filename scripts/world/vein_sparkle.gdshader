// A four-point star over a rare vein (VeinSparkle): faces the camera and flashes in turn with its neighbours.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

const vec3 COLOR_STAR = vec3(1.0, 0.88, 0.5);  // pale gold, apart from the white glint of ripe plants
global uniform float anim_time;  // GameClock: stops on pause

const int STARS_PER_VEIN = 3;  // must equal VeinSparkle.GLINT_OFFSETS.size(): they take turns, so one is always lit
const float RATE = 2.6;  // flash speed, radians per second
const float SPREAD = 1.7;  // phase change per metre, so veins don't flash together
const float SHARPNESS = 2.0;  // higher = shorter flash
const float FAINT = 0.3;  // brightness between flashes
const float ARM_THINNESS = 11.0;  // higher = thinner arms
const float GAIN = 4.0;  // keeps the star readable on sunlit grass

varying float flash;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float turn = float(INSTANCE_ID % STARS_PER_VEIN) * TAU / float(STARS_PER_VEIN);
	flash = mix(FAINT, 1.0, pow(0.5 + 0.5 * sin(anim_time * RATE + (origin.x + origin.z) * SPREAD + turn), SHARPNESS));
	// Billboard: keep the instance's position, take the camera's orientation.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;  // 0 at the centre, 1 at the edge
	float star = max(0.0, 1.0 - (p.x * p.y * ARM_THINNESS + length(p)));
	ALBEDO = COLOR_STAR * GAIN;
	ALPHA = star * flash;
}
