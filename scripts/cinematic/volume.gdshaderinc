// Helpers for the shaders that walk through a volume behind every pixel.

// The world position of the nearest solid thing at a pixel.
vec3 seen_point(sampler2D depth_texture, vec2 uv, mat4 inverse_projection, mat4 inverse_view) {
	float depth = max(textureLod(depth_texture, uv, 0.0).r, 0.0000001);  // 0 is the sky, infinitely far.
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return (inverse_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

// Offsets the first step per pixel, which turns bands into a grain the film layer hides.
float interleaved_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
