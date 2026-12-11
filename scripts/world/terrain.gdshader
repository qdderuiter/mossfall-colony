shader_type canvas_item;
// Paints the whole planet surface in one pass: soft blended biomes with painted
// detail and relief, drifting cloud shadows, and living water with depth,
// caustics, shore foam and sun glints.
// land_tex (also the Sprite2D texture, for its size) holds land weights: R meadow, G jungle, B highlands, A shore.
// water_tex: R water mask, G depth (0 at shore, 1 deep), B lake (1) vs ocean (0).

uniform sampler2D land_tex : filter_linear, repeat_disable;
uniform sampler2D water_tex : filter_linear, repeat_disable;
uniform sampler2D deposit_off_tex : filter_nearest, repeat_disable;  // per cell: RG sprite jitter in cells + 0.5, B size / 2
uniform sampler2D deposit_tex : filter_nearest, repeat_disable;  // per cell: RGB tint, A kind (1 rock, 0.66 plant, 0.33 tree)
uniform sampler2D height_tex : filter_linear, repeat_disable;  // baked fake height, 0 hollow .. 1 hill
uniform sampler2D shade_tex : filter_linear, repeat_disable;  // R tree proximity, G rock proximity
uniform float map_cells = 256.0;
uniform float sun = 1.0;  // 0 at night, 1 in daylight
uniform vec2 sun_dir = vec2(-0.55, -0.83);  // light comes from the upper left

// --- palette: green and blue, with soft Venus gold in the highlands ---
const vec3 MEADOW_A = vec3(0.47, 0.62, 0.38);
const vec3 MEADOW_B = vec3(0.36, 0.55, 0.36);
const vec3 MEADOW_CLAY = vec3(0.64, 0.55, 0.39);
const vec3 JUNGLE_DEEP = vec3(0.09, 0.30, 0.22);
const vec3 JUNGLE_MID = vec3(0.15, 0.43, 0.32);
const vec3 JUNGLE_TOP = vec3(0.32, 0.60, 0.36);
const vec3 HIGH_GOLD = vec3(0.74, 0.72, 0.47);
const vec3 HIGH_MINT = vec3(0.56, 0.68, 0.47);
const vec3 HIGH_STONE = vec3(0.66, 0.62, 0.52);
const vec3 SAND = vec3(0.88, 0.83, 0.66);
const vec3 WET_SAND = vec3(0.62, 0.62, 0.52);
const vec3 SHALLOW = vec3(0.30, 0.74, 0.74);
const vec3 MID_WATER = vec3(0.08, 0.46, 0.64);
const vec3 DEEP_WATER = vec3(0.04, 0.24, 0.45);
const vec3 LAKE_TINT = vec3(0.20, 0.66, 0.62);
const vec3 SUN_GLINT = vec3(1.0, 0.97, 0.86);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		v += a * vnoise(p);
		p = r * p * 2.03 + 17.1;
		a *= 0.5;
	}
	return v;
}

float height_at(vec2 uv) {
	return texture(height_tex, uv).r;
}

