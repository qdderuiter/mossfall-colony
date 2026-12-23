shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Trees seen from the air. Each one looks up its own ground and shrinks to nothing outside its region.

#include "res://scripts/cinematic/landscape.gdshaderinc"
#include "res://scripts/cinematic/cloud_deck.gdshaderinc"

uniform float wants_jungle = 1.0;  // 1 grows in the jungle, 0 on the meadow.
uniform vec3 sunlight = vec3(0.0, 1.0, 0.0);
uniform float clock = 0.0;
varying vec3 leaf;
varying vec3 world;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	Land land = land_at(root.xz);
	float meadow = (1.0 - land.gold - land.jungle - land.red) * step(PLAINS_END, -root.z) * step(2.0, land.height);
	float home = step(0.5, mix(meadow, land.jungle, wants_jungle));
	float trait = hash_cell(vec3(root.xz, 5.0));
	vec3 shape = VERTEX * (1.0 + 0.45 * wants_jungle * (hash_cell(VERTEX * 90.0 + trait * 50.0) - 0.5));
	world = root * vec3(1.0, 0.0, 1.0) + vec3(0.0, land.height, 0.0) + mat3(MODEL_MATRIX) * shape * home;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	vec3 deep = mix(vec3(0.012, 0.115, 0.075), vec3(0.030, 0.17, 0.050), trait);
	vec3 top = mix(vec3(0.050, 0.27, 0.105), vec3(0.20, 0.37, 0.065), trait * trait);
	vec3 canopy = mix(deep, top, smoothstep(-0.1, 0.42, shape.y));
	leaf = mix(COLOR.rgb, canopy, wants_jungle);
}

void fragment() {
	ALBEDO = leaf * (1.0 - 0.45 * cloud_shadow(world, sunlight, clock));
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ROUGHNESS = 1.0;
}
