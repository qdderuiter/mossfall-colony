class_name StatusLamps
extends Node3D
## Draws one batched billboard status lamp above each nearby machine using a single
## MultiMeshInstance3D (+1 draw call total, zero per-frame node allocations).
## Colour and shape both differ per Building.State so states remain readable at zoom 1.25.
## A second batch (+1 draw call) badges every RUNNING machine with the item it is making (#517) and every
## labelled crate or silo with its label item (#611). Its atlas is also where the HUD gets item icons.
## A stopped machine or drill, a drone hub with nowhere to deliver, a home with hungry residents and a burner without fuel has a warning sign where its lamp would be (#1147): the lamp's instance, drawn with the
## item it waits for, or the bolt. A MachineTag shows the sign of the one a player faces.
## The bottleneck view (#917) puts the signs over every stopped machine and drill, and every building with a
## `bottleneck_sign`, however far. A full output gets a crate in the corner instead of the triangle.

const MAX_RADIUS_CELLS := 18.0
const MAX_RADIUS_PX := MAX_RADIUS_CELLS * float(World.TILE)
const MAX_RADIUS_SQ := MAX_RADIUS_PX * MAX_RADIUS_PX
const STORAGE_MAX_RADIUS_CELLS := 32.0  # covers screen corners at far camera zoom (0.8)
const STORAGE_MAX_RADIUS_PX := STORAGE_MAX_RADIUS_CELLS * float(World.TILE)
const STORAGE_MAX_RADIUS_SQ := STORAGE_MAX_RADIUS_PX * STORAGE_MAX_RADIUS_PX
const REFRESH_INTERVAL := 0.25  # game seconds (updates well within 1 game second)
const LAMP_HEIGHT_M := 2.75
const LAMP_SIZE_M := 0.72
const STORAGE_FULL_MAX_SCALE := 1.45  # keeps coral full lamp legible when zoomed far out
const STORAGE_NEARLY_FULL_MAX_SCALE := 1.30
const INITIAL_POOL := 64
const STATE_COUNT := 7
const ATLAS_TILE_PX := 64
const ICON_SIZE_M := 0.86  # a touch larger than the lamp: glyphs need the room to read at zoom 1.25
const SIGN_SIZE_M := 1.2  # the warning sign of a stopped machine, as large as the one on a MachineTag
const SIGN_FLAG := 2.0  # INSTANCE_CUSTOM.a of a lamp instance that is drawn as a warning sign
const FULL_FLAG := 3.0  # the same, for a sign with the full-output crate in its corner
const ICON_GAP_M := 0.08  # clear space between the badge and whatever is below it (lamp or machine roof)
const ICON_COLUMNS := 8
const ICON_OUTLINE := 0.07  # dark rim round a glyph, in tile units (tile edge to edge is 2.0)
const ICON_AA := 0.05
const ICON_FILL_MARGIN := 1.05  # pixels farther than this from the tile centre are never part of a glyph
const ART_PAD_PX := 4  # empty border of a deposit or tree picture in its tile, so the rim has room
const ALL_THREADS := -1  # WorkerThreadPool's word for "as many threads as it has"
const AHEAD_THREADS := 3  # threads that paint the tiles ahead of time: few, so the menu on screen keeps its frames
## Finished mineral icon tiles rendered from the deposit models by tests/deposit_icons.tscn (#830).
const DEPOSIT_ICON_SHEET_PATH := "res://assets/resources/deposit_icons.png"
## The same for the crops and their seeds, rendered from assets/models/crops/, one tile each in CROP_SHEET order.
const CROP_ICON_SHEET_PATH := "res://assets/resources/crop_icons.png"
const CROP_SHEET: Array[String] = ["moss_berry", "sun_bean", "glow_root", "moss_berry_seed", "sun_bean_seed", "glow_root_seed"]
const SPARKLE := "sparkle"  # the atlas tile a machine waiting for a tap shows instead of its output (#878)
const ENVELOPE := "envelope"  # the atlas tile the mailbox floats for unread mail (#969)
const NO_ROOM := "no_room"  # the crate on a drone hub's warning sign: its drones have nowhere to deliver (#1123)
const TREE_CROP := Rect2i(64, 300, 320, 300)  # the trunk and lower crown of a tree sheet cell

const STATE_COLORS := {
	Building.State.RUNNING: Color(0.28, 0.88, 0.86),  # cyan-teal progress ring (#497)
	Building.State.NO_INPUT: Color(0.96, 0.72, 0.24),  # amber diamond/arrow
	Building.State.OUTPUT_FULL: Color(0.22, 0.64, 0.98),  # crisp blue crate-check (#368 contract)
	Building.State.NO_POWER: Color(0.98, 0.38, 0.36),  # coral-red slashed bolt
	Building.State.IDLE: Color(0.56, 0.65, 0.72),  # muted slate dash
	Building.State.STORAGE_NEARLY_FULL: Color(0.98, 0.78, 0.28),  # soft amber warning triangle (#612)
	Building.State.STORAGE_FULL: Color(0.98, 0.36, 0.28),  # bold coral exclamation mark (#612)
}

const STATE_SHAPES := {
	Building.State.RUNNING: "progress_ring",
	Building.State.NO_INPUT: "diamond",
	Building.State.OUTPUT_FULL: "crate",
	Building.State.NO_POWER: "bolt_slash",
	Building.State.IDLE: "dash",
	Building.State.STORAGE_NEARLY_FULL: "warn_triangle",
	Building.State.STORAGE_FULL: "full_mark",
}

const STATE_TILES := {
	Building.State.RUNNING: 0,
	Building.State.NO_INPUT: 1,
	Building.State.OUTPUT_FULL: 2,
	Building.State.NO_POWER: 3,
	Building.State.IDLE: 4,
	Building.State.STORAGE_NEARLY_FULL: 5,
	Building.State.STORAGE_FULL: 6,
}

const RIM_COLOR := Color(0.08, 0.12, 0.16, 0.94)
const LAMP_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D atlas_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float tile_count = 7.0;
uniform sampler2D icon_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 icon_grid = vec2(8.0, 3.0);
uniform vec2 bolt[6];  // PanelGlyph's shapes, on its 24 px grid
uniform vec2 triangle[3];
uniform vec4 ink : source_color;
uniform vec4 bolt_color : source_color;
uniform vec4 sun : source_color;
uniform vec4 on_sun : source_color;
uniform vec4 full_color : source_color;
varying float v_sign;
varying float v_full;
varying float v_tile;
varying float v_progress;
varying float v_overdrive;

void vertex() {
	v_tile = floor(INSTANCE_CUSTOM.r + 0.5);
	v_progress = clamp(INSTANCE_CUSTOM.g, 0.0, 1.0);
	v_overdrive = INSTANCE_CUSTOM.b;
	v_sign = step(1.5, INSTANCE_CUSTOM.a);
	v_full = step(2.5, INSTANCE_CUSTOM.a);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
		MODEL_MATRIX[3]
	);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	return distance(p, a + ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// Signed distance to a polygon, negative inside.
float bolt_distance(vec2 p) {
	float d = 1e9;
	float inside = 1.0;
	for (int i = 0; i < 6; i++) {
		vec2 a = bolt[i];
		vec2 b = bolt[(i + 5) % 6];
		d = min(d, segment_distance(p, a, b));
		if ((a.y > p.y) != (b.y > p.y) && p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)) {
			inside = -inside;
		}
	}
	return d * inside;
}

float triangle_distance(vec2 p) {
	float d = 1e9;
	float inside = 1.0;
	for (int i = 0; i < 3; i++) {
		vec2 a = triangle[i];
		vec2 b = triangle[(i + 2) % 3];
		d = min(d, segment_distance(p, a, b));
		if ((a.y > p.y) != (b.y > p.y) && p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)) {
			inside = -inside;
		}
	}
	return d * inside;
}

// `colour` over `under`, both with straight alpha.
vec4 over(vec4 under, vec3 colour, float cover) {
	float alpha = cover + under.a * (1.0 - cover);
	return vec4(mix(under.rgb * under.a, colour, cover) / max(alpha, 0.001), alpha);
}