vec3 land_color(vec2 cell, vec4 lw, float wet, float h) {
	float big = fbm(cell * 0.09, 4);
	float mid = fbm(cell * 0.45 + 7.0, 4);
	float fine = fbm(cell * 2.2 + 3.0, 3);
	// brush-stroke grain, stretched along a gentle diagonal
	vec2 sp = mat2(vec2(0.9, 0.45), vec2(-0.25, 0.5)) * cell;
	float grain = fbm(sp * 6.0, 3) - 0.5;

	// Meadow: sage and moss, with warm clay patches that hint at iron underneath.
	vec3 meadow = mix(MEADOW_B, MEADOW_A, smoothstep(0.3, 0.7, mid));
	meadow = mix(meadow, MEADOW_CLAY, smoothstep(0.6, 0.75, big) * 0.35);
	meadow *= 0.93 + 0.12 * fine + 0.12 * grain;

	// Jungle: layered canopy, dark gaps between lit crowns.
	float crowns = fbm(cell * 0.9 + 11.0, 4);
	vec3 jungle = mix(JUNGLE_DEEP, JUNGLE_MID, smoothstep(0.35, 0.55, crowns));
	jungle = mix(jungle, JUNGLE_TOP, smoothstep(0.58, 0.75, crowns) * 0.8);
	jungle = mix(jungle, vec3(0.10, 0.40, 0.42), smoothstep(0.55, 0.75, big) * 0.35);  // teal moss
	jungle *= 0.9 + 0.16 * fine + 0.1 * grain;

	// Highlands: pale gold haze with mint lichen and soft rock strata.
	// strata wrap around the hills instead of running straight across the map
	float strata = sin((h * 18.0 + mid * 2.0) * PI) * 0.5 + 0.5;
	vec3 high = mix(HIGH_GOLD, HIGH_MINT, smoothstep(0.3, 0.6, mid) * 0.75);
	high = mix(high, HIGH_STONE, smoothstep(0.7, 0.95, strata) * 0.35);
	high *= 0.94 + 0.1 * fine + 0.08 * grain;

	vec3 sand = mix(SAND, SAND * 0.93, fine);

	vec3 c = meadow * lw.r + jungle * lw.g + high * lw.b + sand * lw.a;
	c = mix(c, WET_SAND * (0.85 + 0.15 * fine), wet);
	// very low frequency tint drift: yellow-green one way, blue-green the other
	float drift = smoothstep(0.3, 0.7, fbm(cell * 0.015 + 90.0, 3));
	return c * mix(vec3(1.05, 1.03, 0.93), vec3(0.94, 1.0, 1.07), drift);
}

vec3 water_color(vec2 cell, vec4 wt, vec2 screen_uv) {
	float depth = clamp(wt.g, 0.0, 1.0);
	vec3 deepc = mix(DEEP_WATER, MID_WATER, wt.b * 0.6);
	vec3 shallow = mix(SHALLOW, LAKE_TINT, wt.b * 0.5);
	vec3 c = mix(shallow, MID_WATER, smoothstep(0.0, 0.3, depth));
	c = mix(c, deepc, smoothstep(0.3, 1.0, depth));

	// gentle swell
	float t = TIME;
	float w1 = fbm(cell * 0.55 + vec2(t * 0.10, t * 0.04), 4);
	float w2 = fbm(cell * 0.8 - vec2(t * 0.05, t * 0.09) + 40.0, 4);
	float swell = w1 + w2 - 1.0;
	c *= 0.93 + 0.22 * swell;

	// caustic ripples in the shallows
	float ca = abs(vnoise(cell * 2.4 + vec2(t * 0.35, t * 0.2)) - vnoise(cell * 2.4 - vec2(t * 0.25, t * 0.3) + 9.0));
	c += vec3(0.55, 0.85, 0.80) * smoothstep(0.09, 0.0, ca) * (1.0 - smoothstep(0.0, 0.45, depth)) * 0.15;

	// sun glints, strongest along a broad band toward the sun
	float band = 0.45 + 0.55 * smoothstep(1.3, 0.0, length((screen_uv - vec2(0.25, 0.2)) * vec2(1.0, 1.6)));
	float g = vnoise(cell * 9.0 + vec2(t * 0.9, t * 0.35)) * vnoise(cell * 11.0 - vec2(t * 0.6, t * 0.8) + 3.0);
	float glint = smoothstep(0.56, 0.76, g) * smoothstep(0.4, 0.7, w1) * (1.0 - 0.45 * depth);
	// broad soft sheen where the swell faces the sun
	float sheen = smoothstep(0.55, 0.85, w1) * 0.18;
	c = mix(c, SUN_GLINT, (glint * 0.9 + sheen) * band * (0.15 + 0.85 * sun));
	return c;
}

// --- small-scale texture: grass blades, soil grain, and painted decals ----

// One layer of short grass blades: each sub-cell holds a slanted stroke,
// lit at the tip and shaded at the root, so the ground reads as a lawn up close.
float blades(vec2 p, float seed) {
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(id + seed);
	vec2 o = vec2(hash(id + seed + 5.0), hash(id + seed + 9.0)) - 0.5;
	f -= o * 0.5;
	float lean = (h - 0.5) * 0.9;
	f.x -= f.y * lean;
	float stroke = smoothstep(0.09, 0.02, abs(f.x)) * smoothstep(0.42, 0.25, abs(f.y));
	float shade = mix(-0.6, 1.0, smoothstep(0.3, -0.3, f.y));  // tip up = bright
	return stroke * shade * step(0.25, h);
}

