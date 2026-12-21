shader_type sky;

uniform vec4 sky_top : source_color = vec4(0.2, 0.29, 0.64, 1.0);
uniform vec4 sky_horizon : source_color = vec4(0.3, 0.41, 0.76, 1.0);
uniform vec4 ground_horizon : source_color = vec4(0.24, 0.33, 0.58, 1.0);
uniform vec4 ground_bottom : source_color = vec4(0.19, 0.27, 0.48, 1.0);
uniform float sky_energy = 1.0;
uniform float daylight = 1.0;
uniform float clock_time = 0.0;
// Lunar illumination cycles, in turns; driven by the game day.
uniform float moon_phase_a = 0.0;
uniform float moon_phase_b = 0.0;
// Event controls for #254: 0 disables the event, 1 is full strength.
uniform float comet_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float eclipse_factor : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float moon_disk(vec3 direction, vec3 center, float radius, float phase) {
	float d = distance(direction, center);
	float disk = 1.0 - smoothstep(radius * 0.94, radius, d);
	float side = dot(direction - center, normalize(cross(vec3(0.0, 1.0, 0.0), center))) / radius;
	return disk * smoothstep(-0.08, 0.08, side + cos(phase * 6.2831853));
}

void sky() {
	float altitude = EYEDIR.y;
	vec3 upper = mix(sky_horizon.rgb, sky_top.rgb, pow(max(altitude, 0.0), 0.15));
	vec3 lower = mix(ground_horizon.rgb, ground_bottom.rgb, pow(max(-altitude, 0.0), 0.08));
	vec3 color = (altitude >= 0.0 ? upper : lower) * sky_energy;
	float night = 1.0 - smoothstep(0.0, 0.7, daylight);
	float angle = clock_time * 6.2831853;
	vec3 a = normalize(vec3(cos(angle), 0.55 + 0.4 * sin(angle), sin(angle)));
	vec3 b = normalize(vec3(cos(angle + 1.8), 0.35 + 0.3 * sin(angle + 1.8), sin(angle + 1.8)));
	float moons = moon_disk(EYEDIR, a, 0.045, moon_phase_a);
	color += night * (1.0 - eclipse_factor) * (vec3(0.8, 0.85, 1.0) * moons + vec3(1.0, 0.7, 0.5) * moon_disk(EYEDIR, b, 0.025, moon_phase_b));
	vec2 uv = SKY_COORDS * vec2(320.0, 160.0);
	vec2 cell = floor(uv);
	float seed = hash21(cell);
	float star = step(0.996, seed) * (1.0 - smoothstep(0.03, 0.17, length(fract(uv) - 0.5)));
	star *= 0.65 + 0.35 * sin(TIME * 2.0 + seed * 100.0);
	float band = exp(-abs(EYEDIR.y - 0.25 * sin(SKY_COORDS.x * 6.2831853)) * 10.0);
	vec2 streak_uv = uv * vec2(0.025, 0.04) + vec2(TIME * 0.07, -TIME * 0.04);
	float streak_phase = hash21(floor(streak_uv)) * 6.2831853;
	float streak = pow(max(0.0, 1.0 - length((fract(streak_uv) - 0.5) * vec2(2.0, 40.0))), 4.0);
	color += night * step(0.0, altitude) * (star * 0.7 + band * vec3(0.025, 0.015, 0.04) + streak * max(comet_intensity, step(0.99, sin(TIME * 0.1 + streak_phase))));
	// A sub-display-step noise breaks up visible gradient bands.
	color += (hash21(floor(SKY_COORDS * vec2(1600.0, 900.0))) - 0.5) / 255.0;
	COLOR = color;
}
