// The cloud layer the pod falls through. The volume that shows it and the ground in its shadow share this.

const float DECK_BOTTOM = 290.0;  // Metres above the sea.
const float DECK_TOP = 420.0;
const float DECK_DRIFT = 3.0;  // Metres per second.

uniform sampler3D cloud_noise : repeat_enable, filter_linear;

// Density from 0 to 1. The deck is closed at the coast and breaks up over the land, so the view opens ahead.
float cloud_density(vec3 spot, float clock) {
	float level = (spot.y - DECK_BOTTOM) / (DECK_TOP - DECK_BOTTOM);
	if (level <= 0.0 || level >= 1.0) {
		return 0.0;
	}
	vec3 p = spot + vec3(clock * DECK_DRIFT, 0.0, 0.0);
	float bank = texture(cloud_noise, p * vec3(0.0021, 0.0030, 0.0021)).r;
	float puffs = texture(cloud_noise, p * vec3(0.0085, 0.0150, 0.0085) + 0.31).r;
	float wisps = texture(cloud_noise, p * 0.0290 + 0.67).r;
	// Flat below and heaped above.
	float body = smoothstep(0.0, 0.16, level) * (1.0 - smoothstep(0.35, 1.0, level));
	float cover = mix(0.24, 0.02, smoothstep(170.0, 420.0, -spot.z));
	float mass = bank * 0.56 + puffs * 0.32 + wisps * 0.12;
	return clamp((mass - 0.60 + cover - 0.30 * (1.0 - body)) * 6.0, 0.0, 1.0);
}

// How much of the sun the deck takes away from a point below it, 0 to 1.
float cloud_shadow(vec3 spot, vec3 sunlight, float clock) {
	float middle = mix(DECK_BOTTOM, DECK_TOP, 0.35);
	return cloud_density(spot + sunlight * (middle - spot.y) / max(sunlight.y, 0.1), clock);
}
