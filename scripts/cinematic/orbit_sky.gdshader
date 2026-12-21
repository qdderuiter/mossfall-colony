shader_type sky;

#include "res://scripts/cinematic/field.gdshaderinc"

// The two star layers lie at different distances along the camera ray.
// Keep each point inside its cell so it fades out before the next cell.
float stars(vec3 p, float radius) {
	float seed = hash_cell(floor(p));
	vec3 center = 0.25 + 0.5 * fract(seed * vec3(31.7, 67.3, 83.1));
	float glow = 1.0 - smoothstep(0.0, radius, length(fract(p) - center));
	return glow * smoothstep(0.64, 1.0, seed);
}

void sky() {
	vec3 ray = EYEDIR;
	float wisps = field(ray * 4.0) + 0.45 * field(ray * 11.0) + 0.15 * field(ray * 31.0);
	float band = ray.y + 0.45 * ray.x + 0.36 * (wisps - 0.8);
	float veil = exp(-12.0 * band * band) * smoothstep(0.35, 1.25, wisps);
	vec3 dust = mix(vec3(0.014, 0.058, 0.096), vec3(0.09, 0.031, 0.14), field(ray * 3.0));
	COLOR = vec3(0.006, 0.009, 0.032) + dust * veil;
	if (!AT_CUBEMAP_PASS) {
		float far_stars = stars(ray * 155.0 + POSITION * 0.12, 0.19);
		float near_stars = stars(ray * 64.0 + POSITION * 0.43, 0.14);
		COLOR += vec3(0.39, 0.58, 0.89) * far_stars + vec3(0.93, 0.81, 0.65) * near_stars;
	}
}
