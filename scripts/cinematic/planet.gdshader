shader_type spatial;
render_mode unshaded;

#include "res://scripts/cinematic/weather.gdshaderinc"

const float SHADOW_REACH = 0.013;  // Offset of a cloud's shadow on the ground, in planet radii.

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
	// Nudge the corners off the sphere's grid, so the facets read as rock and not as tiles.
	vec3 nudge = vec3(field(globe * 90.0), field(globe * 90.0 + 31.0), field(globe * 90.0 + 57.0)) - 0.5;
	globe = normalize(globe + nudge * 0.016);
	VERTEX = globe * length(VERTEX);
	elevation = terrain(globe);
	float ridges = 1.0 - abs(2.0 * layers(globe * 17.0, 3) - 1.0);
	float peaks = ridges * smoothstep(0.0, 0.18, elevation);
	VERTEX *= 1.0 + clamp(elevation * 0.4 + 0.42 * peaks, 0.0, 0.6) * 0.018;
}

void fragment() {
	vec3 p = normalize(globe);
	vec3 radial = normalize(mat3(MODEL_MATRIX) * p);
	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float grain = layers(p * 44.0, 3);
	float height = elevation + (grain - 0.5) * 0.10;
	float land = smoothstep(-0.004, 0.005, height);

	float shelf = smoothstep(-0.24, 0.0, height);
	vec3 sea = mix(vec3(0.004, 0.040, 0.165), vec3(0.012, 0.36, 0.46), shelf * shelf * shelf);
	float latitude = p.y + 0.30 * (layers(p * 7.0, 3) - 0.5);
	float gold = smoothstep(0.17, 0.36, latitude);
	float red = 1.0 - smoothstep(-0.34, -0.15, latitude);
	float patches = layers(p * 15.0, 4);
	vec3 jungle = mix(vec3(0.010, 0.125, 0.062), vec3(0.17, 0.42, 0.075), smoothstep(0.30, 0.70, patches));
	vec3 plains = mix(vec3(0.40, 0.055, 0.028), vec3(0.74, 0.22, 0.075), smoothstep(0.32, 0.68, patches));
	vec3 upland = mix(vec3(0.55, 0.26, 0.045), vec3(0.92, 0.62, 0.20), smoothstep(0.30, 0.70, patches));
	vec3 soil = mix(mix(jungle, plains, red), upland, gold);
	// Pale beaches where the ground meets the sea, dry crests where it stands highest.
	soil = mix(vec3(0.80, 0.66, 0.40), soil, smoothstep(0.0, 0.030, height));
	soil = mix(soil, soil * 0.55 + vec3(0.30, 0.25, 0.18), smoothstep(0.24, 0.48, height + grain * 0.18));
	vec3 surface = mix(sea, soil, land) * (0.80 + 0.40 * grain);

	float sun_height = dot(radial, sunlight);
	float day = smoothstep(-0.10, 0.20, sun_height);
	vec3 sun_tint = mix(vec3(1.0, 0.36, 0.13), vec3(1.0, 0.95, 0.86), smoothstep(0.0, 0.40, sun_height));
	// Lean past the facet, so low hills still catch the light from orbit.
	vec3 slope = normalize(mix(radial, mat3(INV_VIEW_MATRIX) * facet, 1.0 + 0.8 * land));
	float light = max(dot(slope, sunlight), 0.0);
	vec3 local_sun = normalize(sunlight * mat3(MODEL_MATRIX));
	float shadow = cloud_cover(normalize(p + local_sun * SHADOW_REACH), TIME, 5);
	vec3 lit = surface * (vec3(0.10, 0.15, 0.24) + sun_tint * 1.25 * light * (1.0 - 0.62 * shadow));
	float glint = max(dot(normalize(mix(radial, slope, 0.25)), normalize(eye + sunlight)), 0.0);
	float ripple = 0.65 + 0.7 * layers(p * 95.0, 2);
	lit += sun_tint * (0.85 * pow(glint, 260.0) + 0.22 * pow(glint, 28.0)) * ripple * (1.0 - land) * (1.0 - shadow);

	// Living light: veins through the canopy, and plankton along the warm shallows.
	float vein = pow(1.0 - abs(2.0 * layers(p * 27.0, 5) - 1.0), 7.0) * (0.35 + 1.3 * layers(p * 120.0, 2));
	float colony = smoothstep(0.46, 0.66, layers(p * 6.0 + 3.0, 3));
	float wild = land * (1.0 - 0.75 * gold) * (1.0 - 0.8 * red);
	float surf = smoothstep(-0.055, -0.006, height) * (1.0 - land) * smoothstep(0.42, 0.62, layers(p * 11.0, 3));
	float breath = 0.72 + 0.28 * sin(TIME * 1.3 + 14.0 * layers(p * 3.0, 2));
	vec3 night = surface * vec3(0.010, 0.017, 0.036) + vec3(0.0006, 0.0016, 0.0062);
	night += breath * (vec3(0.009, 0.26, 0.19) * vein * wild * (0.06 + colony) + vec3(0.01, 0.16, 0.30) * surf * 0.35)
		* (1.0 - 0.7 * shadow);

	vec3 color = mix(night, lit, day);
	// Thicker air toward the limb washes the ground blue by day.
	float grazing = pow(1.0 - max(dot(radial, eye), 0.0), 2.6);
	ALBEDO = mix(color, vec3(0.10, 0.38, 0.78) * sun_tint * day, 0.50 * grazing);
}
