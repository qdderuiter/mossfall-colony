shader_type canvas_item;

// The last layer over the picture: fade, the impact flash, vignette, a little grain and the 2.39:1
// frame.

const float FRAME_ASPECT = 2.39;
const vec3 BAR = vec3(0.008, 0.009, 0.018);
const vec3 FLASH = vec3(0.97, 0.94, 0.88);

uniform float fade : hint_range(0.0, 1.0) = 0.0;  // 1 hides the picture.
uniform float flash : hint_range(0.0, 1.0) = 0.0;  // 1 whites the picture out.
uniform float letterbox : hint_range(0.0, 1.0) = 1.0;
uniform float vignette = 0.42;
uniform float grain = 0.022;

float speck(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 pixels = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float corner = smoothstep(0.55, 1.75, length(p * vec2(1.0, 0.72)));
	float dark = vignette * corner;
	// New grain 24 times a second. Finer steps than the display also hide banding in the dark gas.
	float noise = speck(FRAGCOORD.xy + floor(fract(TIME) * 24.0) * 37.0) - 0.5;
	float speckle = abs(noise) * grain;
	vec3 color = mix(vec3(step(0.0, noise)) * 0.5, BAR, dark / max(dark + speckle, 0.0001));
	// Lay the fade over the grain, so a half-lit picture does not turn to noise.
	float under = max(dark, speckle) * (1.0 - fade);
	float cover = under + fade;
	color = mix(color, BAR, fade / max(cover, 0.0001));
	float lit = cover * (1.0 - flash) + flash;
	color = mix(color, FLASH, flash / max(lit, 0.0001));
	cover = lit;

	float bar = 0.5 * letterbox * max(0.0, 1.0 - pixels.x / pixels.y / FRAME_ASPECT);
	float inside = step(bar, SCREEN_UV.y) * step(SCREEN_UV.y, 1.0 - bar);
	COLOR = vec4(mix(BAR, color, inside), mix(1.0, cover, inside));
}
