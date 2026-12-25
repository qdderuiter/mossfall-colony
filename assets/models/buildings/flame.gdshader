// Fire for the bonfire's flame mesh (tools/blender/bonfire_model.py): a yellow heart, orange sides and see-through red
// tips that lick upward. UV.x is the heat (0 heart, 1 tip), UV.y a phase per tongue, UV2.x is 1 for sparks and loose licks.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, skip_vertex_transform;

global uniform float anim_time;  // GameClock: stops on pause

// Colours from the heart to the tips, brighter than the mockup's because the game's tonemap darkens them.
uniform vec3 heart_color : source_color = vec3(1.0, 0.93, 0.58);
uniform vec3 yellow_color : source_color = vec3(1.0, 0.80, 0.27);
uniform vec3 orange_color : source_color = vec3(1.0, 0.55, 0.10);
uniform vec3 red_color : source_color = vec3(0.90, 0.24, 0.045);
uniform float brightness = 1.7;

const float SWAY_M = 0.075;  // sideways reach of a tip one metre up
const float SWAY_RATE = 3.1;  // radians per second
const float SWAY_WAVE = 4.2;  // radians per metre: the tip trails behind the belly
const float LICK_M = 0.016;  // how far a rising bulge pushes the surface out
const float LICK_RATE = 8.0;  // radians per second
const float LICK_WAVE = 15.0;  // radians per metre
const float STRETCH = 0.10;  // share of its height a tongue grows and shrinks
const float FLY_RATE = 0.45;  // flights per second of a spark
const float FLY_M = 0.45;  // height of one flight
const float FACE_SHARE = 0.42;  // how much the rim of a tongue shifts toward red
const float HEAT_SHARE = 0.66;  // and how much its height does
const float OPACITY = 0.92;

varying float flight;  // 0..1 through a spark's flight, 0.5 for the fire itself

void vertex() {
	float phase = UV.y * TAU;
	float height = VERTEX.y;
	vec3 p = VERTEX;
	flight = 0.5;
	if (UV2.x > 0.5) {
		flight = fract(anim_time * FLY_RATE + UV.y);
		p.y += (flight - 0.5) * FLY_M;
	} else {
		p.y *= 1.0 + STRETCH * sin(anim_time * SWAY_RATE * 1.7 + phase);
		p += NORMAL * LICK_M * sin(height * LICK_WAVE - anim_time * LICK_RATE + phase) * smoothstep(0.05, 0.3, height);
	}
	float reach = SWAY_M * height * sqrt(height);
	p.x += reach * sin(anim_time * SWAY_RATE - height * SWAY_WAVE + phase);
	p.z += reach * 0.6 * cos(anim_time * SWAY_RATE * 0.8 - height * SWAY_WAVE + phase);
	// The tongues are sorted back to front for one view, so the fire turns along with the camera and ignores the building's turn.
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	mat3 facing = mat3(right, vec3(0.0, 1.0, 0.0), cross(right, vec3(0.0, 1.0, 0.0)));
	float scale = length(MODEL_MATRIX[1].xyz);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + facing * p * scale, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * facing * NORMAL);
}

void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	float heat = UV.x;
	float ramp = clamp(rim * FACE_SHARE + heat * HEAT_SHARE, 0.0, 1.0);
	vec3 color = mix(heart_color, yellow_color, smoothstep(0.0, 0.28, ramp));
	color = mix(color, orange_color, smoothstep(0.28, 0.52, ramp));
	color = mix(color, red_color, smoothstep(0.52, 0.95, ramp));
	ALBEDO = color * brightness;
	ALPHA = OPACITY * (1.0 - pow(rim, 2.2)) * (1.0 - pow(heat, 4.0)) * sin(flight * PI);
}