// Round pebbles with a lit top-left and a shadowed bottom-right.
vec2 pebbles(vec2 p, float density, float seed) {
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(id + seed);
	if (h > density) return vec2(0.0);
	vec2 o = (vec2(hash(id + seed + 3.0), hash(id + seed + 7.0)) - 0.5) * 0.5;
	float r = 0.13 + 0.16 * hash(id + seed + 11.0);
	vec2 q = (f - o) * vec2(1.0, 1.35);
	float d = length(q);
	float body = smoothstep(r, r - 0.05, d);
	float lit = clamp(dot(normalize(q + 1e-4), vec2(-0.6, -0.8)) * 0.5 + 0.5, 0.0, 1.0);
	float shadow = smoothstep(r + 0.12, r, length(q - vec2(0.06, 0.08))) * (1.0 - body);
	return vec2(body * (lit - 0.35), shadow);
}

mat2 rot(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Nearest feature of a jittered lattice, sampled in a rotated and scaled domain so no
// layer lines up with the map axes. Returns xy = offset from the feature centre (in
// lattice units, rotated frame), z and w = two random numbers for the feature.
// `centre` is the feature's position in map cells, for masks that need it.
vec4 scatter(vec2 cell, float scale, float ang, float seed, out vec2 centre) {
	mat2 r = rot(ang);
	vec2 p = r * cell * scale;
	vec2 id = floor(p);
	float best = 1e9;
	vec2 bpos = vec2(0.0);
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 n = id + vec2(float(dx), float(dy));
			vec2 pos = n + vec2(hash(n + seed), hash(n + seed + 7.3));
			vec2 d = p - pos;
			float dd = dot(d, d);
			if (dd < best) {
				best = dd;
				bpos = pos;
			}
		}
	}
	centre = (bpos / scale) * r;
	return vec4(p - bpos, hash(bpos * 0.73 + seed + 13.7), hash(bpos * 1.31 + seed + 3.1));
}

// Voronoi crack lines: returns F2 - F1, small along the cell borders.
float cracks(vec2 cell, float scale, float ang) {
	vec2 p = rot(ang) * cell * scale;
	vec2 id = floor(p);
	float f1 = 1e9;
	float f2 = 1e9;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 n = id + vec2(float(dx), float(dy));
			vec2 pos = n + vec2(hash(n + 201.0), hash(n + 207.3));
			float d = length(p - pos);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return f2 - f1;
}

// On-screen size fade for fine decals: 0 when the decal would be a few pixels, 1 when clear.
float size_fade(float px_per_cell, float scale, float lo, float hi) {
	return smoothstep(lo, hi, px_per_cell / scale);
}

const vec2 SUN_LOCAL = vec2(-0.6, -0.8);

