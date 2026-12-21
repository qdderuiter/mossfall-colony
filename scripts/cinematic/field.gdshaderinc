// Sample in 3D so neither the poles nor the longitude seam need special UVs.
float hash_cell(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float field(vec3 p) {
	vec3 cell = floor(p);
	vec3 t = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	float front = mix(
		mix(hash_cell(cell), hash_cell(cell + vec3(1, 0, 0)), t.x),
		mix(hash_cell(cell + vec3(0, 1, 0)), hash_cell(cell + vec3(1, 1, 0)), t.x), t.y);
	float back = mix(
		mix(hash_cell(cell + vec3(0, 0, 1)), hash_cell(cell + vec3(1, 0, 1)), t.x),
		mix(hash_cell(cell + vec3(0, 1, 1)), hash_cell(cell + vec3(1, 1, 1)), t.x), t.y);
	return mix(front, back, t.z);
}
