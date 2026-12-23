shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

// Thin glowing air. It peaks at the limb and falls off both into space and across the disc.

const float GROUND_RADIUS = 6.5;  // The Globe mesh in space_backdrop.tscn.
const float FADE_OUT = 0.012;  // Falloff above the ground, in planet radii.
const float FADE_IN = 0.055;  // Falloff toward the middle of the disc.

instance uniform vec3 sunlight;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	vec3 centre = NODE_POSITION_WORLD - CAMERA_POSITION_WORLD;
	vec3 nearest = ray * dot(centre, ray) - centre;
	float radius = GROUND_RADIUS * length(MODEL_MATRIX[0].xyz);
	float above = length(nearest) / radius - 1.0;
	float density = above > 0.0 ? exp(-above / FADE_OUT) : exp(above / FADE_IN);
	// Reach zero before the shell ends, or its edge shows as a line against the stars.
	float shell = length(world - NODE_POSITION_WORLD) / radius - 1.0;
	density *= 1.0 - smoothstep(shell * 0.45, shell, above);

	float height = dot(normalize(nearest), sunlight);
	float day = smoothstep(-0.16, 0.42, height);
	// Air between the camera and a low sun glows far more than air lit from behind the camera.
	float ahead = pow(max(dot(ray, sunlight), 0.0), 10.0);
	vec3 tint = mix(vec3(1.0, 0.34, 0.10), vec3(0.16, 0.66, 1.0), smoothstep(-0.06, 0.34, height));
	vec3 night = vec3(0.004, 0.012, 0.034);
	ALBEDO = density * (night + tint * day * (0.95 + 2.6 * ahead));
}
