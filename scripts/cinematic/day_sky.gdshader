shader_type sky;

// A clear morning sky with high streaks of cloud, for the shots inside the atmosphere.

#include "res://scripts/cinematic/field.gdshaderinc"

uniform vec3 zenith : source_color = vec3(0.13, 0.40, 0.78);
uniform vec3 horizon : source_color = vec3(0.70, 0.85, 0.93);
uniform vec3 ground : source_color = vec3(0.42, 0.52, 0.42);
uniform float energy = 1.0;

void sky() {
	float height = EYEDIR.y;
	vec3 color = mix(horizon, zenith, pow(clamp(height * 1.35, 0.0, 1.0), 0.52));
	color = mix(color, vec3(1.0, 0.86, 0.66), 0.55 * exp(-max(height, 0.0) * 16.0));
	float sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	color += vec3(1.0, 0.62, 0.28) * (0.32 * pow(sun, 6.0) + 0.45 * pow(sun, 90.0));
	if (!AT_CUBEMAP_PASS && height > 0.0) {
		// Flatten the dome, so the streaks draw together toward the horizon.
		vec2 flat_spot = EYEDIR.xz / (height + 0.16);
		float veil = layers(vec3(flat_spot.x * 1.1, 2.0, flat_spot.y * 3.4), 5);
		float streaks = smoothstep(0.48, 0.80, veil) * smoothstep(0.02, 0.22, height);
		color = mix(color, vec3(1.0, 0.93, 0.84), streaks * 0.55);
	}
	color = mix(color, ground, smoothstep(0.0, -0.10, height));
	COLOR = color * energy;
}
