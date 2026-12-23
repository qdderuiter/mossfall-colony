shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The ground of the 3D world, ported from the old 2D terrain shader (palette, noise, land,
// water and micro-detail functions kept). Real normals and the sun do the relief shading.
// Height comes from a baked texture (TerrainView), so ponds are lowered into the mesh and
// GDScript can read the same height the GPU draws.

uniform sampler2D land_tex : filter_linear, repeat_disable;
uniform sampler2D water_tex : filter_linear, repeat_disable;
uniform sampler2D deposit_tex : filter_nearest, repeat_disable;  // per cell: RGB tint, A kind (1 rock, 0.66 plant, 0.33 tree)
uniform sampler2D zone_tex : filter_linear, repeat_disable;  // per cell: premultiplied zone colour, A its strength (higher on the outline)
uniform sampler2D range_tex : filter_linear, repeat_disable;  // per cell: premultiplied drone hub range
uniform sampler2D road_tex : filter_nearest, repeat_disable;  // per cell: R road, G neighbour bits (RoadView)
uniform float range_overlay = 0.0;  // 0..1 fade of range_tex, set by TerrainView (Z key only)
uniform float zone_overlay = 0.0;  // 0..1 fade, set by TerrainView (Z key)
uniform float map_cells = 256.0;
uniform float cell_m = 1.47;  // metres per grid cell, same scale as the tree and deposit sprites
global uniform float anim_time;  // seconds run unpaused (GameClock), so water stops on pause
uniform float sun = 1.0;
uniform float cloud_time = 0.0;  // game seconds (GameClock.elapsed), set by TerrainView; clouds follow the game clock, not the frame clock
uniform sampler2D height_tex : filter_linear, repeat_disable;  // metres, baked by TerrainView (one texel per cell centre)
uniform float lift = 1.9;  // lights are dimmer on average than the 2D flat colours, so lift the ground to match

uniform vec3 season_tint = vec3(1.0);  // colour multiplier of the season, white = the lush look; set by TerrainView.set_season_tint
uniform float wetness = 0.0;  // 0..1 rain on the ground, set by TerrainView.set_wetness
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;  // see MeadowDetail for its channels
uniform float detail_cells = 4.0;  // cells one detail tile spans
uniform sampler2D noise_tex : filter_linear, repeat_enable;  // hash() of the lattice points, baked by GroundNoise
uniform float noise_size = 2048.0;  // lattice points per side of noise_tex
const float DETAIL_WARP = 1.2;  // cells the tile is bent by, so the repeat does not show as a grid
const float DETAIL_VALUE = 0.6;  // the detail texture's R 0..1 gives -30 % to +30 % brightness
const float BLADE_ROUGHNESS = 0.1;  // lit tips are glossier than roots by up to this
const vec3 BLADE_TIP = vec3(0.64, 0.74, 0.30);  // yellow-green of the painted blade tips
const float BLADE_TIP_FROM = 0.6;  // R above this turns towards BLADE_TIP
const float BLADE_TIP_MIX = 0.75;
const vec3 PEBBLE_EARTH = vec3(0.54, 0.45, 0.34);
const vec3 PEBBLE_TAN = vec3(0.74, 0.66, 0.52);
const vec3 PEBBLE_SLATE = vec3(0.50, 0.55, 0.60);
const float PEBBLE_STRENGTH = 0.9;  // share of a pebble's own colour
const float DAPPLE_CELLS = 11.0;  // cells the small dapple lookup spans, so its patches are about 1.4 cells
const float DAPPLE_TEAR = 0.22;
const mat2 DAPPLE_TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));  // off the grain tile's axes, so neither repeats visibly
const vec3 DAPPLE_SHADE = vec3(0.21, 0.36, 0.24);  // dark olive hollows
const vec3 DAPPLE_SUN = vec3(0.52, 0.65, 0.31);  // light olive crowns
// cells spanned by the three broad colour-field lookups; unequal, so their patches never line up
const float SUNNY_CELLS = 97.0;
const float SHADE_CELLS = 131.0;
const float OLIVE_CELLS = 73.0;
const float JUNGLE_FADE_IN = 0.12;  // jungle weight below which a pixel looks like plain meadow
const float MEADOW_ONLY_BELOW = 0.01;  // below this share of other biomes a pixel skips their painted detail
const float PUDDLE_SCALE = 0.8;  // noise cycles per cell, so a puddle spans about a cell
const float PUDDLE_EDGE_LOW = 0.54;  // noise below this stays soil, above PUDDLE_EDGE_HIGH is open puddle
const float PUDDLE_EDGE_HIGH = 0.64;
const float SOAKED_DARKEN = 0.12;  // share of brightness wet soil and grass lose
const vec3 PUDDLE_TINT = vec3(0.62, 0.72, 0.85);  // darker and bluer, the sky in the water
const float PUDDLE_ROUGHNESS = 0.18;
const float PUDDLE_SPECULAR = 0.5;