// MachineTag's sign: the item or the bolt over the whole square, the warning triangle (or the full-output crate) in its
// lower right corner.
vec4 sign_pixel(vec2 uv) {
	vec4 col = vec4(0.0);
	if (v_tile < -0.5) {
		float d = bolt_distance(uv * 24.0);
		float aa = fwidth(uv.x) * 24.0;
		col = over(col, ink.rgb, 1.0 - smoothstep(1.9 - aa, 1.9 + aa, d));
		col = over(col, bolt_color.rgb, 1.0 - smoothstep(-aa, aa, d));
	} else {
		vec2 cell = vec2(mod(v_tile, icon_grid.x), floor(v_tile / icon_grid.x));
		col = texture(icon_tex, (cell + clamp(uv, vec2(0.015), vec2(0.985))) / icon_grid);
	}
	float side = 26.0 / 60.0;  // of the square: MachineTag.SIGN over SIGN_ICON
	vec2 q = (uv - vec2(1.0 - side)) / side * 24.0;
	float aa = fwidth(q.x);
	if (v_full > 0.5) {  // PanelGlyph's FULL: a crate with its lid down
		float box = length(max(abs(q - vec2(12.0, 13.0)) - vec2(6.0), vec2(0.0))) - 2.5;
		col = over(col, ink.rgb, 1.0 - smoothstep(1.9 - aa, 1.9 + aa, box));
		col = over(col, full_color.rgb, 1.0 - smoothstep(-aa, aa, box));
		float lid = segment_distance(q, vec2(6.5, 10.0), vec2(17.5, 10.0)) - 1.3;
		return over(col, bolt_color.rgb, 1.0 - smoothstep(-aa, aa, lid));
	}
	float d = triangle_distance(q);
	col = over(col, on_sun.rgb, 1.0 - smoothstep(1.9 - aa, 1.9 + aa, d));
	col = over(col, sun.rgb, 1.0 - smoothstep(-aa, aa, d));
	float mark = min(segment_distance(q, vec2(12.0, 9.0), vec2(12.0, 14.5)) - 1.2, distance(q, vec2(12.0, 17.8)) - 1.4);
	return over(col, on_sun.rgb, 1.0 - smoothstep(-aa, aa, mark));
}

void fragment() {
	if (v_sign > 0.5) {
		vec4 drawn = sign_pixel(UV);
		if (drawn.a < 0.03) {
			discard;
		}
		ALBEDO = drawn.rgb;
		ALPHA = drawn.a;
	} else {
		vec2 p = UV * 2.0 - vec2(1.0);
		float r = length(p);
		float aa = 0.045;

		// Outer soft halo pulse for OUTPUT_FULL (tile 2) and STORAGE_FULL (tile 6)
		vec4 out_col = vec4(0.0);
		if (abs(v_tile - 2.0) < 0.25) {
			float pulse = 0.5 + 0.5 * sin(TIME * 3.2);
			float halo = smoothstep(1.0, 0.72, r) * (0.28 + 0.20 * pulse);
			out_col = vec4(0.22, 0.64, 0.98, halo);
		} else if (abs(v_tile - 6.0) < 0.25) {
			float pulse = 0.5 + 0.5 * sin(TIME * 3.8);
			float halo = smoothstep(1.0, 0.68, r) * (0.36 + 0.24 * pulse);
			out_col = vec4(0.98, 0.36, 0.28, halo);
		}
		// Flame-orange rays that turn round the disc of an overdriven machine (#879)
		if (v_overdrive > 0.5) {
			float rays = smoothstep(-0.2, 0.5, sin(atan(p.y, p.x) * 8.0 + TIME * 5.0));
			out_col = vec4(1.0, 0.52, 0.12, smoothstep(1.0, 0.9, r) * rays);
		}

		// Dark-slate circular glass badge disc + hairline border (#497)
		float disc_a = smoothstep(0.86, 0.86 - aa, r);
		vec3 disc_rgb = vec3(0.08, 0.12, 0.16);
		float border_a = smoothstep(0.055, 0.02, abs(r - 0.82)) * 0.65;
		vec3 border_col = vec3(0.45, 0.62, 0.70);
		if (abs(v_tile - 5.0) < 0.25) {
			border_col = vec3(0.98, 0.78, 0.28);
			border_a = smoothstep(0.075, 0.025, abs(r - 0.81)) * 0.85;
		} else if (abs(v_tile - 6.0) < 0.25) {
			border_col = vec3(0.98, 0.36, 0.28);
			border_a = smoothstep(0.085, 0.025, abs(r - 0.81)) * 0.95;
		}
		if (v_overdrive > 0.5) {
			border_col = vec3(1.0, 0.52, 0.12);
			border_a = smoothstep(0.085, 0.025, abs(r - 0.81)) * 0.95;
		}
		disc_rgb = mix(disc_rgb, border_col, border_a);
		if (disc_a > 0.001) {
			out_col.rgb = mix(out_col.rgb, disc_rgb, disc_a);
			out_col.a = max(out_col.a, disc_a * 0.92);
		}

		// Radial progress ring for RUNNING (tile 0), clockwise from 12 o'clock
		if (abs(v_tile - 0.0) < 0.25) {
			float ring_band = smoothstep(0.095, 0.055, abs(r - 0.68));
			if (ring_band > 0.001) {
				float angle = atan(p.x, -p.y); // 0 at top, clockwise positive
				float frac = angle < 0.0 ? (angle + 6.2831853) / 6.2831853 : angle / 6.2831853;
				float filled = step(frac, max(v_progress, 0.02));
				vec3 track = vec3(0.16, 0.26, 0.30);
				vec3 arc_col = v_overdrive > 0.5 ? vec3(1.0, 0.62, 0.20) : vec3(0.28, 0.88, 0.86);
				vec3 ring_rgb = mix(track, arc_col, filled);
				out_col.rgb = mix(out_col.rgb, ring_rgb, ring_band);
				out_col.a = max(out_col.a, ring_band * 0.96);
			}
		}

		// Atlas glyph centered inside the disc
		vec2 guv = clamp((p / 0.68) * 0.5 + vec2(0.5), vec2(0.0), vec2(1.0));
		float safe_u = clamp(guv.x, 0.015, 0.985);
		float u = (safe_u + v_tile) / tile_count;
		vec4 tex = texture(atlas_tex, vec2(u, guv.y));
		if (tex.a > 0.02 && r < 0.62) {
			out_col.rgb = mix(out_col.rgb, tex.rgb, tex.a);
			out_col.a = max(out_col.a, tex.a);
		}

		if (out_col.a < 0.03) {
			discard;
		}
		ALBEDO = out_col.rgb;
		ALPHA = out_col.a;
	}
}
"""

## Output badge: the lamp's dark-slate disc and hairline rim around one atlas glyph, centred above the
## machine and its lamp. The billboard basis matches LAMP_SHADER's vertex(); keep the two in step.
const ICON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D atlas_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 3.0);
varying float v_tile;

void vertex() {
	v_tile = floor(INSTANCE_CUSTOM.b + 0.5);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	float aa = 0.045;

	float disc_a = smoothstep(0.86, 0.86 - aa, r);
	vec3 disc_rgb = vec3(0.08, 0.12, 0.16);
	float border_a = smoothstep(0.055, 0.02, abs(r - 0.82)) * 0.65;
	disc_rgb = mix(disc_rgb, vec3(0.45, 0.62, 0.70), border_a);
	vec4 out_col = vec4(disc_rgb, disc_a * 0.92);

	vec2 guv = clamp((p / 0.78) * 0.5 + vec2(0.5), vec2(0.0), vec2(1.0));
	float col = mod(v_tile, grid.x);
	float row = floor(v_tile / grid.x);
	vec2 uv = vec2((col + clamp(guv.x, 0.015, 0.985)) / grid.x, (row + clamp(guv.y, 0.015, 0.985)) / grid.y);
	vec4 tex = texture(atlas_tex, uv);
	if (tex.a > 0.02 && r < 0.72) {
		out_col.rgb = mix(out_col.rgb, tex.rgb, tex.a);
		out_col.a = max(out_col.a, tex.a);
	}

	if (out_col.a < 0.03) {
		discard;
	}
	ALBEDO = out_col.rgb;
	ALPHA = out_col.a;
}
"""

var world: World
var terrain: TerrainView
var camera: CameraRig
## The bottleneck view, on this screen only and never saved (#917).
var bottlenecks := false:
	set(value):
		bottlenecks = value
		refresh()

var _mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _icon_mmi: MultiMeshInstance3D
var _icon_mm: MultiMesh
var _last_icons := {}  # building instance_id -> atlas tile of the badge it shows
var _last_lamp_pos := {}  # machine instance_id -> world position of its lamp centre
var _last_icon_pos := {}  # machine instance_id -> world position of that badge's centre
var _refresh_age := REFRESH_INTERVAL
var _lamps_shown := true  # the machine lamps setting at the last refresh
var _last_signs := {}  # building instance_id -> atlas tile on its warning sign, -1 for the bolt
var _last_full := {}  # building instance_id -> true while its sign has the full-output crate
var _last_states := {}  # machine instance_id -> Building.State
var _last_progress := {}  # machine instance_id -> float (0..1)
var _focus_fallback := Vector2.ZERO
var _tagged: Array[Building] = []  # their MachineTag shows their sign

