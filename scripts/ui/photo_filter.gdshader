shader_type canvas_item;
// Photo mode colour grade over the finished 3D frame. The neutral values leave it untouched.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform vec3 tint = vec3(1.0);
uniform vec3 lift = vec3(0.0); // added to the shadows, fading out towards white
uniform float saturation = 1.0;
uniform float contrast = 1.0;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

void fragment() {
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;
	col = mix(vec3(dot(col, LUMA)), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	col = col * tint + lift * (1.0 - col);
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