// Painted ground decals, each living in drifts and patches that low frequency masks
// open and close: tall grass, flower drifts, ferns, leaf litter, moss, dry cracked
// ground, stone clusters and pebbles on wet sand.
vec3 decals(vec3 c, vec2 cell, vec4 lw, float wet, float h, vec2 sh, float px) {
	float dry_land = 1.0 - wet;
	float meadow = lw.r * dry_land;
	float jungle = lw.g * dry_land;
	float high = lw.b * dry_land;
	float shore = lw.a;
	float grassy = meadow + jungle * 0.8 + high * 0.35;
	float lush = smoothstep(0.45, 0.65, fbm(cell * 0.06 + 5.0, 3));
	float dry = smoothstep(0.52, 0.68, fbm(cell * 0.05 + 21.0, 3));
	lush *= 1.0 - dry;
	float hollow = 1.0 - smoothstep(0.25, 0.55, h);
	float ridge = smoothstep(0.55, 0.8, h);
	float tree = sh.x;
	float near_rock = sh.y;
	vec2 ctr;

	// sun-dried and lush ground, damper and darker in the hollows
	c = mix(c, c * vec3(1.12, 1.06, 0.80), dry * 0.4 * grassy);
	c = mix(c, c * vec3(0.84, 0.97, 0.93), clamp(lush + hollow * 0.4, 0.0, 1.0) * 0.3 * grassy);

	// moss: soft teal blotches in the jungle, around rocks and in damp hollows
	float moss_w = (jungle * 0.6 + near_rock + hollow * lush * 0.6) * (1.0 - shore);
	if (moss_w > 0.02) {
		float mm = smoothstep(0.5, 0.68, fbm(cell * 1.3 + 60.0, 3));
		vec3 moss = vec3(0.22, 0.50, 0.37) * (0.88 + 0.25 * fbm(cell * 4.0 + 8.0, 2));
		c = mix(c, moss, clamp(moss_w, 0.0, 1.0) * mm * 0.5);
	}

	// tall grass patches: leaning clumps of strokes, dark at the root and light at the tip
	float grass_w = (meadow + jungle * 0.5 + high * 0.3) * (1.0 - near_rock * 0.7);
	if (grass_w > 0.02) {
		vec4 s = scatter(cell, 1.6, 0.37, 3.0, ctr);
		float dens = (0.4 + 0.5 * lush + 0.3 * hollow) * grass_w;
		if (s.z < dens) {
			float rad = 0.3 + 0.2 * s.w;
			// blades fan out from a root point near the bottom of the clump, bent by the wind
			vec2 v = s.xy - vec2(0.0, rad * 0.45);
			float r = length(v);
			float ang = atan(v.x, -v.y) - 0.35 * r / rad;
			float u = ang * 7.5 + s.z * 19.0;
			float k = abs(fract(u) - 0.5);
			float sid = hash(vec2(floor(u), s.z * 50.0));
			float len = rad * (0.7 + 0.5 * sid);
			float t = r / len;
			float width = 0.34 * (1.0 - 0.5 * clamp(t, 0.0, 1.0));
			float shape = smoothstep(width, width * 0.5, k) * smoothstep(1.0, 0.8, t) * step(abs(ang), 1.1) * smoothstep(0.02, 0.08, r);
			float env = 1.0;
			vec3 blade = c * mix(0.72, 1.38, clamp(t, 0.0, 1.0)) * vec3(1.02, 1.06, 0.9);
			float sz = size_fade(px, 1.6, 20.0, 40.0);
			c = mix(c, c * 0.84, smoothstep(rad * 0.9, rad * 0.2, length(s.xy)) * 0.35 * sz);
			c = mix(c, blade, shape * 0.85 * sz);
		}
	}

	// flower drifts: a drift picks one muted colour, florets fill its inside
	float flower_w = (meadow + high * 0.6) * (1.0 - near_rock) * (1.0 - shore);
	if (flower_w > 0.02) {
		vec4 d1 = scatter(cell, 0.6, 1.1, 40.0, ctr);
		float rd = 0.34 + 0.2 * d1.w;
		float dd = length(d1.xy) / rd;
		if (dd < 1.0 && d1.z < 0.3 * (0.25 + lush) * flower_w) {
			vec4 f = scatter(cell, 5.0, 2.3, 50.0, ctr);
			if (f.z < 0.8 * (1.0 - dd * 0.6)) {
				int pick = int(d1.w * 4.0);
				if (high > 0.5) pick = 2 + (pick & 1);
				vec3 fc = vec3(0.72, 0.80, 0.93);
				if (pick == 1) fc = vec3(0.95, 0.92, 0.78);
				else if (pick == 2) fc = vec3(0.77, 0.69, 0.88);
				else if (pick == 3) fc = vec3(0.92, 0.80, 0.46);
				if (fract(f.w * 7.0) < 0.2) fc = vec3(0.95, 0.92, 0.80);  // a few cream ones in any drift
				float fr = 0.28 + 0.2 * f.w;
				float body = smoothstep(fr, fr * 0.45, length(f.xy));
				float fade = size_fade(px, 5.0, 7.0, 12.0) * (1.0 - smoothstep(0.7, 1.0, dd));
				c = mix(c, fc * (0.9 + 0.2 * dot(normalize(f.xy + 1e-4), SUN_LOCAL) * smoothstep(0.0, fr, length(f.xy))), body * 0.85 * fade);
			}
		}
	}

	// ferns: lobed fronds in jungle beds, and in the shade on meadows
	float fern_w = jungle + meadow * 0.3 * tree;
	if (fern_w > 0.02) {
		vec4 s = scatter(cell, 1.2, 1.7, 70.0, ctr);
		if (s.z < 0.2 * fern_w * (0.5 + hollow + lush)) {
			float rad = 0.34 + 0.16 * s.w;
			float a = atan(s.xy.y, s.xy.x);
			float r = length(s.xy * vec2(1.0, 1.15));
			float lobes = 0.5 + 0.5 * cos(a * (4.0 + floor(s.w * 3.0)) + s.z * 6.28);
			float big_r = rad * (0.6 + 0.4 * lobes);
			float body = smoothstep(big_r, big_r * 0.45, r);
			float pin = 0.92 + 0.08 * sin(r * 55.0);
			float rel = clamp(r / big_r, 0.0, 1.0);
			float lit = 0.5 + 0.5 * dot(s.xy / max(length(s.xy), 1e-3), SUN_LOCAL);
			vec3 fc = mix(vec3(0.14, 0.40, 0.27), vec3(0.42, 0.66, 0.38), smoothstep(0.1, 1.0, rel));
			fc *= (0.88 + 0.28 * lit * rel) * pin;
			float sh_d = smoothstep(big_r * 1.25, big_r * 0.6, length(s.xy - vec2(0.05, 0.07))) * (1.0 - body);
			c *= 1.0 - sh_d * 0.15;
			c = mix(c, mix(c, fc, 0.6), body * 0.7);
		}
	}

	// leaf litter under trees, pebbles along wet sand (the same fine scatter)
	float dens_l = 0.5 * tree * (1.0 - shore) + 0.04 * jungle;
	float dens_p = 0.3 * shore * (0.3 + wet);
	if (dens_l > 0.02 || dens_p > 0.02) {
		vec4 s = scatter(cell, 7.0, 0.8, 90.0, ctr);
		float fade = size_fade(px, 7.0, 7.0, 12.0);
		vec2 q = rot(s.z * 6.28) * s.xy;
		if (s.z < dens_l) {
			float sz = 0.6 + 0.5 * s.w;
			float d = length(q / vec2(0.42 * sz, 0.2 * sz));
			vec3 lc = mix(vec3(0.46, 0.38, 0.24), vec3(0.42, 0.48, 0.26), step(0.5, fract(s.w * 7.0)));
			lc *= 0.85 + 0.3 * smoothstep(-0.2, 0.2, q.x);
			c = mix(c, lc, smoothstep(1.0, 0.5, d) * 0.65 * fade);
		} else if (s.z < dens_p) {
			float r = 0.24 + 0.14 * s.w;
			float d = length(s.xy * vec2(1.0, 1.2));
			float lit = 0.5 + 0.5 * dot(normalize(s.xy + 1e-4), SUN_LOCAL);
			vec3 pc = vec3(0.84, 0.80, 0.70) * (0.8 + 0.3 * lit);
			float shd = smoothstep(r + 0.15, r, length(s.xy - vec2(0.07, 0.1))) * (1.0 - smoothstep(r, r - 0.08, d));
			c *= 1.0 - shd * 0.2 * fade;
			c = mix(c, pc, smoothstep(r, r - 0.08, d) * 0.9 * fade);
		}
	}

	// dry cracked ground: pale straw patches split by thin cracks, mostly on high dry ground
	float crack_w = smoothstep(0.25, 0.55, fbm(cell * 0.09 + 150.0, 3)) * clamp(dry + high * ridge * 0.5, 0.0, 1.0) * (high + meadow * 0.4) * (1.0 - near_rock * 0.5);
	if (crack_w > 0.05) {
		float zone = smoothstep(0.1, 0.45, crack_w);
		float line = smoothstep(0.07, 0.0, cracks(cell, 2.6, 0.9));
		c = mix(c, c * vec3(1.1, 1.04, 0.84) + 0.02, zone * 0.3);
		c = mix(c, c * vec3(0.62, 0.55, 0.45), line * zone * 0.3 * size_fade(px, 3.0, 12.0, 22.0));
	}

	// stone clusters: a few rounded stones grouped together, lit top-left
	float stone_w = (high + shore * 0.7 + meadow * 0.25) * (0.4 + ridge) * (1.0 - wet);
	if (stone_w > 0.02) {
		vec4 k = scatter(cell, 0.45, 0.6, 110.0, ctr);
		float cr = 0.34 + 0.16 * k.w;
		float dd = length(k.xy) / cr;
		if (dd < 1.0 && k.z < 0.14 * stone_w) {
			vec4 s = scatter(cell, 4.5, 2.9, 120.0, ctr);
			if (s.z < 0.75 * (1.0 - dd * 0.5)) {
				float r = 0.22 + 0.26 * s.w;
				vec2 q = rot(s.z * 6.28) * s.xy * vec2(0.8 + 0.5 * s.w, 1.25);
				float d = length(q);
				float body = smoothstep(r, r - 0.07, d);
				float lit = 0.5 + 0.5 * dot(normalize(q + 1e-4), SUN_LOCAL);
				vec3 sc = mix(HIGH_STONE, c, 0.3) * (0.78 + 0.4 * lit);
				float shd = smoothstep(r + 0.18, r, length(q - vec2(0.09, 0.12))) * (1.0 - body);
				float fade = size_fade(px, 4.5, 6.0, 11.0) * (1.0 - smoothstep(0.75, 1.0, dd));
				c *= 1.0 - shd * 0.22 * fade;
				c = mix(c, sc, body * 0.9 * fade);
			}
		}
	}
	return c;
}