static var _icon_tiles := {}  # item id -> atlas tile, built on first use from Items.ITEMS
static var _model_bounds := {}  # "id/rot" -> AABB (m) of the building model as drawn, relative to its footprint centre
static var _icon_atlas: Image  # drawn once per run: the glyphs never change
static var _tiles_ahead := {}  # {tiles, group} of `paint_icons_ahead`, until `icon_atlas_image` takes them
static var _atlas_texture: ImageTexture  # the one texture behind world badges and HUD item icons
static var _item_icons := {}  # item id -> its AtlasTexture on _atlas_texture


func setup(p_world: World, p_terrain: TerrainView, p_camera: CameraRig = null) -> void:
	world = p_world
	terrain = p_terrain
	camera = p_camera
	if _mmi == null:
		_build_multimesh()
	_refresh_age = REFRESH_INTERVAL
	refresh()


## The buildings with a MachineTag up, whose sign it shows. A change is drawn at once, so there are never two signs.
func leave_to_tags(buildings: Array[Building]) -> void:
	if buildings != _tagged:
		_tagged = buildings
		refresh()


func visible_lamp_count() -> int:
	return _mm.visible_instance_count if _mm != null else 0


func visible_icon_count() -> int:
	return _icon_mm.visible_instance_count if _icon_mm != null else 0


## The on-screen square of every drawn lamp, so HUD tags can be laid out around them.
func screen_rects(cam: Camera3D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _mmi == null or not _mmi.visible:
		return out
	for i in _mm.visible_instance_count:
		var xf := _mm.get_instance_transform(i)
		var centre := xf.origin
		if cam.is_position_behind(centre):
			continue
		var on_screen := cam.unproject_position(centre)
		# the billboard faces the camera, so its half width along the camera's right axis is its screen radius
		var scale_f := xf.basis.x.length()
		var half := on_screen.distance_to(cam.unproject_position(centre + cam.global_basis.x * LAMP_SIZE_M * 0.5 * scale_f))
		out.append(Rect2(on_screen, Vector2.ZERO).grow(half))
	return out


## The on-screen square of every drawn output badge, so HUD tags keep clear of them (#495).
func output_icon_rects(cam: Camera3D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _icon_mmi == null or not _icon_mmi.visible:
		return out
	for i in _icon_mm.visible_instance_count:
		var centre := _icon_mm.get_instance_transform(i).origin
		if cam.is_position_behind(centre):
			continue
		var on_screen := cam.unproject_position(centre)
		var half := on_screen.distance_to(cam.unproject_position(centre + cam.global_basis.x * ICON_SIZE_M * 0.5))
		out.append(Rect2(on_screen, Vector2.ZERO).grow(half))
	return out


func lamp_state_for(b: Building) -> int:
	if b == null:
		return -1
	return int(_last_states.get(b.get_instance_id(), -1))


## Last uploaded recipe progress (0..1) for `b`, or -1.0 when not visible (#497).
func lamp_progress_for(b: Building) -> float:
	if b == null:
		return -1.0
	return float(_last_progress.get(b.get_instance_id(), -1.0))


func batch_node() -> MultiMeshInstance3D:
	return _mmi


func icon_batch_node() -> MultiMeshInstance3D:
	return _icon_mmi


## World position of the lamp centre drawn for `b`, or Vector3.INF when it has none.
func lamp_position_for(b: Building) -> Vector3:
	if b == null:
		return Vector3.INF
	return _last_lamp_pos.get(b.get_instance_id(), Vector3.INF)


## Atlas tile of the item on the warning sign drawn for `b`, -1 for its bolt, or -2 when the batch draws no sign for it.
func sign_tile_for(b: Building) -> int:
	if b == null:
		return -2
	return int(_last_signs.get(b.get_instance_id(), -2))


## Does the sign drawn for `b` have the full-output crate?
func full_mark_for(b: Building) -> bool:
	return b != null and _last_full.has(b.get_instance_id())


## Is `b`, whose sign shows `warning`, stopped by its own full output?
static func output_blocked(b: Building, warning: String) -> bool:
	if b is Drill or b is VeinExtractor or b is ShorePump:
		return warning != "" and warning != Building.BOLT_SIGN
	return b is Machine and b.status_state() == Building.State.OUTPUT_FULL


## World position of the badge centre `b` shows, or Vector3.INF when it shows none.
func icon_position_for(b: Building) -> Vector3:
	if b == null:
		return Vector3.INF
	return _last_icon_pos.get(b.get_instance_id(), Vector3.INF)


## Atlas tile of the badge `b` shows, or -1 when it shows none (a machine that is not RUNNING or has lamps
## off, a storage without a label, or out of range).
func icon_tile_for(b: Building) -> int:
	if b == null:
		return -1
	return int(_last_icons.get(b.get_instance_id(), -1))


func _process(delta: float) -> void:
	if world == null or _mm == null:
		return
	_refresh_age += GameClock.scaled(delta)
	if _refresh_age >= REFRESH_INTERVAL or GameSettings.machine_lamps != _lamps_shown:  # the toggle shows at once
		_refresh_age = 0.0
		refresh()


## Rebuilds the MultiMesh instance buffer in place (no Node allocations).
func refresh() -> void:
	if world == null or _mm == null:
		return
	var lamps_on := GameSettings.machine_lamps  # crate labels are the player's own, so they stay when off
	_lamps_shown = lamps_on
	var focus := _focus_px()
	var count := 0
	var icon_count := 0
	_last_signs.clear()
	_last_full.clear()
	_last_states.clear()
	_last_progress.clear()
	_last_icons.clear()
	_last_icon_pos.clear()
	_last_lamp_pos.clear()

	for b: Building in world.buildings.values():
		if not is_instance_valid(b):
			continue
		if b is Machine:
			var near := lamps_on and b.global_position.distance_squared_to(focus) <= MAX_RADIUS_SQ
			if not near and not bottlenecks:
				continue
			var m := b as Machine
			var warning := m.warning_sign()
			if warning != "":
				count = _add_sign(count, m, warning)
				continue
			if not near:
				continue
			if count >= _mm.instance_count:
				_grow_pool(_mm, _mm.instance_count * 2)
			var state := m.status_state()
			var prog := m.progress_ratio() if state == Building.State.RUNNING else 0.0
			_last_states[m.get_instance_id()] = state
			_last_progress[m.get_instance_id()] = prog
			var h := terrain.height_at_px(m.global_position) if terrain != null else 0.0
			var row := badge_row(m.id, m.rot)
			var pos3 := Space.to_3d(m.global_position, h + float(row.height)) + Vector3.RIGHT * float(row.lamp_dx)
			_mm.set_instance_transform(count, Transform3D(Basis.IDENTITY, pos3))
			_last_lamp_pos[m.get_instance_id()] = pos3
			_mm.set_instance_custom_data(count, Color(float(state_tile(state)), prog, float(m.overdrive), 1.0))
			_mm.set_instance_color(count, state_color(state))
			count += 1
			var tile := icon_tile(SPARKLE if m.sparkle_left > 0.0 else output_item(m.recipe)) if state == Building.State.RUNNING else -1
			if tile >= 0:
				var icon_pos := Space.to_3d(m.global_position, h + float(row.height)) + Vector3.RIGHT * float(row.badge_dx)
				_add_badge(icon_count, m, tile, icon_pos)
				icon_count += 1
		elif b is Drill:
			if not bottlenecks and (not lamps_on or b.global_position.distance_squared_to(focus) > MAX_RADIUS_SQ):
				continue
			var warning := (b as Drill).warning_sign()
			if warning != "":
				count = _add_sign(count, b, warning)
		elif bottlenecks and b.has_method("bottleneck_sign"):
			var warning: String = b.call("bottleneck_sign")
			if warning != "":
				count = _add_sign(count, b, warning)
		elif b is DroneHub:
			if not lamps_on or b.global_position.distance_squared_to(focus) > MAX_RADIUS_SQ:
				continue
			var warning := (b as DroneHub).warning_sign()
			if warning != "":
				count = _add_sign(count, b, warning)
		elif b is Habitat:
			if not lamps_on or b.global_position.distance_squared_to(focus) > MAX_RADIUS_SQ:
				continue
			var warning := (b as Habitat).warning_sign()
			if warning != "":
				count = _add_sign(count, b, warning)
		elif b is BurnerGen:
			if not lamps_on or b.global_position.distance_squared_to(focus) > MAX_RADIUS_SQ:
				continue
			var warning := (b as BurnerGen).warning_sign()
			if warning != "":
				count = _add_sign(count, b, warning)
		elif b.is_storage():
			if b.global_position.distance_squared_to(focus) > STORAGE_MAX_RADIUS_SQ:
				continue
			var s_state := b.status_state()
			var warns := lamps_on and (s_state == Building.State.STORAGE_FULL or s_state == Building.State.STORAGE_NEARLY_FULL)
			var label_tile := icon_tile(str(b.call("shown_label"))) if b.has_method("shown_label") else -1
			if not warns and label_tile < 0:
				continue
			var h := terrain.height_at_px(b.global_position) if terrain != null else 0.0
			var box := model_bounds(b.id, b.rot)
			var middle := box.position.x + box.size.x * 0.5
			var roof := box.end.y  # what the lamp has to clear
			if label_tile >= 0:
				var label_h := roof + ICON_GAP_M + ICON_SIZE_M * 0.5
				_add_badge(icon_count, b, label_tile, Space.to_3d(b.global_position, h + label_h) + Vector3.RIGHT * middle)
				icon_count += 1
				roof = label_h + ICON_SIZE_M * 0.5
			if not warns:
				continue
			if count >= _mm.instance_count:
				_grow_pool(_mm, _mm.instance_count * 2)
			_last_states[b.get_instance_id()] = s_state
			_last_progress[b.get_instance_id()] = 0.0
			var scale_f := _storage_lamp_scale(s_state)
			var lamp_h := maxf(LAMP_HEIGHT_M, roof + ICON_GAP_M + LAMP_SIZE_M * 0.5 * scale_f)
			var pos3 := Space.to_3d(b.global_position, h + lamp_h) + Vector3.RIGHT * middle
			_mm.set_instance_transform(count, Transform3D(Basis.from_scale(Vector3.ONE * scale_f), pos3))
			_last_lamp_pos[b.get_instance_id()] = pos3
			_mm.set_instance_custom_data(count, Color(float(state_tile(s_state)), 0.0, 0.0, 1.0))
			_mm.set_instance_color(count, state_color(s_state))
			count += 1

	_mm.visible_instance_count = count
	_mmi.visible = count > 0
	_icon_mm.visible_instance_count = icon_count
	_icon_mmi.visible = icon_count > 0


## Records the warning sign of `b` and writes it as lamp number `index`, unless its MachineTag shows it. Returns the
## next free lamp number.
func _add_sign(index: int, b: Building, warning: String) -> int:
	var id := b.get_instance_id()
	var stopped := Building.State.OUTPUT_FULL  # a drill, extractor, pump and hub stop for want of room
	if b is Machine:
		stopped = b.status_state()
	elif b is BurnerGen or b is SignalSpire:
		stopped = Building.State.NO_INPUT
	_last_states[id] = Building.State.NO_POWER if warning == Building.BOLT_SIGN else stopped
	_last_progress[id] = 0.0
	if b in _tagged:
		return index
	if index >= _mm.instance_count:
		_grow_pool(_mm, _mm.instance_count * 2)
	var h := terrain.height_at_px(b.global_position) if terrain != null else 0.0
	var at := Space.to_3d(b.global_position, h + sign_base(b.id, b.rot) + SIGN_SIZE_M * 0.5)
	var tile := -1 if warning == Building.BOLT_SIGN else icon_tile(warning)
	_mm.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * (SIGN_SIZE_M / LAMP_SIZE_M)), at))
	var full := bottlenecks and output_blocked(b, warning)
	if full:
		_last_full[id] = true
	_mm.set_instance_custom_data(index, Color(float(tile), 0.0, 0.0, FULL_FLAG if full else SIGN_FLAG))
	_mm.set_instance_color(index, state_color(_last_states[id]))
	_last_signs[id] = tile
	_last_lamp_pos[id] = at
	return index + 1


