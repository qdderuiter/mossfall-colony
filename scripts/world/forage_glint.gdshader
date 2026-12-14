// The little four-point twinkle above a ripe wild plant (ForageView): faces the camera, mostly faint.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

const vec3 COLOR_GLINT = vec3(1.0, 0.94, 0.72);  // warm white
global uniform float anim_time;  // GameClock: stops on pause

const float RATE = 2.0;  // twinkle speed, radians per second
const float SPREAD = 1.7;  // phase change per metre, so plants don't twinkle together
const float SHARPNESS = 6.0;  // higher = shorter flash
const float FAINT = 0.12;  // brightness between flashes
const float ARM_THINNESS = 24.0;  // higher = thinner arms on the four-point star

varying float phase;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	phase = (origin.x + origin.z) * SPREAD;
	// Billboard: keep the node's position, take the camera's orientation.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;  // 0 at the centre, 1 at the edge
	float star = max(0.0, 1.0 - (p.x * p.y * ARM_THINNESS + length(p)));
	float flash = pow(0.5 + 0.5 * sin(anim_time * RATE + phase), SHARPNESS);
	ALBEDO = COLOR_GLINT;
	ALPHA = star * mix(FAINT, 1.0, flash);
}