varying vec2 v_cell;

// --- palette: green and blue, with soft Venus gold in the highlands ---
const vec3 MEADOW_A = vec3(0.41, 0.57, 0.32);  // deeper warm meadow green
const vec3 MEADOW_B = vec3(0.34, 0.52, 0.32);  // deeper cool meadow green
const vec3 MEADOW_CLAY = vec3(0.56, 0.50, 0.36);  // subdued warm patch
const vec3 MEADOW_LIGHT = vec3(0.50, 0.63, 0.31);  // sunlit meadow green
const vec3 MEADOW_MOSS = vec3(0.27, 0.45, 0.33);  // deep blue-green shaded fields
const vec3 MEADOW_OLIVE = vec3(0.42, 0.51, 0.29);  // muted sage-olive fields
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

// Keep in sync with GroundNoise, which bakes it.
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

// vnoise() for a fraction of the cost: one filtered lookup blends the four baked corner values. It is exact to about
// 1/256 and repeats outside the baked window, so these stay on vnoise(): the warp, which bends the grass texture and
// would shift its blades, moving water, and grain too fine for the window.
float noise_baked(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	return textureLod(noise_tex, (i + f * f * (3.0 - 2.0 * f) + 0.5) / noise_size, 0.0).r;
}

vec2 next_octave(vec2 p) {
	return mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 17.1;
}

float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * vnoise(p);
		p = next_octave(p);
		a *= 0.5;
	}
	return v;
}

// fbm() on noise_baked(): the same value, see there for when to use it.
float fbm_baked(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * noise_baked(p);
		p = next_octave(p);
		a *= 0.5;
	}
	return v;
}

// `fields` holds the baked patch noise (detail A) for the sunny, shaded and olive colour fields.
vec3 land_color(vec2 cell, vec4 lw, float wet, vec3 fields) {
	float big = fbm_baked(cell * 0.09, 4);
	float mid = fbm_baked(cell * 0.45 + 7.0, 4);
	// fine and brush-stroke grain for the other biomes and wet shores; plains take theirs from the detail texture
	float fine = 0.5;
	float grain = 0.0;
	if (1.0 - lw.r > MEADOW_ONLY_BELOW || wet > 0.0) {
		fine = fbm(cell * 2.2 + 3.0, 3);
		// brush-stroke grain, stretched along a gentle diagonal
		vec2 sp = mat2(vec2(0.9, 0.45), vec2(-0.25, 0.5)) * cell;
		grain = fbm(sp * 6.0, 3) - 0.5;
	}

	// Meadow: soft colour fields, 6 to 20 cells across, in world space (no chunk seams).
	// Deeper meadow greens, muted olive and blue-green shade blend smoothly without drifting into pale yellow-lime.
	vec3 meadow = mix(MEADOW_B, MEADOW_A, smoothstep(0.3, 0.7, mid));
	meadow = mix(meadow, MEADOW_OLIVE, smoothstep(0.5, 0.75, fields.z) * 0.55);
	meadow = mix(meadow, MEADOW_LIGHT, smoothstep(0.55, 0.8, fields.x) * 0.65);
	meadow = mix(meadow, MEADOW_MOSS, smoothstep(0.5, 0.75, fields.y) * 0.82);
	meadow = mix(meadow, MEADOW_CLAY, smoothstep(0.65, 0.8, big) * 0.12);
	// very low contrast fine grain, so the lawn stays calm
	meadow *= 0.985 + 0.02 * fine + 0.02 * grain;

	// Jungle: layered canopy, dark gaps between lit crowns.
	// Soften the teal moss tint and high-contrast canopy mottling smoothly into the local meadow
	// across the feathered edge so no dark or hard teal-to-green band remains.
	// below JUNGLE_FADE_IN the mix at the end gives plain meadow, so the canopy noise is skipped
	vec3 jungle = meadow;
	if (lw.g > JUNGLE_FADE_IN) {
		float jungle_core = smoothstep(0.32, 0.92, lw.g);
		float crowns = fbm(cell * 0.9 + 11.0, 4);
		float soft_crowns = mix(0.52, crowns, mix(0.35, 1.0, jungle_core));
		jungle = mix(JUNGLE_DEEP, JUNGLE_MID, smoothstep(0.35, 0.55, soft_crowns));
		jungle = mix(jungle, JUNGLE_TOP, smoothstep(0.58, 0.75, soft_crowns) * 0.8 * mix(0.25, 1.0, jungle_core));
		jungle = mix(jungle, vec3(0.10, 0.40, 0.42), smoothstep(0.55, 0.75, big) * 0.35 * jungle_core);  // teal moss
		jungle = mix(meadow, jungle, smoothstep(JUNGLE_FADE_IN, 0.82, lw.g));
		float j_grain = mix(0.02, 0.16, jungle_core);
		jungle *= mix(0.985, 0.9, jungle_core) + j_grain * fine + mix(0.02, 0.1, jungle_core) * grain;
	}

	// Highlands: pale gold haze with mint lichen and soft rock strata.
	float strata = sin((cell.y + mid * 6.0) * 1.7) * 0.5 + 0.5;
	vec3 high = mix(HIGH_GOLD, HIGH_MINT, smoothstep(0.3, 0.6, mid) * 0.75);
	high = mix(high, HIGH_STONE, smoothstep(0.7, 0.95, strata) * 0.35);
	high *= 0.94 + 0.1 * fine + 0.08 * grain;

	vec3 sand = mix(SAND, SAND * 0.93, fine);

	vec3 c = meadow * lw.r + jungle * lw.g + high * lw.b + sand * lw.a;
	return mix(c, WET_SAND * (0.85 + 0.15 * fine), wet);
}

