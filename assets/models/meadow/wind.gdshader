shader_type spatial;
render_mode world_vertex_coords, cull_disabled;

// Weather supplies peak displacement in metres and a horizontal world direction.
global uniform float wind_strength;
global uniform vec2 wind_dir;
global uniform float anim_time; // Seconds run unpaused (GameClock), so foliage stops on pause.
uniform bool palm_fronds = false;
// Walkers the plants bend away from, set on meadow.tres by FootprintView: world x and z in metres.
uniform vec2 benders[6];
uniform int bender_count = 0;
uniform float bend_radius_m = 1.47;  // one cell

const float FULL_BEND_HEIGHT = 0.14; // Short grass reaches full bend near its tips.
const float BEND_PUSH_M = 0.4; // how far the tips are pushed aside right under a walker
const float BEND_FLATTEN = 0.85; // share of its height a plant loses right under a walker
const float GUST_SPEED = 2.4; // radians per second
const vec2 PHASE_GRADIENT = vec2(0.82, 0.47); // radians per metre

void vertex() {
	// The MultiMesh transform includes yaw and scale. Apply the offset after both.
	vec3 root = MODEL_MATRIX[3].xyz;
	float height = VERTEX.y - root.y;
	float bend = palm_fronds ? UV.y : smoothstep(0.0, FULL_BEND_HEIGHT, height);
	float phase = anim_time * GUST_SPEED - dot(root.xz, PHASE_GRADIENT);
	vec2 direction = wind_dir / max(length(wind_dir), 0.0001);
	VERTEX.xz += direction * (wind_strength * bend * sin(phase));
	for (int i = 0; i < bender_count; i++) {
		// The plant's root decides, so only plants within bend_radius_m of a walker move.
		vec2 away = root.xz - benders[i];
		float dist = length(away);
		if (dist < bend_radius_m) {
			float push = 1.0 - smoothstep(0.55, 1.0, dist / bend_radius_m);
			VERTEX.xz += away / max(dist, 0.0001) * (BEND_PUSH_M * push * bend);
			VERTEX.y -= max(height, 0.0) * BEND_FLATTEN * push;
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = palm_fronds ? 0.84 : 0.88;
	SPECULAR = palm_fronds ? 0.5 : 0.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