## Writes badge number `index` of the icon batch: atlas `tile` at `at`, shown by `b`.
func _add_badge(index: int, b: Building, tile: int, at: Vector3) -> void:
	if index >= _icon_mm.instance_count:
		_grow_pool(_icon_mm, _icon_mm.instance_count * 2)
	_icon_mm.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
	_icon_mm.set_instance_custom_data(index, Color(0.0, 0.0, float(tile), 1.0))
	_last_icons[b.get_instance_id()] = tile
	_last_icon_pos[b.get_instance_id()] = at


func _storage_lamp_scale(state: Building.State) -> float:
	if camera == null or not is_instance_valid(camera):
		return 1.0
	var max_s := STORAGE_FULL_MAX_SCALE if state == Building.State.STORAGE_FULL else STORAGE_NEARLY_FULL_MAX_SCALE
	return clampf(1.25 / maxf(camera.zoom, 0.5), 1.0, max_s)


func _focus_px() -> Vector2:
	if camera != null and is_instance_valid(camera):
		return camera.focus_px()
	var players := get_tree().get_nodes_in_group("players") if is_inside_tree() else []
	if not players.is_empty() and is_instance_valid(players[0]):
		return (players[0] as Node2D).global_position
	return _focus_fallback


func _grow_pool(mm: MultiMesh, new_size: int) -> void:
	var old_count := mm.instance_count
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	var colors: Array[Color] = []
	transforms.resize(old_count)
	customs.resize(old_count)
	colors.resize(old_count)
	for i in old_count:
		transforms[i] = mm.get_instance_transform(i)
		customs[i] = mm.get_instance_custom_data(i)
		colors[i] = mm.get_instance_color(i)
	mm.instance_count = new_size
	for i in old_count:
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
		mm.set_instance_color(i, colors[i])


func _build_multimesh() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(LAMP_SIZE_M, LAMP_SIZE_M)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = INITIAL_POOL
	_mm.visible_instance_count = 0

	var shader := Shader.new()
	shader.code = LAMP_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas_tex", ImageTexture.create_from_image(build_atlas_image()))
	mat.set_shader_parameter("tile_count", float(STATE_COUNT))
	mat.set_shader_parameter("icon_tex", atlas_texture())
	mat.set_shader_parameter("icon_grid", Vector2(ICON_COLUMNS, icon_rows()))
	mat.set_shader_parameter("bolt", PanelGlyph.BOLT)
	mat.set_shader_parameter("triangle", PanelGlyph.TRIANGLE)
	mat.set_shader_parameter("ink", RIM_COLOR)
	mat.set_shader_parameter("bolt_color", MenuTheme.TEXT)
	mat.set_shader_parameter("sun", MenuTheme.SUN)
	mat.set_shader_parameter("on_sun", MenuTheme.ON_SUN)
	mat.set_shader_parameter("full_color", STATE_COLORS[Building.State.OUTPUT_FULL])

	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "StatusLampBatch"
	_mmi.multimesh = _mm
	_mmi.material_override = mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-512.0, -64.0, -512.0), Vector3(1024.0, 192.0, 1024.0))
	_mmi.visible = false
	add_child(_mmi)
	_build_icon_multimesh()


func _build_icon_multimesh() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(ICON_SIZE_M, ICON_SIZE_M)

	_icon_mm = MultiMesh.new()
	_icon_mm.transform_format = MultiMesh.TRANSFORM_3D
	_icon_mm.use_colors = true  # unused by the shader, but _grow_pool copies every buffer
	_icon_mm.use_custom_data = true
	_icon_mm.mesh = quad
	_icon_mm.instance_count = INITIAL_POOL
	_icon_mm.visible_instance_count = 0

	var shader := Shader.new()
	shader.code = ICON_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas_tex", atlas_texture())
	mat.set_shader_parameter("grid", Vector2(ICON_COLUMNS, icon_rows()))

	_icon_mmi = MultiMeshInstance3D.new()
	_icon_mmi.name = "OutputIconBatch"
	_icon_mmi.multimesh = _icon_mm
	_icon_mmi.material_override = mat
	_icon_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_icon_mmi.custom_aabb = _mmi.custom_aabb
	_icon_mmi.visible = false
	add_child(_icon_mmi)


static func state_color(state: Building.State) -> Color:
	return STATE_COLORS.get(state, STATE_COLORS[Building.State.IDLE])


static func state_shape(state: Building.State) -> String:
	return STATE_SHAPES.get(state, "dash")


static func state_tile(state: Building.State) -> int:
	return int(STATE_TILES.get(state, 4))


