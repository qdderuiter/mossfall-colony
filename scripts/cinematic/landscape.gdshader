shader_type spatial;
render_mode specular_disabled;

#include "res://scripts/cinematic/landscape.gdshaderinc"
#include "res://scripts/cinematic/cloud_deck.gdshaderinc"

const float WATER_LEVEL = 0.0;

uniform vec3 sunlight = vec3(0.0, 1.0, 0.0);  // Unit vector to the sun.
uniform float clock = 0.0;
uniform float facet_size = 5.0;  // Metres between two corners.
uniform vec2 half_size = vec2(100.0);  // Of the sheet, in metres.
uniform float edge_sink = 0.0;  // Metres the border of a fine sheet dips under the coarse one around it.
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Push the corners off the grid, so the facets read as land and not as tiles.
	vec2 nudge = vec2(hash_cell(vec3(world.xz, 3.0)), hash_cell(vec3(world.xz, 8.0))) - 0.5;
	world.xz += nudge * facet_size * 0.7;
	world.y = max(land_at(world.xz).height, WATER_LEVEL);
	vec2 inside = half_size - abs(VERTEX.xz);
	world.y -= edge_sink * (1.0 - smoothstep(0.0, 70.0, min(inside.x, inside.y)));
	world.y += MODEL_MATRIX[3].y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

vec3 water(vec2 spot, float depth, vec3 eye) {
	vec3 color = mix(vec3(0.030, 0.50, 0.52), vec3(0.008, 0.085, 0.24), smoothstep(0.5, 11.0, depth));
	vec3 p = vec3(spot.x, clock * 1.4, spot.y);
	// The waves are far too small to model, so they only bend the light.
	vec3 slope = normalize(vec3(layers(p * 0.16, 3) - 0.5, 2.6, layers(p * 0.16 + 19.0, 3) - 0.5));
	float glint = max(dot(slope, normalize(eye + sunlight)), 0.0);
	color += vec3(1.0, 0.80, 0.52) * (0.55 * pow(glint, 420.0) + 0.16 * pow(glint, 40.0));
	// Surf runs up the beach in two uneven lines.
	float swash = depth + 0.5 * sin(clock * 1.5 + spot.x * 0.05) + 2.2 * (layers(p * 0.09, 2) - 0.5);
	float foam = smoothstep(0.7, 0.1, abs(swash - 0.5)) + 0.5 * smoothstep(0.5, 0.05, abs(swash - 2.3));
	return mix(color, vec3(0.80, 0.90, 0.88), clamp(foam, 0.0, 1.0) * 0.75);
}

void fragment() {
	Land land = land_at(world.xz);
	vec3 p = vec3(world.x, 0.0, world.z);
	float broad = layers(p * 0.022, 3);
	float fine = layers(p * 0.13, 3);
	vec3 meadow = mix(vec3(0.075, 0.25, 0.060), vec3(0.27, 0.45, 0.085), smoothstep(0.32, 0.68, broad));
	vec3 jungle = mix(vec3(0.010, 0.095, 0.052), vec3(0.055, 0.21, 0.060), smoothstep(0.35, 0.65, fine));
	vec3 plains = mix(vec3(0.42, 0.085, 0.038), vec3(0.66, 0.23, 0.085), smoothstep(0.30, 0.70, broad));
	// Layers of rock show on the steep sides.
	float layer = world.y * 0.55 + broad * 9.0;
	// Far away the layers are finer than a pixel, so they melt into their mean.
	float strata = mix(0.5 + 0.5 * sin(layer), 0.5, smoothstep(0.4, 1.6, fwidth(layer)));
	vec3 upland = mix(vec3(0.56, 0.29, 0.060), vec3(0.88, 0.59, 0.19), strata * 0.25 + 0.75 * smoothstep(0.3, 0.7, broad));
	vec3 soil = meadow * (1.0 - land.gold - land.jungle - land.red) + jungle * land.jungle + plains * land.red + upland * land.gold;
	soil = mix(vec3(0.76, 0.62, 0.37), soil, smoothstep(1.6, 4.0, land.height + (fine - 0.5) * 2.5));
	float wet = 1.0 - smoothstep(-0.15, 0.15, land.height);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	vec3 sea = water(world.xz, -land.height, eye);
	ALBEDO = mix(soil * (0.78 + 0.44 * fine), sea, wet) * (1.0 - 0.45 * cloud_shadow(world, sunlight, clock));

	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = normalize(mix(facet, mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0), wet));
	ROUGHNESS = 1.0;
}
