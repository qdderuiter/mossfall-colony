// Cloud cover shared by the shell that shows it and the ground that lies in its shadow.
#include "res://scripts/cinematic/field.gdshaderinc"

// A two-armed storm around `eye`, a point on the unit globe. It winds `p` up a little, so the cover around it
// follows, and returns the density of its own arms.
float storm(inout vec3 p, vec3 eye, float reach, float turns) {
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), eye));
	vec2 flat_spot = vec2(dot(p, east), dot(p, cross(eye, east))) / reach;
	float away = max(length(flat_spot), 0.001) + 4.0 * step(dot(p, eye), 0.0);
	float strength = exp(-1.3 * away * away);
	float arms = 0.5 + 0.5 * cos(2.0 * atan(flat_spot.y, flat_spot.x) - sign(turns) * 7.0 * log(away));
	float angle = turns * strength;
	p = p * cos(angle) + cross(eye, p) * sin(angle) + eye * dot(eye, p) * (1.0 - cos(angle));
	// The arms merge into a solid wall near the middle, with a clear eye inside it.
	arms = mix(arms, 1.0, exp(-9.0 * away * away));
	return strength * arms * smoothstep(0.035, 0.10, away);
}

// 0 is clear sky and 1 is thick cloud, for a point on the unit globe.
float cloud_cover(vec3 p, float time, int octaves) {
	float drift = time * 0.006;
	p.xz = mat2(vec2(cos(drift), sin(drift)), vec2(-sin(drift), cos(drift))) * p.xz;
	float storms = storm(p, normalize(vec3(-0.15, -0.07, 0.98)), 0.24, 1.5);
	storms += storm(p, normalize(vec3(-0.84, 0.36, 0.41)), 0.20, -1.5);
	storms += storm(p, normalize(vec3(0.44, -0.58, 0.69)), 0.26, 1.5);
	vec3 curl = vec3(layers(p * 3.1, 2), layers(p * 3.1 + 7.1, 2), layers(p * 3.1 + 13.7, 2)) - 0.5;
	// Stretch along the latitudes, so trade winds draw the cover into bands.
	float vapor = layers((p + curl * 0.34) * vec3(3.6, 9.0, 3.6), octaves);
	vapor += 0.07 * sin(p.y * 13.0 + curl.x * 9.0);
	return smoothstep(0.49, 0.70, vapor + 0.30 * storms);
}
