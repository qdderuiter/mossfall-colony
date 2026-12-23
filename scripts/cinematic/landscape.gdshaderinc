// The land under the descent: sea, shore, highlands, jungle, red plains and meadow in the order the pod
// crosses them. The ground and the plants on it read the same functions, so trees stand where the jungle is.
#include "res://scripts/cinematic/field.gdshaderinc"

const float COAST = 250.0;  // Metres of flight before the shore.
const float JUNGLE_END = 640.0;
const float PLAINS_END = 900.0;
const float HIGHLAND_EDGE = -95.0;  // The gold country lies left of this line.

struct Land {
	float height;  // Metres above the sea, negative under water.
	float gold;  // Share of each region, 0 to 1. What is left over is meadow.
	float jungle;
	float red;
};

// Noise for the borders, so no region ends in a straight line.
vec2 border_warp(vec2 spot) {
	vec3 p = vec3(spot.x, 0.0, spot.y) * 0.0052;
	return (vec2(layers(p, 4), layers(p + 31.0, 4)) - 0.5) * 250.0;
}

// `spot` is x and z in metres. The pod flies toward -z.
Land land_at(vec2 spot) {
	vec2 warp = border_warp(spot);
	float ahead = -spot.y + warp.x;
	float side = spot.x + warp.y;
	// A bay reaches inland on the right, so the shore curves through the picture.
	float bay = 210.0 * bump(side - 250.0, 130.0) - 70.0 * bump(side + 40.0, 90.0);
	float inland = ahead - COAST - bay;

	Land land;
	land.gold = smoothstep(HIGHLAND_EDGE + 30.0, HIGHLAND_EDGE - 45.0, side) * smoothstep(20.0, 110.0, inland)
			* (1.0 - smoothstep(PLAINS_END - 60.0, PLAINS_END + 80.0, ahead));
	float rest = 1.0 - land.gold;
	land.jungle = rest * (1.0 - smoothstep(JUNGLE_END - 22.0, JUNGLE_END + 22.0, ahead)) * smoothstep(12.0, 42.0, inland);
	land.red = rest * smoothstep(JUNGLE_END - 22.0, JUNGLE_END + 22.0, ahead)
			* (1.0 - smoothstep(PLAINS_END - 25.0, PLAINS_END + 25.0, ahead));

	vec3 p = vec3(spot.x, 0.0, spot.y);
	float hills = layers(p * 0.011, 4);
	float ridges = 1.0 - abs(2.0 * layers(p * 0.0085 + 9.0, 4) - 1.0);
	// Flat-topped rocks stand on the red plains.
	float mesas = smoothstep(0.60, 0.66, layers(p * 0.016 + 57.0, 3));
	float shore = clamp(inland * 0.09, -14.0, 5.0);
	float dry = smoothstep(8.0, 60.0, inland);
	land.height = shore + dry * (9.0 * hills + land.gold * (22.0 + 62.0 * ridges * ridges)
			+ land.red * 20.0 * mesas + land.jungle * 5.0);
	// Hills close the horizon far behind the landing.
	float far = smoothstep(1500.0, 2300.0, -spot.y);
	land.height += far * 170.0 * ridges * ridges;
	land.gold = max(land.gold, far * smoothstep(0.42, 0.62, layers(p * 0.0016 + 4.0, 3)));
	return land;
}