## Builds the 7-tile RGBA8 sprite atlas (448x64) with one distinct shape per Building.State:
## 0 RUNNING (filled dot), 1 NO_INPUT (hollow diamond), 2 OUTPUT_FULL (blue square),
## 3 NO_POWER (slashed bolt), 4 IDLE (horizontal dash),
## 5 STORAGE_NEARLY_FULL (amber warning triangle), 6 STORAGE_FULL (coral exclamation mark).
static func build_atlas_image() -> Image:
	var w := ATLAS_TILE_PX * STATE_COUNT
	var h := ATLAS_TILE_PX
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var states := [
		Building.State.RUNNING,
		Building.State.NO_INPUT,
		Building.State.OUTPUT_FULL,
		Building.State.NO_POWER,
		Building.State.IDLE,
		Building.State.STORAGE_NEARLY_FULL,
		Building.State.STORAGE_FULL,
	]
	for idx in states.size():
		var st: Building.State = states[idx]
		var col: Color = state_color(st)
		var ox := idx * ATLAS_TILE_PX
		for y in h:
			for x in ATLAS_TILE_PX:
				var p := (Vector2(x + 0.5, y + 0.5) / float(ATLAS_TILE_PX)) * 2.0 - Vector2.ONE
				var px_col := _sample_shape(st, p, col)
				if px_col.a > 0.0:
					img.set_pixel(ox + x, y, px_col)
	return img


static func _sample_shape(state: Building.State, p: Vector2, fill: Color) -> Color:
	var aa := 0.06
	var rim := 0.11
	var d := _shape_sdf(state, p)
	var outer_a := clampf((rim - d) / aa, 0.0, 1.0)
	if outer_a <= 0.0:
		return Color(0, 0, 0, 0)
	var fill_a := clampf((-d) / aa, 0.0, 1.0)
	var rgb := RIM_COLOR.lerp(fill, fill_a)
	return Color(rgb.r, rgb.g, rgb.b, outer_a)


static func _shape_sdf(state: Building.State, p: Vector2) -> float:
	match state:
		Building.State.RUNNING:
			# Crisp gear/flame core dot (outer radial progress ring is drawn in the shader)
			return p.length() - 0.36
		Building.State.NO_INPUT:
			# Amber hollow diamond silhouette
			return absf((absf(p.x) + absf(p.y)) - 0.52) - 0.12
		Building.State.OUTPUT_FULL:
			# Blue rounded crate silhouette
			var q := Vector2(absf(p.x), absf(p.y)) - Vector2(0.40, 0.40)
			return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 0.09
		Building.State.NO_POWER:
			# Coral-red slashed bolt silhouette (vertical bar + diagonal slash)
			var bolt := _box_sdf(p, Vector2(0.14, 0.46))
			var sp := Vector2(p.x * 0.7071 + p.y * 0.7071, -p.x * 0.7071 + p.y * 0.7071)
			var slash := _box_sdf(sp, Vector2(0.54, 0.08))
			return minf(bolt, slash)
		Building.State.STORAGE_NEARLY_FULL:
			# Soft amber upright warning triangle (distinct from NO_INPUT diamond and OUTPUT_FULL square)
			# _tri_sdf points towards +y, and image rows grow downwards, so y is flipped to point the tip up.
			return _tri_sdf(Vector2(p.x, 0.14 - p.y), 0.56) - 0.06
		Building.State.STORAGE_FULL:
			# Bold coral exclamation mark: thick vertical bar above a round dot
			var bar := _box_sdf(p - Vector2(0.0, -0.14), Vector2(0.13, 0.28)) - 0.05
			var dot := p.distance_to(Vector2(0.0, 0.44)) - 0.15
			return minf(bar, dot)
		_:
			# IDLE: horizontal dash / capsule
			return _box_sdf(p, Vector2(0.44, 0.13)) - 0.06


static func _tri_sdf(p: Vector2, r: float) -> float:
	const K := 1.7320508075688772  # sqrt(3)
	var tp := Vector2(absf(p.x) - r, p.y + r / K)
	if tp.x + K * tp.y > 0.0:
		tp = Vector2(tp.x - K * tp.y, -K * tp.x - tp.y) * 0.5
	tp.x -= clampf(tp.x, -2.0 * r, 0.0)
	return -tp.length() * signf(tp.y)


static func _box_sdf(p: Vector2, half: Vector2) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - half
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


## AABB (m) of building `id`'s model as the world draws it (scaled, turned by `rot`), relative to the footprint centre.
static func model_bounds(id: String, rot := 0) -> AABB:
	var key := "%s/%d" % [id, rot]
	if not _model_bounds.has(key):
		var def := Buildings.def(id)
		var path: String = def.get("model", "")
		var box := AABB()
		if path != "":
			var model := ModelLoader.instance(path)
			var first := true
			for mi in ModelLoader.mesh_instances(model):
				var xf := mi.transform  # the model is not in the tree, so compose up to its root by hand
				var parent := mi.get_parent() as Node3D
				while parent != null and parent != model:
					xf = parent.transform * xf
					parent = parent.get_parent() as Node3D
				box = xf * mi.get_aabb() if first else box.merge(xf * mi.get_aabb())
				first = false
			model.free()
		var model_scale: Vector3 = def.get("model_scale", Vector3.ONE)
		box = Transform3D(Basis.from_scale(model_scale), Vector3.ZERO) * box
		# a quarter turn takes the model's long X axis onto map y, as BuildingView turns it
		_model_bounds[key] = Transform3D(Basis(Vector3.UP, rot * -PI / 2.0), Vector3.ZERO) * box
	return _model_bounds[key]


## Where lamp and badge sit above a machine, as {height, lamp_dx, badge_dx} in metres: one row over the
## structure, the lamp starting at its left edge and the badge ending at its right edge (dx is from the
## footprint centre along screen-right). The row rises above any model taller than the lamp's usual perch,
## and a structure narrower than the pair is widened evenly so the two never overlap.
static func badge_row(id: String, rot := 0) -> Dictionary:
	var box := model_bounds(id, rot)
	var height := maxf(LAMP_HEIGHT_M, box.end.y + ICON_GAP_M + maxf(LAMP_SIZE_M, ICON_SIZE_M) * 0.5)
	var needed := LAMP_SIZE_M + ICON_GAP_M + ICON_SIZE_M
	var middle := box.position.x + box.size.x * 0.5
	var half_span := maxf(box.size.x, needed) * 0.5
	return {
		"height": height,
		"lamp_dx": middle - half_span + LAMP_SIZE_M * 0.5,
		"badge_dx": middle + half_span - ICON_SIZE_M * 0.5,
	}


## Height (m) over the ground of the bottom edge of a warning sign, just over the structure.
static func sign_base(id: String, rot := 0) -> float:
	return float(badge_row(id, rot).height) - maxf(LAMP_SIZE_M, ICON_SIZE_M) * 0.5


## First output of `recipe_id`'s recipe (multi-output recipes badge their first output), or "".
static func output_item(recipe_id: String) -> String:
	var outs: Dictionary = Recipes.RECIPES.get(recipe_id, {}).get("out", {})
	return "" if outs.is_empty() else String(outs.keys()[0])


## Every item in item table order, then the icons of the base gear, the sparkle, the envelope and the crate, which are not items. Index in this list is the atlas tile.
static func icon_items() -> Array[String]:
	var items: Array[String] = []
	items.assign(Items.ITEMS.keys())
	for slot: String in Gear.GEAR:
		items.append(Gear.icon(slot, 0))
	items.append(SPARKLE)
	items.append(ENVELOPE)
	items.append(NO_ROOM)
	return items


## Atlas tile of `item`, or -1 when there is no such item.
static func icon_tile(item: String) -> int:
	if _icon_tiles.is_empty():
		var items := icon_items()
		for i in items.size():
			_icon_tiles[items[i]] = i
	return int(_icon_tiles.get(item, -1))


static func icon_rows() -> int:
	return ceili(float(icon_items().size()) / float(ICON_COLUMNS))


## True when `item` has a hand-built glyph rather than the plain coloured-disc fallback.
static func has_icon_glyph(item: String) -> bool:
	return not _glyph_layers(item).is_empty()


## The atlas as the one texture that world badges and HUD item icons both draw from.
static func atlas_texture() -> ImageTexture:
	if _atlas_texture == null:
		_atlas_texture = ImageTexture.create_from_image(icon_atlas_image())
	return _atlas_texture


## `item`'s tile of the shared atlas, or null when there is no such item.
static func item_icon(item: String) -> Texture2D:
	if not _item_icons.has(item):
		var tile := icon_tile(item)
		if tile < 0:
			return null
		var icon := AtlasTexture.new()
		icon.atlas = atlas_texture()
		icon.region = Rect2(Vector2(tile % ICON_COLUMNS, tile / ICON_COLUMNS) * ATLAS_TILE_PX, Vector2.ONE * ATLAS_TILE_PX)
		icon.filter_clip = true
		_item_icons[item] = icon
	return _item_icons[item]


