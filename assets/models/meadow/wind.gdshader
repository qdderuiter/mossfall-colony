shader_type spatial;
render_mode world_vertex_coords, cull_disabled;

// Weather supplies peak displacement in metres and a horizontal world direction.
global uniform float wind_strength;
global uniform vec2 wind_dir;
global uniform float anim_time; // Seconds run unpaused (GameClock), so foliage stops on pause.
uniform bool palm_fronds = false;

const float FULL_BEND_HEIGHT = 0.14; // Short grass reaches full bend near its tips.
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
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = palm_fronds ? 0.84 : 0.88;
	SPECULAR = palm_fronds ? 0.5 : 0.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
