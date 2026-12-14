shader_type canvas_item;
// Morning fog over the 3D view: clear around the screen centre (where the camera follows the colonist),
// thick toward the edges so the far map is hidden. Set by WeatherFx.

uniform float strength = 0.0;  // 0..1 as the fog rolls in and lifts
uniform float aspect = 1.78;  // screen width / height, so the clear patch is round
uniform float clear_radius = 0.2;  // in screen heights
uniform float full_radius = 0.7;  // in screen heights
uniform vec3 fog_color : source_color = vec3(0.86, 0.89, 0.92);

const float NEAR_ALPHA = 0.08;  // a faint mist even round the colonist
const float FAR_ALPHA = 0.92;

void fragment() {
	float d = length((SCREEN_UV - 0.5) * vec2(aspect, 1.0));
	COLOR = vec4(fog_color, strength * mix(NEAR_ALPHA, FAR_ALPHA, smoothstep(clear_radius, full_radius, d)));
}
