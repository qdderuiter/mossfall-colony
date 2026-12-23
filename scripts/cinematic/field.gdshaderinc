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

// Turn each octave against the last, so the lattice never lines up into visible squares.
const mat3 OCTAVE_TURN = mat3(vec3(0.0, 0.8, 0.6), vec3(-0.8, 0.36, -0.48), vec3(-0.6, -0.48, 0.64));

// A soft bump: 1 at the middle and near 0 past `reach`.
float bump(float away, float reach) {
	return exp(-away * away / (reach * reach));
}

// Layered noise, 0 to 1 and centred near 0.5.
float layers(vec3 p, int octaves) {
	float sum = 0.0;
	float weight = 0.5;
	float total = 0.0;
	for (int i = 0; i < octaves; i++) {
		sum += weight * field(p);
		total += weight;
		weight *= 0.5;
		p = OCTAVE_TURN * p * 2.03;
	}
	return sum / total;
}
