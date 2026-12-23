shader_type spatial;
render_mode unshaded, depth_draw_never;

#include "res://scripts/cinematic/weather.gdshaderinc"

const float LIGHT_STEP = 0.016;  // How far toward the sun to look for thicker cloud, in planet radii.

instance uniform vec3 sunlight;
varying vec3 globe;

void vertex() {
	globe = normalize(VERTEX);
}

void fragment() {
	vec3 p = normalize(globe);
	vec3 radial = normalize(mat3(MODEL_MATRIX) * p);
	vec3 local_sun = normalize(sunlight * mat3(MODEL_MATRIX));
	float height = dot(radial, sunlight);
	float day = smoothstep(-0.12, 0.26, height);
	vec3 sun_tint = mix(vec3(1.0, 0.36, 0.15), vec3(1.0, 0.95, 0.87), smoothstep(0.02, 0.42, height));

	float cover = cloud_cover(p, TIME, 6);
	// Banks darken where more cloud stands between them and the sun.
	float ahead = cloud_cover(normalize(p + local_sun * LIGHT_STEP), TIME, 5);
	float shade = clamp(1.0 - 0.75 * (ahead - cover * 0.35), 0.35, 1.0);
	vec3 bank = mix(vec3(0.30, 0.42, 0.66), vec3(1.0), shade) * sun_tint * 1.15;
	bank = mix(vec3(0.0045, 0.0085, 0.024), bank, day);

	// Venus-like haze pools over the northern highlands and thins into streamers.
	float north = smoothstep(0.24, 0.46, p.y) * (1.0 - smoothstep(0.66, 0.86, p.y));
	float haze = north * smoothstep(0.30, 0.68, layers(p * vec3(2.6, 8.0, 2.6) + 4.0, 4)) * 0.46;
	vec3 gold = mix(vec3(0.006, 0.006, 0.013), vec3(1.0, 0.60, 0.17) * mix(sun_tint, vec3(1.0), 0.5), day);

	float facing = max(dot(NORMAL, VIEW), 0.0);
	float veil = cover * 0.94;
	ALBEDO = mix(gold, bank, veil / max(veil + haze * (1.0 - veil), 0.001));
	ALPHA = smoothstep(0.0, 0.22, facing) * (veil + haze * (1.0 - veil));
}