vec3 water_color(vec2 cell, vec4 wt, vec2 screen_uv) {
	float depth = clamp(wt.g, 0.0, 1.0);
	vec3 deepc = mix(DEEP_WATER, MID_WATER, wt.b * 0.6);
	vec3 shallow = mix(SHALLOW, LAKE_TINT, wt.b * 0.5);
	vec3 c = mix(shallow, MID_WATER, smoothstep(0.0, 0.3, depth));
	c = mix(c, deepc, smoothstep(0.3, 1.0, depth));

	// gentle swell
	float t = anim_time;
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

// --- small-scale texture: grass blades, pebbles, soil grain ---------------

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

// Soft grass clumps: each sub-cell holds a rounded tuft, lit on its upper-left
// and casting a small shadow down-right, so the lawn has painted volume.
vec2 tufts(vec2 p, float seed) {
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(id + seed);
	vec2 o = (vec2(hash(id + seed + 5.0), hash(id + seed + 9.0)) - 0.5) * 0.45;
	vec2 q = (f - o) * vec2(1.0, 1.3);
	float r = 0.22 + 0.2 * h;
	float wob = 1.0 + 0.18 * sin(atan(q.y, q.x) * 5.0 + h * 20.0);
	float d = length(q) / wob;
	float body = smoothstep(r, r * 0.55, d);
	float lit = clamp((-q.y * 0.9 - q.x * 0.5) / r, -1.0, 1.0);
	float shadow = smoothstep(r * 1.05, r * 0.4, length(q - vec2(0.06, 0.1))) * (1.0 - body);
	return vec2(body * (0.35 + 0.65 * lit), shadow) * step(0.2, h);
}

// Painted tufts, blades and pebbles for every biome but the plains, where the detail texture (meadow_detail)
// draws the breakup for far less per pixel. `other` is the non-meadow share, so the two cross-fade at borders.
vec3 painted_detail(vec3 c, vec2 cell, vec4 lw, float grassy, float other) {
	float patchy = smoothstep(0.25, 0.65, fbm_baked(cell * 0.7 + 4.0, 3));
	vec2 t1 = tufts(cell * 3.2, 0.0);
	vec2 t2 = tufts(cell * 5.5 + 0.37, 17.0);
	float quiet = smoothstep(0.35, 0.6, fbm_baked(cell * 0.09 + 203.0, 3));  // open patches with almost no texture
	float lawn = grassy * (0.55 + 0.45 * patchy) * (0.25 + 0.75 * quiet) * other;
	// the tuft dots stay faint: broad colour fields carry the look, not a repeating pattern
	c *= 1.0 + (t1.x * 0.05 + t2.x * 0.03) * lawn;
	c *= 1.0 - (t1.y * 0.05 + t2.y * 0.025) * lawn;
	// a few fine blades catch the light on top of the clumps
	float b = blades(cell * vec2(12.0, 7.0), 0.0);
	c *= 1.0 + max(b, 0.0) * 0.03 * lawn;
	// scattered pebbles on highlands and beaches
	vec2 pb = pebbles(cell * 4.0, 0.10 * lw.b + 0.06 * lw.a, 3.0) * other;
	vec3 stone = mix(HIGH_STONE, SAND, lw.a) * 0.95;
	c = mix(c, mix(stone, c, 0.35) * (1.0 + pb.x * 0.45), clamp(abs(pb.x) * 3.0, 0.0, 1.0) * step(0.001, abs(pb.x)));
	c *= 1.0 - pb.y * 0.22;
	return c;
}

vec3 micro_detail(vec3 c, vec2 cell, vec4 lw, float wet) {
	float grassy = (lw.r + lw.g * 0.8 + lw.b * 0.35) * (1.0 - wet);
	// sun-dried and lush patches drift across the lawn
	float dry = smoothstep(0.55, 0.8, fbm_baked(cell * 0.33 + 21.0, 4));
	float lush = smoothstep(0.6, 0.85, fbm_baked(cell * 0.5 + 57.0, 3));
	c = mix(c, c * vec3(1.08, 1.04, 0.84), dry * 0.3 * grassy);
	c = mix(c, c * vec3(0.86, 0.96, 0.94), lush * 0.3 * grassy);
	// soil grain everywhere, strongest on sand and highland rock
	float grit = hash(floor(cell * 22.0)) - 0.5;
	c *= 1.0 + grit * (0.015 + 0.05 * (lw.a + lw.b));
	float other = 1.0 - lw.r;
	if (other > MEADOW_ONLY_BELOW) {
		c = painted_detail(c, cell, lw, grassy, other);
	}
	return c;
}


// Plains only, weighted by `meadow`: dapples of dark and light olive, then grain, blade tufts and pebbles from
// the detail texture.
vec3 meadow_detail(vec3 c, vec4 detail, float dapple, float meadow) {
	// the grain breaks the patch outlines up, so they read as turf rather than blobs
	float torn = dapple + (detail.r - 0.5) * DAPPLE_TEAR;
	c = mix(c, DAPPLE_SHADE, smoothstep(0.5, 0.74, torn) * 0.6 * meadow);
	c = mix(c, DAPPLE_SUN, smoothstep(0.5, 0.26, torn) * 0.45 * meadow);
	c = mix(c, BLADE_TIP, smoothstep(BLADE_TIP_FROM, 0.95, detail.r) * BLADE_TIP_MIX * meadow * (1.0 - detail.g));
	vec3 pebble = detail.b < 0.5 ? mix(PEBBLE_EARTH, PEBBLE_TAN, detail.b * 2.0)
			: mix(PEBBLE_TAN, PEBBLE_SLATE, detail.b * 2.0 - 1.0);
	// pebbles gather in the lighter patches, so the tile's repeat does not read as a pattern
	c = mix(c, pebble, detail.g * PEBBLE_STRENGTH * meadow * smoothstep(0.76, 0.52, dapple));
	return c * (1.0 + (detail.r - 0.5) * DETAIL_VALUE * meadow);
}

// --- ground around deposits and trees: disturbed soil, rubble, contact shade -

const vec3 SOIL = vec3(0.45, 0.36, 0.26);  // lighter than 2D: 3D light is darker on average
// Radii from its centre at which a deposit stops changing the ground: the widest ragged edge (0.65 + 0.7 * 0.875, the
// most fbm() gives with 3 octaves) times the 1.9 of the halo.
const float DEPOSIT_REACH = 2.4;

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
			vec2 ctr = vec2(n) + vec2(0.5, 0.6);
			vec2 rel = (cell - ctr) * vec2(1.0, 1.45);
			float r = length(rel);
			float radius = rock ? 0.46 : (tree ? 0.36 : 0.3);
			if (r > radius * DEPOSIT_REACH) continue;
			float wob = fbm(cell * 3.0 + vec2(float(n.x) * 3.1, float(n.y) * 1.7), 3);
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


// --- roads (#196): compacted paving that joins its road neighbours ------------

const vec3 ROAD_STONE = vec3(0.56, 0.52, 0.46);
const vec3 ROAD_DUST = vec3(0.50, 0.37, 0.24);  // the earth of the yard trails, so the two run into each other
// Drawn shape, in cells: keep in sync with Roads.cover() in scripts/buildings/road.gd.
const float ROAD_HALF = 0.36;
const float ROAD_FEATHER = 0.06;

// Distance in cells from the middle line of the road in this cell.
float road_distance(vec2 p, int mask) {
	float d = length(p);
	const vec2 arms[4] = {vec2(0.0, -0.5), vec2(0.5, 0.0), vec2(0.0, 0.5), vec2(-0.5, 0.0)};
	const vec2 corners[4] = {vec2(1.0, -1.0), vec2(1.0, 1.0), vec2(-1.0, 1.0), vec2(-1.0, -1.0)};
	for (int i = 0; i < 4; i++) {
		if ((mask & (1 << i)) != 0) {
			float t = clamp(dot(p, arms[i]) / dot(arms[i], arms[i]), 0.0, 1.0);
			d = min(d, length(p - arms[i] * t));
		}
	}
	for (int i = 0; i < 4; i++) {
		int sides = (1 << i) | (1 << ((i + 1) % 4));
		if ((mask & (16 << i)) != 0 && (mask & sides) == sides && p.x * corners[i].x >= 0.0 && p.y * corners[i].y >= 0.0) {
			d = 0.0;
		}
	}
	return d;
}

vec3 road_ground(vec3 col, vec2 cell) {
	ivec2 n = ivec2(floor(cell));
	vec2 texel = texelFetch(road_tex, n, 0).rg;
	if (texel.r < 0.5) return col;
	float d = road_distance(fract(cell) - 0.5, int(round(texel.g * 255.0)));
	// a ragged edge, and an apron of bare earth fading into the grass
	d += (fbm(cell * 5.0, 3) - 0.5) * 0.09;
	float apron = 1.0 - smoothstep(ROAD_HALF, ROAD_HALF + 0.14, d);
	vec3 ground = mix(col, ROAD_DUST, apron * 0.75);
	// uneven slabs with dark seams, rows shifted like brickwork
	vec2 slab = cell * vec2(3.0, 4.0);
	slab.x += 0.5 * mod(floor(slab.y), 2.0);
	vec2 in_slab = abs(fract(slab) - 0.5);
	float seam = smoothstep(0.40, 0.48, max(in_slab.x, in_slab.y));
	vec3 stone = ROAD_STONE * (0.9 + 0.2 * hash(floor(slab))) * (1.0 - 0.22 * seam);
	stone = mix(stone, ROAD_DUST, 0.35 * smoothstep(0.5, 0.8, fbm(cell * 1.7 + 11.0, 3)));
	// a darker kerb along the edge
	stone *= 1.0 - 0.18 * smoothstep(ROAD_HALF - 0.12, ROAD_HALF, d);
	return mix(ground, stone, 1.0 - smoothstep(ROAD_HALF - ROAD_FEATHER, ROAD_HALF + ROAD_FEATHER, d));
}


// Ground height in metres at a point in cell units (texel i holds the height at cell centre i + 0.5).
float surface_height(vec2 cell) {
	return texture(height_tex, cell / map_cells).r;
}

vec3 surface_normal(vec2 cell) {
	float e = 0.5;
	float hx = surface_height(cell + vec2(e, 0.0)) - surface_height(cell - vec2(e, 0.0));
	float hz = surface_height(cell + vec2(0.0, e)) - surface_height(cell - vec2(0.0, e));
	return normalize(vec3(-hx / (2.0 * e * cell_m), 1.0, -hz / (2.0 * e * cell_m)));
}

// Cloud shade. Keep in sync with WorldLight.cloud_mask(): a sum of a few slow waves in world metres
// (no tiling, no screen-space term) that drifts with the game clock. 0 = open sun, 1 = deep shade.
float cloud_mask(vec2 p_m, float t) {
	vec2 w = p_m + vec2(0.35, 0.15) * t;
	vec2 q = w + 9.0 * vec2(sin(w.y * 0.07 + 1.3), sin(w.x * 0.06 + 4.1));
	float s = sin(q.x * 0.061 + q.y * 0.023) + sin(-q.x * 0.029 + q.y * 0.054 + 2.1)
		+ 0.6 * sin(q.x * 0.043 + q.y * 0.047 + 4.4) + 0.5 * sin(q.x * 0.017 - q.y * 0.071 + 0.7);
	return smoothstep(0.35, 1.5, s);
}

void accum_jp(vec2 uv, float weight, inout float sum_g, inout float sum_w) {
	vec4 s = texture(land_tex, uv);
	float s_jp = s.r + s.g;
	if (s_jp > 0.001) {
		float ww = weight * s_jp;
		sum_g += (s.g / s_jp) * ww;
		sum_w += ww;
	}
}

// Feathers the jungle-to-plains weight split with an organic noise warp and soft multi-tap filter,
// keeping shore (lw.a), highlands (lw.b), and total meadow+jungle mass unchanged.
vec4 feather_jungle_edge(vec2 cell, vec2 wuv, vec4 lw) {
	float jp = lw.r + lw.g;
	if (jp < 0.001) {
		return lw;
	}
	float inv_map = 1.0 / map_cells;
	vec2 jp_warp = (vec2(fbm_baked(cell * 0.11 + 19.3, 3), fbm_baked(cell * 0.11 + 57.1, 3)) - 0.5) * 4.6;
	jp_warp += (vec2(fbm_baked(cell * 0.36 + 73.1, 2), fbm_baked(cell * 0.36 + 109.7, 2)) - 0.5) * 1.6;
	vec2 base_uv = wuv + jp_warp * inv_map;
	float sum_g = 0.0;
	float sum_w = 0.0;
	accum_jp(base_uv, 0.20, sum_g, sum_w);
	accum_jp(base_uv + vec2(3.0, 0.0) * inv_map, 0.12, sum_g, sum_w);
	accum_jp(base_uv + vec2(-3.0, 0.0) * inv_map, 0.12, sum_g, sum_w);
	accum_jp(base_uv + vec2(0.0, 3.0) * inv_map, 0.12, sum_g, sum_w);
	accum_jp(base_uv + vec2(0.0, -3.0) * inv_map, 0.12, sum_g, sum_w);
	accum_jp(base_uv + vec2(3.8, 3.8) * inv_map, 0.08, sum_g, sum_w);
	accum_jp(base_uv + vec2(-3.8, 3.8) * inv_map, 0.08, sum_g, sum_w);
	accum_jp(base_uv + vec2(3.8, -3.8) * inv_map, 0.08, sum_g, sum_w);
	accum_jp(base_uv + vec2(-3.8, -3.8) * inv_map, 0.08, sum_g, sum_w);
	float j_raw = (sum_w > 0.001) ? (sum_g / sum_w) : (lw.g / jp);
	if (j_raw <= 0.001 || j_raw >= 0.999) {
		lw.g = jp * j_raw;
		lw.r = jp - lw.g;
		return lw;
	}
	float dapple = (fbm_baked(cell * 0.26 + 29.0, 3) - 0.5) * 0.7 + (fbm_baked(cell * 0.62 + 61.0, 3) - 0.5) * 0.3;
	float edge_band = 4.0 * j_raw * (1.0 - j_raw);
	float j_soft = smoothstep(0.0, 1.0, clamp(j_raw + dapple * 0.52 * edge_band, 0.0, 1.0));
	lw.g = jp * j_soft;
	lw.r = jp - lw.g;
	return lw;
}

void vertex() {
	v_cell = UV * map_cells;
	VERTEX.y = surface_height(v_cell);
}

void fragment() {
	vec2 cell = v_cell;
	NORMAL = normalize((VIEW_MATRIX * vec4(surface_normal(cell), 0.0)).xyz);
	vec2 warp = vec2(fbm(cell * 0.3, 3), fbm(cell * 0.3 + 31.7, 3)) - 0.5;
	vec2 wuv = cell / map_cells + warp * 0.9 / map_cells;

	vec4 lw = texture(land_tex, wuv);
	lw /= max(lw.r + lw.g + lw.b + lw.a, 0.001);
	vec4 wt = texture(water_tex, wuv);
	if (wt.a > 0.0) {  // jungle nearby: elsewhere the feather would leave the weights as they are
		lw = feather_jungle_edge(cell, wuv, lw);
	}
	float grassy = lw.a * 0.2;
	lw.a -= grassy;
	lw.r += grassy;
	float wr = wt.r;
	// sampled outside the branches below, where mipmap derivatives are defined
	vec2 bent = cell + warp * DETAIL_WARP;
	vec4 detail = texture(detail_tex, bent / detail_cells);
	float dapple = texture(detail_tex, DAPPLE_TURN * bent / DAPPLE_CELLS).a;
	vec3 fields = vec3(texture(detail_tex, bent / SUNNY_CELLS).a,
			texture(detail_tex, bent / SHADE_CELLS + 0.37).a,
			texture(detail_tex, bent / OLIVE_CELLS + 0.71).a);
	float meadow_weight = 0.0;

	vec3 ground = vec3(0.0);
	if (wr < 0.56) {
		float wet = smoothstep(0.28, 0.48, wr) * 0.7;
		ground = land_color(cell, lw, wet, fields);
		ground = micro_detail(ground, cell, lw, wet);
		meadow_weight = lw.r * (1.0 - wet);
		ground = meadow_detail(ground, detail, dapple, meadow_weight);
		ground = deposit_ground(ground, cell, sun);
		ground = road_ground(ground, cell);
	}
	vec3 water = vec3(0.0);
	if (wr > 0.44) {
		water = water_color(cell, wt, vec2(0.25, 0.2));
	}
	float foam_band = smoothstep(0.48, 0.55, wr) * (1.0 - smoothstep(0.58, 0.78, wr));
	if (foam_band > 0.0) {  // the shore only: the noise is not worth running on every land pixel
		float pulse = 0.5 + 0.5 * sin(anim_time * 1.1 - wt.g * 30.0 + fbm(cell * 0.7, 3) * 6.0);
		float foam = foam_band * (0.35 + 0.65 * pulse) * smoothstep(0.35, 0.6, fbm(cell * 1.8 + anim_time * 0.1, 3));
		water = mix(water, vec3(0.93, 0.97, 0.95), foam * 0.75);
	}
	float is_water = smoothstep(0.47, 0.53, wr);
	vec3 col = mix(ground, water, is_water);
	vec4 zone = texture(zone_tex, cell / map_cells);
	col = col * (1.0 - zone.a * zone_overlay) + zone.rgb * zone_overlay;
	vec4 reach = texture(range_tex, cell / map_cells);  // over the zones, so it reads on any of them
	col = col * (1.0 - reach.a * range_overlay) + reach.rgb * range_overlay;
	// soft broad cloud shade: dims only the ground colour, never the water glints, and fades out with the day.
	// On meadow grass, clouds cool into a deeper blue-green shade while other biomes keep the neutral dim.
	float shade = cloud_mask(cell * cell_m, cloud_time) * smoothstep(0.0, 0.35, sun);
	vec3 cloud_dim = mix(vec3(1.0 - 0.14 * shade), mix(vec3(1.0), vec3(0.80, 0.86, 0.89), shade), lw.r * (1.0 - is_water));
	col *= cloud_dim;
	// rain: soil and grass darken a little, puddles gather in the noise hollows (none on sand or water)
	float soaked = wetness * (1.0 - is_water) * (1.0 - lw.a);
	float puddle = 0.0;
	if (soaked > 0.0) {
		puddle = soaked * smoothstep(PUDDLE_EDGE_LOW, PUDDLE_EDGE_HIGH, fbm_baked(cell * PUDDLE_SCALE + 57.0, 3));  // 57: its own noise patch
	}
	col *= 1.0 - SOAKED_DARKEN * soaked;
	col = mix(col, col * PUDDLE_TINT, puddle);
	col *= season_tint;
	// the palette was authored as display colours; Godot 3D wants linear albedo
	// beaches sit at 0.88 as a display colour, which blows out under a real sun: pull sand down
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2)) * (1.0 - 0.5 * lw.a * (1.0 - is_water)) * mix(lift, 1.2, is_water);
	float turf_roughness = 0.95 - (detail.r - 0.5) * BLADE_ROUGHNESS * meadow_weight;
	ROUGHNESS = mix(mix(turf_roughness, 0.12, is_water), PUDDLE_ROUGHNESS, puddle);
	SPECULAR = mix(mix(0.2, 0.6, is_water), PUDDLE_SPECULAR, puddle);
}