vec3 micro_detail(vec3 c, vec2 cell, vec4 lw, float wet) {
	float grassy = (lw.r + lw.g * 0.8 + lw.b * 0.35) * (1.0 - wet);
	// a faint sheen of fine blades, sampled in a rotated, off-grid domain
	float b = blades(rot(0.5) * cell * vec2(11.3, 6.7), 0.0);
	c *= 1.0 + max(b, 0.0) * 0.04 * grassy;
	// soil grain everywhere, strongest on sand and highland rock
	float grit = vnoise(rot(1.0) * cell * 23.7) - 0.5;
	c *= 1.0 + grit * (0.05 + 0.07 * (lw.a + lw.b));
	return c;
}

// --- ground around deposits and trees: disturbed soil, rubble, contact shade -

const vec3 SOIL = vec3(0.33, 0.26, 0.19);

vec3 deposit_ground(vec3 col, vec2 cell, float light) {
	vec2 ci = floor(cell);
	float dirt = 0.0;
	float ao = 0.0;
	float halo = 0.0;
	vec3 tint = vec3(0.0);
	float tw = 0.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			ivec2 n = ivec2(ci) + ivec2(dx, dy);
			if (n.x < 0 || n.y < 0 || n.x >= int(map_cells) || n.y >= int(map_cells)) continue;
			vec4 d = texelFetch(deposit_tex, n, 0);
			if (d.a < 0.1) continue;
			bool rock = d.a > 0.8;
			bool tree = d.a < 0.5;
			vec4 off = texelFetch(deposit_off_tex, n, 0);
			vec2 ctr = vec2(n) + vec2(0.5, 0.6) + (off.rg - 0.5);
			vec2 rel = (cell - ctr) * vec2(1.0, 1.45);
			float r = length(rel);
			float wob = fbm(cell * 3.0 + vec2(float(n.x) * 3.1, float(n.y) * 1.7), 3);
			float radius = (rock ? 0.46 : (tree ? 0.36 : 0.3)) * mix(0.75, 1.2, off.b);
			float edge = radius * (0.65 + 0.7 * wob);
			// soil fades out into the grass instead of ending in a hard rim
			float p = 1.0 - smoothstep(edge * 0.45, edge, r);
			float amt = rock ? 1.0 : 0.7;
			dirt = max(dirt, p * amt);
			// trampled, sun-starved grass around it
			halo = max(halo, (1.0 - smoothstep(edge, edge * 1.9, r)) * amt);
			// contact shade, offset away from the sun
			float core = 1.0 - smoothstep(0.0, radius * 0.9, length((cell - ctr - vec2(0.05, 0.03)) * vec2(1.0, 1.7)));
			ao = max(ao, core * core * (rock ? 0.6 : 0.45));
			tint += d.rgb * p;
			tw += p;
		}
	}
	if (halo <= 0.0) return col;
	vec3 ore = tw > 0.0 ? tint / tw : SOIL;
	float n1 = fbm(cell * 6.0, 3);
	// soil borrows the local ground hue so it belongs to the biome
	vec3 soil = mix(SOIL, col * 0.55, 0.35);
	soil = mix(soil, ore * 0.6, 0.18) * (0.8 + 0.4 * n1);
	// a few chips of the ore scattered close to the base
	vec2 rb = pebbles(cell * 11.0, 0.35, 41.0);
	float rub = clamp(abs(rb.x) * 3.0, 0.0, 1.0) * smoothstep(0.2, 0.7, dirt);
	soil = mix(soil, mix(ore, soil, 0.3) * (1.0 + rb.x * 0.9), rub);
	soil *= 1.0 - rb.y * 0.3 * smoothstep(0.2, 0.7, dirt);
	// grass tufts survive in the soil, thinning toward the middle
	float g = clamp(blades(cell * vec2(9.0, 6.0), 5.0), 0.0, 1.0);
	float keep = (1.0 - smoothstep(0.2, 0.85, dirt)) * g;
	vec3 grass = col * mix(vec3(0.9, 0.92, 0.8), vec3(1.0), 0.5);
	vec3 ground = mix(col * vec3(0.93, 0.92, 0.84), col, 1.0 - halo * 0.6);
	ground = mix(ground, soil, smoothstep(0.0, 0.8, dirt));
	ground = mix(ground, grass * 1.1, keep * 0.85);
	ground *= 1.0 - ao * (0.6 + 0.25 * light);
	return ground;
}