## RGBA8 atlas (ICON_COLUMNS tiles wide) with one tile per item: its hand-built glyph, else the picture
## of the crop, the seed, or the deposit or tree that drops it, else a plate in its colour. Mipmapped so badges stay smooth at about half their size.
## It is drawn before the first frame, so the tiles are painted in parallel (#689).
static func icon_atlas_image() -> Image:
	if _icon_atlas != null:
		return _icon_atlas
	var job := _tiles_ahead if not _tiles_ahead.is_empty() else _start_tiles(ALL_THREADS)
	_tiles_ahead = {}
	WorkerThreadPool.wait_for_group_task_completion(job.group)
	var tiles: Array[Image] = job.tiles
	var img := Image.create(ICON_COLUMNS * ATLAS_TILE_PX, icon_rows() * ATLAS_TILE_PX, false, Image.FORMAT_RGBA8)
	for tile in tiles.size():
		var origin := Vector2i(tile % ICON_COLUMNS, tile / ICON_COLUMNS) * ATLAS_TILE_PX
		img.blit_rect(tiles[tile], Rect2i(Vector2i.ZERO, tiles[tile].get_size()), origin)
	img.generate_mipmaps()
	_icon_atlas = img
	return img


## Starts painting the atlas tiles and returns at once. The main menu does this, so the first icon, the one of the
## tip on the loading screen, finds them done: painting them held the click on Launch for a quarter of a second.
## Whoever calls this also calls `icon_atlas_image` later, which takes the tiles in.
static func paint_icons_ahead() -> void:
	if _icon_atlas == null and _tiles_ahead.is_empty():
		_tiles_ahead = _start_tiles(AHEAD_THREADS)


## Paints one tile per item on `threads` worker threads. Returns {tiles, group}: the array the tiles end up in and
## the group task to wait for before reading it.
static func _start_tiles(threads: int) -> Dictionary:
	var items := icon_items()
	# read here, once each: a sheet comes back from the GPU, and decompressing it per tile cost 0.3 s
	var trees := _readable(World.TREE_SHEET)
	var minerals := _readable(load(DEPOSIT_ICON_SHEET_PATH))  # not preloaded: its renderer uses this class
	var crops := _readable(load(CROP_ICON_SHEET_PATH))
	var tiles: Array[Image] = []
	tiles.resize(items.size())
	var paint := func(tile: int) -> void: tiles[tile] = _icon_tile_image(items[tile], trees, minerals, crops)
	return {"tiles": tiles, "group": WorkerThreadPool.add_group_task(paint, items.size(), threads)}


static func _readable(texture: Texture2D) -> Image:
	var sheet := texture.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	return sheet


## `item`'s atlas tile. Runs on a worker thread, so it only reads the sheets.
static func _icon_tile_image(item: String, trees: Image, minerals: Image, crops: Image) -> Image:
	var crop := CROP_SHEET.find(item)
	if crop >= 0:
		return crops.get_region(Rect2i(crop * ATLAS_TILE_PX, 0, ATLAS_TILE_PX, ATLAS_TILE_PX))
	var layers := _glyph_layers(item)
	if layers.is_empty():
		var art := _deposit_art(item, trees, minerals)
		if art != null:
			return art
		layers = _plate(Items.item_color(item))
	var img := Image.create(ATLAS_TILE_PX, ATLAS_TILE_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_paint_glyph(img, Vector2i.ZERO, layers)
	return img


## A tile with the picture of the deposit (or tree) that drops `item`, or null when none does.
static func _deposit_art(item: String, trees: Image, minerals: Image) -> Image:
	for type: String in Items.DEPOSITS:
		if Items.DEPOSITS[type].item != item:
			continue
		if not Items.is_tree(type):
			var column := Items.DEPOSIT_SHEET.find(type)
			return minerals.get_region(Rect2i(column * ATLAS_TILE_PX, 0, ATLAS_TILE_PX, ATLAS_TILE_PX))
		var crop := TREE_CROP
		crop.position.x += Items.TREE_SHEET.find(type) * World.TREE_CELL.x
		var art := trees.get_region(crop)
		var fit := float(ATLAS_TILE_PX - 2 * ART_PAD_PX) / maxi(crop.size.x, crop.size.y)
		art.resize(roundi(crop.size.x * fit), roundi(crop.size.y * fit), Image.INTERPOLATE_LANCZOS)
		var tile := Image.create(ATLAS_TILE_PX, ATLAS_TILE_PX, false, Image.FORMAT_RGBA8)
		tile.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (tile.get_size() - art.get_size()) / 2)
		# ICON_OUTLINE is in tile units, where a tile is 2.0 wide, so this matches the glyph rim.
		ModelIcons.add_rim(tile, ICON_OUTLINE * ATLAS_TILE_PX * 0.5)
		return tile
	return null


## Layers of the stand-in for an item with neither a glyph nor deposit art: a plate with a highlight.
static func _plate(color: Color) -> Array:
	return [["b", 0.0, 0.0, 0.68, 0.46, 0.12, color.darkened(0.4)],
		["b", 0.0, 0.0, 0.6, 0.38, 0.1, color],
		["b", 0.0, -0.2, 0.48, 0.05, 0.0, color.lerp(Color.WHITE, 0.45)]]


## Paints `layers` (see _glyph_layers) into the ATLAS_TILE_PX square at `origin`, under a dark outline of their union.
static func _paint_glyph(img: Image, origin: Vector2i, layers: Array) -> void:
	var dists: Array[float] = []
	dists.resize(layers.size())
	for y in ATLAS_TILE_PX:
		for x in ATLAS_TILE_PX:
			var p := (Vector2(x + 0.5, y + 0.5) / float(ATLAS_TILE_PX)) * 2.0 - Vector2.ONE
			if p.length() > ICON_FILL_MARGIN:
				continue
			var union_d := 1e9
			for i in layers.size():
				dists[i] = _layer_sdf(layers[i], p)
				union_d = minf(union_d, dists[i])
			var cover := clampf(0.5 - (union_d - ICON_OUTLINE) / ICON_AA, 0.0, 1.0)
			if cover <= 0.0:
				continue
			var rgb := Color(RIM_COLOR.r, RIM_COLOR.g, RIM_COLOR.b)
			for i in layers.size():
				var layer_cover := clampf(0.5 - dists[i] / ICON_AA, 0.0, 1.0)
				rgb = rgb.lerp(layers[i][layers[i].size() - 1], layer_cover)
			img.set_pixel(origin.x + x, origin.y + y, Color(rgb.r, rgb.g, rgb.b, cover))


## Signed distance from `p` to a glyph layer. A layer is [kind, numbers..., colour]; coordinates are tile units, y down:
## "c" circle [cx, cy, r], "b" rounded box [cx, cy, hx, hy, round], "ob" rotated box [cx, cy, hx, hy, degrees, round],
## "bo" box outline [cx, cy, hx, hy, half_width], "r" ring [cx, cy, r, half_width],
## "s" capsule [ax, ay, bx, by, half_width], "l" leaf [cx, cy, half_length, half_width, degrees].
static func _layer_sdf(layer: Array, p: Vector2) -> float:
	match String(layer[0]):
		"c":
			return p.distance_to(Vector2(layer[1], layer[2])) - float(layer[3])
		"b":
			return _box_sdf(p - Vector2(layer[1], layer[2]), Vector2(layer[3], layer[4]) - Vector2.ONE * float(layer[5])) - float(layer[5])
		"ob":
			var q := (p - Vector2(layer[1], layer[2])).rotated(-deg_to_rad(float(layer[5])))
			return _box_sdf(q, Vector2(layer[3], layer[4]) - Vector2.ONE * float(layer[6])) - float(layer[6])
		"bo":
			return absf(_box_sdf(p - Vector2(layer[1], layer[2]), Vector2(layer[3], layer[4]))) - float(layer[5])
		"r":
			return absf(p.distance_to(Vector2(layer[1], layer[2])) - float(layer[3])) - float(layer[4])
		"s":
			var a := Vector2(layer[1], layer[2])
			var ab := Vector2(layer[3], layer[4]) - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			return p.distance_to(a + ab * t) - float(layer[5])
		_:
			# Leaf: the overlap of two discs whose rims cross at the tips, half_length apart from the centre.
			var q := (p - Vector2(layer[1], layer[2])).rotated(-deg_to_rad(float(layer[5])))
			var half_len := float(layer[3])
			var half_wid := float(layer[4])
			var radius := (half_len * half_len + half_wid * half_wid) / (2.0 * half_wid)
			var shift := radius - half_wid
			return maxf(q.distance_to(Vector2(0.0, shift)), q.distance_to(Vector2(0.0, -shift))) - radius


