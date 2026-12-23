// Helpers for the shaders that walk through a volume behind every pixel.

// On an RX 6650 XT the depth texture has stray blocks of 8 by 4 pixels that read as far away. The rows above and
// below such a block are right.
const float DEPTH_BLOCK_ROWS = 4.0;

// The world position of the nearest solid thing at a pixel.
vec3 seen_point(sampler2D depth_texture, vec2 uv, mat4 inverse_projection, mat4 inverse_view) {
	vec2 row = vec2(0.0, DEPTH_BLOCK_ROWS / float(textureSize(depth_texture, 0).y));
	float above = textureLod(depth_texture, uv - row, 0.0).r;
	float below = textureLod(depth_texture, uv + row, 0.0).r;
	// Near is 1 and far is 0, so a pixel that reads farther than both neighbours is a hole and takes the farther one.
	float depth = max(textureLod(depth_texture, uv, 0.0).r, min(above, below));
	depth = max(depth, 0.0000001);  // 0 is the sky, infinitely far.
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return (inverse_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

// Offsets the first step per pixel, which turns bands into a grain the film layer hides.
float interleaved_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