void fragment() {
	vec2 cell = UV * map_cells;
	vec2 warp = vec2(fbm(cell * 0.3, 3), fbm(cell * 0.3 + 31.7, 3)) - 0.5;
	vec2 wuv = UV + warp * 0.9 / map_cells;

	vec4 lw = texture(land_tex, wuv);
	lw /= max(lw.r + lw.g + lw.b + lw.a, 0.001);
	float grassy = lw.a * 0.2;  // beaches stay a little grassy
	lw.a -= grassy;
	lw.r += grassy;
	vec4 wt = texture(water_tex, wuv);
	float wr = wt.r;

	// relief from the baked height: hills catch the light, hollows sink into shade
	float e = 1.5 / map_cells;
	float h = height_at(UV);
	float hx = height_at(UV + vec2(e, 0.0)) - height_at(UV - vec2(e, 0.0));
	float hy = height_at(UV + vec2(0.0, e)) - height_at(UV - vec2(0.0, e));
	float relief = clamp(-dot(vec2(hx, hy), sun_dir) * 4.0, -0.28, 0.28);
	float px = 1.0 / max(fwidth(cell.x), 1e-5);

	// only paint what is visible here: land, water, or both along the shore
	vec3 ground = vec3(0.0);
	if (wr < 0.56) {
		float wet = smoothstep(0.28, 0.48, wr) * 0.7;
		vec2 sh = texture(shade_tex, UV).rg;
		ground = land_color(cell, lw, wet, h);
		ground = micro_detail(ground, cell, lw, wet);
		ground = decals(ground, cell, lw, wet, h, sh, px);
		ground = deposit_ground(ground, cell, sun);
		float hollow = 1.0 - smoothstep(0.25, 0.55, h);
		ground *= mix(0.88, 1.07, smoothstep(0.2, 0.8, h));
		ground = mix(ground, ground * vec3(0.92, 0.98, 1.0), hollow * 0.3);
		ground *= 1.0 + relief * (0.4 + 0.6 * sun);
	}
	vec3 water = vec3(0.0);
	if (wr > 0.44) {
		water = water_color(cell, wt, SCREEN_UV);
	}

	// soft shore: foam lines that breathe in and out
	float foam_band = smoothstep(0.48, 0.55, wr) * (1.0 - smoothstep(0.58, 0.78, wr));
	float pulse = 0.5 + 0.5 * sin(TIME * 1.1 - wt.g * 30.0 + fbm(cell * 0.7, 3) * 6.0);
	float foam = foam_band * (0.35 + 0.65 * pulse) * smoothstep(0.35, 0.6, fbm(cell * 1.8 + TIME * 0.1, 3));
	water = mix(water, vec3(0.93, 0.97, 0.95), foam * 0.75);

	vec3 col = mix(ground, water, smoothstep(0.47, 0.53, wr));

	// drifting cloud shadows and warm sunlit gaps
	float cloud = fbm(cell * 0.035 + vec2(TIME * 0.012, TIME * 0.005), 4);
	col *= 1.0 - smoothstep(0.52, 0.72, cloud) * 0.16 * sun;
	col += vec3(0.05, 0.045, 0.02) * smoothstep(0.45, 0.25, cloud) * sun;

	COLOR = vec4(col, 1.0);
}