## Layers of the hand-built glyph of `item` (empty when it has none), painted first to last.
static func _glyph_layers(item: String) -> Array:
	match item:
		"water":
			var water := Items.item_color(item)
			return [["ob", 0.0, -0.16, 0.36, 0.36, 45.0, 0.04, water],
				["c", 0.0, 0.18, 0.5, water],
				["c", -0.17, 0.14, 0.13, water.lerp(Color.WHITE, 0.5)]]
		SPARKLE:
			var gold := Color(1.0, 0.86, 0.34)
			return [["l", -0.12, 0.08, 0.76, 0.2, 90.0, gold], ["l", -0.12, 0.08, 0.6, 0.18, 0.0, gold],
				["c", -0.12, 0.08, 0.15, Color.WHITE],
				["l", 0.5, -0.5, 0.34, 0.1, 90.0, Color.WHITE], ["l", 0.5, -0.5, 0.28, 0.1, 0.0, Color.WHITE]]
		NO_ROOM:
			var band := Color(0.20, 0.26, 0.34)
			return [["b", 0.0, -0.08, 0.6, 0.68, 0.14, Color(0.93, 0.91, 0.85)],
				["b", 0.0, 0.42, 0.6, 0.2, 0.06, Color(0.66, 0.42, 0.20)],
				["b", -0.34, 0.0, 0.07, 0.72, 0.02, band], ["b", 0.34, 0.0, 0.07, 0.72, 0.02, band],
				["b", 0.0, 0.16, 0.66, 0.07, 0.02, band]]
		ENVELOPE:
			var fold := Color(0.56, 0.45, 0.30)
			return [["b", 0.0, 0.0, 0.76, 0.52, 0.07, Color(0.96, 0.92, 0.83)],
				["s", -0.66, -0.42, 0.0, 0.12, 0.05, fold], ["s", 0.0, 0.12, 0.66, -0.42, 0.05, fold],
				["c", 0.0, 0.12, 0.15, Color(0.86, 0.28, 0.20)]]
		"iron_plate":
			return [["ob", 0.0, 0.32, 0.64, 0.2, 0.0, 0.05, Color(0.50, 0.56, 0.63)],
				["ob", 0.0, -0.06, 0.64, 0.2, 0.0, 0.05, Color(0.84, 0.87, 0.91)]]
		"copper_wire":
			return [["r", 0.0, 0.0, 0.62, 0.15, Color(0.92, 0.48, 0.20)],
				["r", 0.0, 0.0, 0.31, 0.13, Color(0.99, 0.62, 0.30)]]
		"cable":
			return [["r", 0.0, 0.0, 0.56, 0.17, Color(0.28, 0.34, 0.42)],
				["r", 0.0, 0.0, 0.22, 0.11, Color(0.45, 0.53, 0.62)],
				["c", 0.56, 0.0, 0.2, Color(0.35, 0.90, 0.95)]]
		"glass":
			return [["ob", 0.0, 0.0, 0.46, 0.66, 28.0, 0.06, Color(0.50, 0.86, 0.90)],
				["ob", -0.12, -0.06, 0.07, 0.4, 28.0, 0.03, Color(0.90, 1.0, 1.0)]]
		"gold_bar":
			return _ingot(Color(0.82, 0.58, 0.08), Color(1.0, 0.82, 0.24))
		"aluminium":
			return _ingot(Color(0.62, 0.72, 0.82), Color(0.86, 0.92, 0.97))
		"titanium_bar":
			return _ingot(Color(0.32, 0.40, 0.55), Color(0.54, 0.64, 0.80))
		"acid":
			return [["b", 0.0, -0.5, 0.16, 0.3, 0.03, Color(0.78, 0.88, 0.92)],
				["c", 0.0, 0.22, 0.52, Color(0.44, 0.88, 0.24)],
				["b", 0.0, -0.74, 0.27, 0.07, 0.03, Color(0.90, 0.95, 0.97)],
				["c", -0.17, 0.1, 0.1, Color(0.80, 1.0, 0.55)]]
		"biofuel":
			return [["l", -0.05, -0.05, 0.78, 0.4, -42.0, Color(0.46, 0.80, 0.26)],
				["s", -0.5, 0.42, 0.42, -0.5, 0.04, Color(0.26, 0.55, 0.18)],
				["c", 0.46, 0.5, 0.2, Color(0.96, 0.78, 0.22)]]
		"biomass":
			return [["s", 0.0, 0.72, 0.0, 0.0, 0.07, Color(0.30, 0.58, 0.20)],
				["l", -0.34, -0.2, 0.52, 0.28, -50.0, Color(0.46, 0.80, 0.26)],
				["l", 0.34, -0.2, 0.52, 0.28, 50.0, Color(0.62, 0.88, 0.32)]]
		"lithium":
			return [["ob", 0.0, 0.0, 0.58, 0.58, 45.0, 0.06, Color(0.70, 0.55, 0.92)],
				["ob", -0.14, -0.14, 0.12, 0.12, 45.0, 0.03, Color(0.92, 0.85, 1.0)]]
		"isotope_pellet":
			return [["c", 0.0, 0.0, 0.62, Color(0.78, 0.94, 0.20)],
				["r", 0.0, 0.0, 0.42, 0.05, Color(0.50, 0.70, 0.10)],
				["c", 0.0, 0.0, 0.2, Color(0.12, 0.2, 0.1)]]
		"frame":
			return [["bo", 0.0, 0.0, 0.58, 0.58, 0.1, Color(0.62, 0.72, 0.84)],
				["s", -0.5, -0.5, 0.5, 0.5, 0.07, Color(0.62, 0.72, 0.84)],
				["s", -0.5, 0.5, 0.5, -0.5, 0.07, Color(0.62, 0.72, 0.84)]]
		"hull_panel":
			return [["b", 0.0, 0.0, 0.72, 0.52, 0.06, Color(0.82, 0.86, 0.90)],
				["b", 0.0, 0.0, 0.72, 0.09, 0.0, Color(0.96, 0.55, 0.18)],
				["c", -0.55, -0.34, 0.06, Color(0.4, 0.45, 0.52)], ["c", 0.55, -0.34, 0.06, Color(0.4, 0.45, 0.52)],
				["c", -0.55, 0.34, 0.06, Color(0.4, 0.45, 0.52)], ["c", 0.55, 0.34, 0.06, Color(0.4, 0.45, 0.52)]]
		"circuit":
			return _chip()
		"power_cell":
			return [["b", 0.0, -0.66, 0.16, 0.1, 0.03, Color(0.86, 0.92, 0.96)],
				["b", 0.0, 0.08, 0.4, 0.6, 0.08, Color(0.30, 0.80, 0.90)],
				["b", 0.0, 0.08, 0.4, 0.12, 0.0, Color(0.10, 0.30, 0.40)]]
		"focus_lens":
			return [["r", 0.0, 0.0, 0.6, 0.12, Color(0.80, 0.62, 0.30)],
				["c", 0.0, 0.0, 0.5, Color(0.55, 0.80, 1.0)],
				["c", -0.2, -0.2, 0.13, Color(0.96, 1.0, 1.0)]]
		"prism_crystal":
			return [["ob", 0.0, 0.0, 0.54, 0.54, 45.0, 0.06, Color(0.98, 0.72, 0.30)],
				["ob", 0.0, 0.0, 0.36, 0.36, 45.0, 0.04, Color(0.96, 0.50, 0.80)],
				["ob", 0.0, 0.0, 0.19, 0.19, 45.0, 0.03, Color(0.42, 0.76, 1.0)],
				["s", -0.34, -0.2, -0.16, -0.38, 0.05, Color.WHITE]]
		"orbital_chart":
			return [["b", 0.0, 0.0, 0.7, 0.52, 0.06, Color(0.22, 0.42, 0.66)],
				["b", -0.7, 0.0, 0.1, 0.6, 0.08, Color(0.86, 0.80, 0.64)], ["b", 0.7, 0.0, 0.1, 0.6, 0.08, Color(0.86, 0.80, 0.64)],
				["r", -0.06, 0.02, 0.32, 0.035, Color(0.72, 0.88, 1.0)], ["c", -0.06, 0.02, 0.11, Color(0.72, 0.88, 1.0)],
				["c", 0.3, -0.24, 0.13, Color(0.98, 0.55, 0.18)]]
		"recall_flare":
			return [["s", -0.42, 0.62, 0.1, -0.06, 0.17, Color(0.88, 0.26, 0.20)],
				["s", -0.24, 0.39, -0.14, 0.26, 0.17, Color(0.94, 0.92, 0.86)],
				["l", 0.36, -0.4, 0.42, 0.24, -52.0, Color(1.0, 0.62, 0.18)],
				["l", 0.32, -0.35, 0.24, 0.12, -52.0, Color(1.0, 0.94, 0.62)]]
		"tool_mk1":
			return _pickaxe(Color(0.74, 0.78, 0.84), 1)
		"tool_mk2":
			return _pickaxe(Color(0.55, 0.75, 0.90), 2)
		"tool_mk3":
			return _pickaxe(Color(0.98, 0.76, 0.26), 3)
		"backpack_0":
			return _no_backpack()
		"backpack_1":
			return _backpack(Color(0.80, 0.60, 0.35), 1)
		"backpack_2":
			return _backpack(Color(0.35, 0.68, 0.62), 2)
		"boots_0":
			return _boots(Color(0.62, 0.66, 0.72), 0)
		"boots_1":
			return _boots(Color(0.74, 0.52, 0.30), 1)
		"boots_2":
			return _boots(Color(0.36, 0.76, 0.56), 2)
		"fishing_rod":
			return [["s", -0.62, 0.66, 0.5, -0.6, 0.06, Color(0.72, 0.52, 0.30)],
				["s", 0.5, -0.6, 0.6, 0.2, 0.025, Color(0.90, 0.94, 0.96)],
				["r", 0.58, 0.34, 0.13, 0.04, Color(0.80, 0.84, 0.88)],
				["c", -0.3, 0.36, 0.17, Color(0.62, 0.68, 0.74)]]
		"rover_kit":
			return [["b", 0.0, 0.02, 0.8, 0.3, 0.08, Color(0.91, 0.89, 0.83)],
				["b", -0.08, -0.24, 0.42, 0.26, 0.08, Color(0.28, 0.66, 0.78)],
				["b", 0.0, 0.1, 0.82, 0.08, 0.02, Color(0.93, 0.52, 0.18)],
				["c", -0.26, 0.26, 0.17, Color(0.30, 0.34, 0.40)], ["c", 0.26, 0.26, 0.17, Color(0.30, 0.34, 0.40)]]
		"buddy_bot":
			return [["s", 0.0, -0.3, 0.0, -0.62, 0.05, Color(0.62, 0.68, 0.74)],
				["c", 0.0, -0.68, 0.1, Color(0.96, 0.55, 0.18)],
				["b", 0.0, 0.14, 0.58, 0.46, 0.2, Color(0.82, 0.90, 0.96)],
				["b", 0.0, 0.14, 0.42, 0.24, 0.12, Color(0.10, 0.16, 0.22)],
				["c", -0.2, 0.14, 0.09, Color(0.28, 0.88, 0.86)], ["c", 0.2, 0.14, 0.09, Color(0.28, 0.88, 0.86)]]
		"scanner":
			return [["s", 0.36, -0.26, 0.54, -0.68, 0.055, Color(0.32, 0.90, 0.85)],
				["c", 0.54, -0.68, 0.085, Color(0.88, 1.0, 0.98)],
				["b", 0.0, 0.12, 0.56, 0.48, 0.16, Color(0.20, 0.30, 0.36)],
				["b", 0.0, 0.12, 0.40, 0.28, 0.08, Color(0.08, 0.22, 0.25)],
				["r", 0.0, 0.12, 0.20, 0.045, Color(0.32, 0.90, 0.85)],
				["c", 0.0, 0.12, 0.075, Color(0.88, 1.0, 0.98)]]
		_:
			return []


