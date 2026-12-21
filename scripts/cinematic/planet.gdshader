shader_type spatial;
render_mode unshaded;

#include "res://scripts/cinematic/field.gdshaderinc"

instance uniform vec3 sunlight;
varying vec3 globe;
varying float elevation;

// Keep three large land masses on the approach side. Distort their coasts
// in sphere space so they continue around the limb as the camera moves.
float terrain(vec3 p) {
	float north = distance(p, vec3(-0.31, 0.60, 0.74)) - 0.37;
	float west = distance(p, vec3(-0.76, 0.03, 0.65)) - 0.34;
	float south = distance(p, vec3(-0.41, -0.46, 0.79)) - 0.34;
	float shelf = min(north, min(west, south));
	float relief = field(p * 5.0) + 0.52 * field(p * 12.0) + 0.24 * field(p * 26.0);
	return 0.55 * (relief - 0.9) - min(shelf, 0.16);
}

void vertex() {
	globe = normalize(VERTEX);
	elevation = terrain(globe);
	float highlands = smoothstep(0.18, 0.48, globe.y);
	float peaks = field(globe * 24.0) * smoothstep(0.0, 0.15, elevation);
	VERTEX *= 1.0 + clamp(elevation + 0.30 * peaks, 0.0, 0.63) * mix(0.031, 0.046, highlands);
}

void fragment() {
	vec3 p = normalize(globe);
	vec3 radial = normalize(mat3(MODEL_MATRIX) * p);
	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 normal = mat3(INV_VIEW_MATRIX) * facet;
	float grain = field(p * 41.0);
	float height = elevation + (grain - 0.5) * 0.055;
	float land = smoothstep(-0.003, 0.004, height);
	float shelf = smoothstep(-0.21, 0.01, height);
	vec3 sea = mix(vec3(0.011, 0.095, 0.31), vec3(0.033, 0.52, 0.64), shelf * shelf);
	float latitude = p.y + 0.23 * (field(p * 8.0) - 0.5);
	float gold = smoothstep(0.18, 0.35, latitude);
	float red = 1.0 - smoothstep(-0.32, -0.17, latitude);
	vec3 jungle = mix(vec3(0.017, 0.20, 0.105), vec3(0.23, 0.56, 0.14), field(p * 16.0));
	vec3 plains = mix(jungle, vec3(0.77, 0.14, 0.065), red);
	vec3 soil = mix(plains, vec3(0.90, 0.55, 0.105), gold);
	soil = mix(vec3(0.82, 0.68, 0.39), soil, smoothstep(0.0, 0.028, height));
	vec3 surface = mix(sea, soil, land) * (0.87 + 0.23 * grain);

	float facing = dot(radial, sunlight);
	float day = smoothstep(-0.17, 0.24, facing);
	float light = max(dot(normal, sunlight), 0.0);
	vec3 lit = surface * (0.41 + 0.69 * light);
	lit += vec3(0.13, 0.072, 0.023) * gold * land;
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float glint = max(dot(normal, normalize(eye + sunlight)), 0.0);
	lit += vec3(0.29, 0.34, 0.31) * pow(glint, 55.0) * (1.0 - land);

	float bloom = smoothstep(0.78, 0.98, field(p * 168.0)) * land;
	float pulse = 0.67 + 0.33 * sin(TIME * 1.4 + grain * TAU);
	vec3 night = vec3(0.008, 0.019, 0.058) + surface * vec3(0.061, 0.12, 0.19);
	night += vec3(0.026, 0.52, 0.46) * bloom * pulse;
	ALBEDO = mix(night, lit, day);
}
