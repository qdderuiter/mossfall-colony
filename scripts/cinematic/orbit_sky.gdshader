shader_type sky;
// The clouds of gas are soft, so a quarter of the pixels is enough. Stars stay at full resolution.
render_mode use_quarter_res_pass;

#include "res://scripts/cinematic/field.gdshaderinc"

const vec3 DEEP = vec3(0.0042, 0.0056, 0.0205);
const vec3 INDIGO = vec3(0.0062, 0.0092, 0.0440);
const vec3 TEAL = vec3(0.0010, 0.0160, 0.0270);
const vec3 ROSE = vec3(0.0300, 0.0085, 0.0330);

vec3 nebula(vec3 ray) {
	vec3 bend = vec3(layers(ray * 1.7, 4), layers(ray * 1.7 + 5.2, 4), layers(ray * 1.7 + 9.8, 4)) - 0.5;
	vec3 p = ray + bend * 1.15;
	float gas = layers(p * 2.4, 6);
	float lanes = layers(p * 4.6 + 21.0, 6);
	// One broad river of gas crosses the sky at a tilt.
	float across = ray.y + 0.42 * ray.x + bend.y * 0.7;
	float river = exp(-5.5 * across * across);
	float body = river * smoothstep(0.34, 0.74, gas);
	vec3 color = DEEP + INDIGO * (0.35 * gas + 0.9 * body);
	color += TEAL * smoothstep(0.46, 0.76, layers(p * 1.9 + 3.0, 4)) * (0.35 + river);
	color += ROSE * body * smoothstep(0.50, 0.78, gas) * 1.25;
	return color * (1.0 - 0.72 * river * smoothstep(0.46, 0.66, lanes));
}

// One point per cell, kept inside it so it fades out before the next cell.
// `share` is the part of the cells that holds a star.
vec3 stars(vec3 p, float radius, float share) {
	vec3 cell = floor(p);
	float seed = hash_cell(cell);
	vec3 traits = fract(seed * vec3(317.7, 673.3, 831.1));
	vec3 centre = 0.3 + 0.4 * traits.zxy;
	float away = length(fract(p) - centre) / radius;
	float glow = exp(-3.5 * away * away) * (1.0 - smoothstep(0.8, 1.3, away));
	// Few bright stars and many faint ones.
	float power = 0.12 + 1.9 * pow(traits.x, 7.0);
	vec3 tint = mix(vec3(0.55, 0.72, 1.0), vec3(1.0, 0.76, 0.52), smoothstep(0.35, 0.95, traits.y));
	return tint * glow * power * step(1.0 - share, fract(seed * 97.0));
}

void sky() {
	if (AT_QUARTER_RES_PASS || AT_CUBEMAP_PASS) {
		COLOR = nebula(EYEDIR);
	} else {
		vec3 gas = QUARTER_RES_COLOR.rgb;
		float dust = smoothstep(0.02, 0.07, gas.r + gas.b);
		COLOR = gas;
		COLOR += stars(EYEDIR * 210.0, 0.24, 0.22 + 0.4 * dust) * 0.55;
		COLOR += stars(EYEDIR * 118.0, 0.17, 0.16) * 1.1;
		COLOR += stars(EYEDIR * 46.0, 0.105, 0.12) * 3.2;
	}
}