static func _ingot(dark: Color, light: Color) -> Array:
	return [["ob", 0.0, 0.16, 0.66, 0.3, 0.0, 0.06, dark],
		["ob", 0.0, -0.16, 0.5, 0.22, 0.0, 0.05, light],
		["b", 0.0, -0.2, 0.34, 0.04, 0.0, Color(1.0, 1.0, 1.0, 1.0).lerp(light, 0.35)]]


static func _chip() -> Array:
	var body := Color(0.34, 0.84, 0.30)
	var layers: Array = []
	for i in [-1, 0, 1]:
		for side in [-1.0, 1.0]:
			layers.append(["b", i * 0.28, side * 0.62, 0.06, 0.13, 0.02, Color(0.82, 0.86, 0.90)])
			layers.append(["b", side * 0.62, i * 0.28, 0.13, 0.06, 0.02, Color(0.82, 0.86, 0.90)])
	layers.append(["b", 0.0, 0.0, 0.46, 0.46, 0.06, body])
	layers.append(["b", 0.0, 0.0, 0.22, 0.22, 0.03, Color(0.12, 0.38, 0.14)])
	return layers


## Each tier changes the head's outline, not only its colour: a straight bar, a curved two-point head,
## then the curved head with a back spike and a gem.
static func _pickaxe(head: Color, tier: int) -> Array:
	var layers: Array = [["s", -0.54, 0.6, 0.28, -0.42, 0.09, Color(0.72, 0.50, 0.28)]]
	if tier == 1:
		layers.append(["s", -0.02, -0.66, 0.6, -0.18, 0.1, head])
	else:
		layers.append(["s", -0.3, -0.7, 0.28, -0.44, 0.12, head])
		layers.append(["s", 0.28, -0.44, 0.7, 0.1, 0.12, head])
	if tier > 2:
		layers.append(["s", 0.28, -0.44, 0.68, -0.8, 0.09, head])
		layers.append(["c", 0.26, -0.42, 0.17, Color(0.32, 0.90, 0.85)])
	layers.append_array(_tier_pips(tier))
	return layers


## The big pack carries a bedroll and side pockets.
static func _backpack(body: Color, tier: int) -> Array:
	var layers: Array = [["r", 0.0, -0.62, 0.17, 0.05, Color(0.50, 0.38, 0.26)],
		["b", 0.0, 0.1, 0.5, 0.56, 0.18, body],
		["b", 0.0, -0.16, 0.5, 0.26, 0.15, body.darkened(0.2)],
		["b", 0.0, -0.02, 0.11, 0.09, 0.02, Color(0.96, 0.82, 0.30)]]
	if tier > 1:
		layers.append(["s", -0.52, -0.58, 0.52, -0.58, 0.17, Color(0.96, 0.55, 0.18)])
		for side in [-1.0, 1.0]:
			layers.append(["b", side * 0.64, 0.24, 0.15, 0.3, 0.07, body.darkened(0.2)])
	layers.append_array(_tier_pips(tier))
	return layers


## No backpack: the hollow outline of one.
static func _no_backpack() -> Array:
	var cloth := Color(0.62, 0.66, 0.72)
	var hole := Color(RIM_COLOR.r, RIM_COLOR.g, RIM_COLOR.b)
	return [["r", 0.0, -0.62, 0.17, 0.06, cloth],
		["b", 0.0, 0.12, 0.56, 0.6, 0.3, cloth],
		["b", 0.0, 0.12, 0.42, 0.46, 0.2, hole],
		["b", 0.0, 0.3, 0.27, 0.17, 0.07, cloth],
		["b", 0.0, 0.33, 0.16, 0.07, 0.02, hole]]


## The second upgrade has a wing at the heel.
static func _boots(leather: Color, tier: int) -> Array:
	var layers: Array = [["b", -0.14, -0.08, 0.26, 0.52, 0.06, leather],
		["b", 0.1, 0.34, 0.5, 0.22, 0.08, leather],
		["c", 0.5, 0.34, 0.24, leather],
		["b", -0.14, -0.54, 0.34, 0.12, 0.05, leather.lightened(0.4)],
		["b", 0.11, 0.57, 0.65, 0.08, 0.03, Color(0.20, 0.22, 0.26)]]
	if tier > 1:
		for wing: Array in [[-0.6, -0.34, 0.36, 28.0], [-0.62, -0.06, 0.28, 8.0]]:
			layers.append(["l", wing[0], wing[1], wing[2], 0.13, wing[3], Color(0.96, 0.98, 1.0)])
	layers.append_array(_tier_pips(tier))
	return layers


## Small dots under a tiered item's glyph, one per tier step, so Mk2 and Mk3 read apart.
static func _tier_pips(tier: int) -> Array:
	var pips: Array = []
	for i in tier:
		pips.append(["c", (i - (tier - 1) * 0.5) * 0.3, 0.8, 0.09, Color(0.96, 0.96, 0.98)])
	return pips
