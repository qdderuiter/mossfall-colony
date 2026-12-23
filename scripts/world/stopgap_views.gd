class_name StopgapViews
extends Node3D
## Temporary 3D stand-ins so the game is playable while the real views are ported (phases D to F):
## deposits and palms as lit glTF models, other trees as upright sprites, buildings and colonists as their glTF models.
## Everything here reads the 2D logic and never changes it. Deleted piece by piece.

const EFFECT_MARGIN := 200.0  # px past the screen edge where a tall model can still show
const LOADING_SLICE_MS := 50  # longest run of prop making between two frames of the loading screen
const SPRITE_SHADE := Color(0.18, 0.2, 0.34)  # sprite tint at night (they are pre-lit, so we dim them by hand)
const TINT_STEP := 0.02  # daylight change that triggers a sprite re-tint
const MOVE_SPEED_MIN := 5.0  # px/s above which the colonist plays the walk cycle
const XRAY_SHADER := preload("res://scripts/player/xray_outline.gdshader")
const XRAY_SETTLER_STRENGTH := 0.6  # settlers' see-through silhouette is fainter than the players'
const FACE_TURN := 12.0  # exponential yaw response per second
const CLIP_BLEND := 0.15
## Fallback Skeleton3D pose angles (radians, right-hand X axis: + tilts +Y toward +Z front, - tilts -Y toward +Z front)
## used when colonist.glb has no "sit" animation clip (draft PR #552). Verified against bench.glb and bonfire.gd.
const SIT_CHAIR_CHEST_PITCH := 0.15  # slight forward lean so backpack vents clear backrest (-0.17 m)
const SIT_CHAIR_HEAD_PITCH := -0.10  # counter-tilt so visor faces forward
const SIT_CHAIR_THIGH_PITCH := -PI * 0.5  # thighs horizontal forward (+Z)
const SIT_CHAIR_SHIN_PITCH_REL := PI * 0.5  # shins hang vertically down (-Y)
const SIT_CHAIR_ARM_PITCH := -0.35  # upper arms angled slightly forward
const SIT_CHAIR_ELBOW_PITCH_REL := -1.05  # forearms rest forward over thighs, clear of seat/armrests
const SIT_GROUND_CHEST_PITCH := 0.08  # relaxed forward lean by the campfire
const SIT_GROUND_HEAD_PITCH := -0.04
const SIT_GROUND_THIGH_PITCH := -2.35  # knees raised cleanly in front of chest
const SIT_GROUND_SHIN_PITCH_REL := 1.58  # boots planted flat near y = 0.01 m, clear of fire logs
const SIT_GROUND_ARM_PITCH := -0.55  # upper arms reach toward raised knees
const SIT_GROUND_ELBOW_PITCH_REL := -0.85  # forearms rest across knees, clear of ground
const STOP_HOLD := 0.08  # seconds to carry the stride through a brief input gap
const STOP_BLEND := 0.22  # seconds to transfer weight back to idle
const MIN_CADENCE := 0.3  # keep the last step moving during the blend
## Models of a harvestable palm, picked per cell: two of each full palm to one pup, so most read as trees.
const PALM_VARIANTS: Array[String] = ["palm_tall", "palm_tall", "palm_leaning", "palm_leaning", "palm_pup"]
const PALM_PUP_DEPOSIT_SCALE := 2.0  # the pup GLB is 0.38 m high: too small to read as a tree with wood in it
const PICK_PREFIX := "pick_"
const CARRY_SUFFIX := "_pick"  # the idle and walk clips with the pick in both hands
const EMIT_PREFIX := "emit_"
const FOG_LAMP_BOOST := 1.5  # extra share of emission lamps get in full fog, so they glow through it
const EFFECT_EASE_SECONDS := 0.5  # machine spin and glow ease in/out duration (#363)
const ANIM_PREFIX := "anim_"
const STEAM_MAX_PER_MACHINE := 6  # max pooled puffs per running smelter (#364)
const STEAM_POOL_MAX := 180  # shared MultiMesh pool (30 machines x 6 puffs)
const STEAM_CHIMNEY_LOCAL := Vector3(0.42, 1.38, -0.07)  # just above smelter.glb chimney_lip
const STEAM_LIFETIME := 1.6  # seconds per puff
const STEAM_RISE_SPEED := 0.9  # metres per second
const STEAM_DRIFT_M := 0.22  # gentle lateral drift over puff lifetime
const STEAM_START_R := 0.08  # initial puff radius (m)
const STEAM_END_R := 0.28  # expanded puff radius (m)
const STEAM_COLOR := Color(0.92, 0.94, 0.96, 0.72)
const FLOAT_R_M := 0.09  # radius (m) of the fishing float
const FLOAT_Y_M := 0.08  # float centre height (m) above the water while it waits
const FLOAT_BOB_M := 0.025  # how far (m) it bobs up and down
const FLOAT_BOB_RATE := 3.0  # bob speed (radians per second)
const FLOAT_DIP_M := 0.09  # how far (m) it drops while a fish bites
const FLOAT_COLOR := Color(0.93, 0.36, 0.24)
const SCANNER_POS := Vector3(-0.26, 0.78, 0.34)  # handheld stopgap scanner offset in colonist local space
const SCANNER_TILT := -0.32  # radians tilted slightly upward so the glowing screen reads from the camera
const SCANNER_BODY_SIZE := Vector3(0.14, 0.055, 0.19)  # housing dimensions (m)
const SCANNER_BODY_ROUGHNESS := 0.45  # housing surface roughness
const SCANNER_SCREEN_SIZE := Vector3(0.10, 0.015, 0.11)  # sonar screen dimensions (m)
const SCANNER_SCREEN_OFFSET := Vector3(0.0, 0.026, -0.01)  # screen offset on top of housing (m)
const SCANNER_LENS_R_M := 0.042  # front sensor / focus lens ring radius (m)
const SCANNER_LENS_H_M := 0.03  # front sensor ring thickness (m)
const SCANNER_LENS_OFFSET := Vector3(0.0, 0.005, 0.105)  # front lens offset (m)
const SCANNER_PRONG_SIZE := Vector3(0.018, 0.018, 0.08)  # twin sensor prong dimensions (m)
const SCANNER_PRONG_OFFSET := Vector3(0.055, 0.01, 0.11)  # prong offset from centreline (m)
const SCANNER_PRONG_YAW := 0.22  # outward prong splay angle (radians)
const SCANNER_EMIT_ACTIVE := 2.6  # screen emission while a pulse ring is sweeping
const SCANNER_EMIT_IDLE := 1.1  # screen emission at rest
const SCANNER_LENS_EMIT_ACTIVE := 2.4  # front lens emission during a sweep
const SCANNER_LENS_EMIT_UPGRADED := 1.5  # front lens emission at rest once upgraded
const SCANNER_LENS_EMIT_BASE := 0.9  # front lens emission at rest before upgrade
const SCANNER_BODY_COLOR := Color(0.18, 0.27, 0.33)
const SCANNER_SCREEN_COLOR := Color(0.28, 0.94, 0.88)
const SCANNER_LENS_COLOR := Color(0.60, 0.90, 1.00)
const DRONE_ALT_M := 2.4  # height (m) drones fly above the ground
const DRONE_ROTOR_SPEED := 2.5 * TAU  # radians per game second, slow enough to read cleanly
const CARGO_R_M := 0.12  # radius (m) of the cargo ball under a drone
const RING_Y_M := 0.15  # height (m) of the hub range outline above the ground
const RING_W_M := 0.1  # line width (m) of the range outline
const TURBINE_HEIGHT_M := 1.6 * Space.CELL_M  # stand-in wind turbine: tower height (m)
const TURBINE_TOWER_R_M := 0.12 * Space.CELL_M  # tower radius at the foot (m)
const TURBINE_BLADES := 3  # blades on the stand-in rotor
const TURBINE_BLADE_M := 0.9 * Space.CELL_M  # blade length from the hub (m)
const TURBINE_BLADE_W_M := 0.22 * Space.CELL_M  # blade width (m)
const TURBINE_BLADE_T_M := 0.04 * Space.CELL_M  # blade thickness (m)
const TURBINE_GREY := Color(0.82, 0.84, 0.86)  # stopgap colour until the model (#238) lands
const BUDDY_ALT_M := 1.1  # height (m) the buddy bot hovers above the ground
const BUDDY_R_M := 0.22  # radius (m) of the stand-in body until the model (#264) lands
const BUDDY_EYE_R_M := 0.08  # radius (m) of its eye
const BUDDY_BOB_M := 0.07  # idle bob height (m)
const BUDDY_BOB_RATE := 3.0  # idle bob speed (radians per second)
const BUDDY_HAPPY_BOB := 3.0  # times bigger and faster while it celebrates a goal
const BUDDY_SHIVER_M := 0.04  # sideways shake (m) in a storm
const BUDDY_SHIVER_RATE := 40.0  # shake speed (radians per second)
const BUDDY_BODY := Color(0.95, 0.60, 0.35)
const BUDDY_EYE := Color(0.3, 0.85, 1.0)
const ALPHA_CUT := 0.4  # sprite pixels more transparent than this are cut away
const CLUMP_TYPE := "rock"  # the only deposit that gets a grass clump beside it
const CLUMP_REGION := WorldGen.Region.RED_PLAINS  # and only in the meadow
const CLUMP_OUTER_LEAVES := Vector2i(5, 7)  # outer leaves in the shared clump mesh (min, max)
const CLUMP_INNER_LEAVES := 2  # short upright leaves in the centre, for volume
const CLUMP_LEAF_LEN_M := Vector2(0.25, 0.38)  # outer leaf length range (m)
const CLUMP_INNER_LEN_M := Vector2(0.2, 0.28)  # inner leaf length range (m)
const CLUMP_LEAF_W_M := Vector2(0.14, 0.18)  # leaf width at its widest (m)
const CLUMP_LEAF_PITCH := Vector2(58.0, 74.0)  # degrees above the ground the outer leaves rise
const CLUMP_INNER_PITCH := Vector2(78.0, 86.0)  # degrees above the ground the inner leaves rise
const CLUMP_TIP_BEND := Vector2(14.0, 32.0)  # degrees the last part of a leaf bends outward
const CLUMP_LEAF_SPLIT := 0.62  # fraction of the leaf length where the widest point and the bend sit
const CLUMP_LEAF_FOLD := 0.22  # how far the leaf edges sit below the centre vein, as a fraction of the width
const CLUMP_BASE_W := 0.55  # leaf width at the root, as a fraction of the widest width
const CLUMP_ROOT_M := 0.04  # distance (m) of the outer leaf roots from the clump centre
const CLUMP_YAW_JITTER := 0.3  # random leaf angle offset, as a fraction of the gap between leaves
const CLUMP_SEED := 81  # fixed seed so the shared mesh is always the same
const CLUMP_SHADE_ROOT := 0.7  # brightness of a leaf at its root (the inner and lower faces are darker)
const CLUMP_SHADE_TIP := 1.0  # brightness of a leaf at its tip
const CLUMP_SHADE_VAR := 0.12  # per-leaf brightness variation (+/-)
const CLUMP_COLORS: Array[Color] = [Color(0.5, 0.66, 0.22), Color(0.12, 0.44, 0.38)]  # lit leaf colour: yellow-green, teal
const CLUMP_TEAL_SHARE := 30  # percent of clumps that use the teal material
const CLUMP_SIDES: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]  # left, right, front-left, front-right
const CLUMP_ROCK_R_PX := 30.0  # rock model half width (px, the model is 1.37 m wide at unit scale)
const CLUMP_GAP_PX := 26.0  # px between the rock silhouette and the clump centre (leaves reach about 22 px)
const FOOT_R_PX := 22.0  # px from the deposit centre to the extra ground samples under its footprint
const FOOT_POINTS: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
	Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]
const MODEL_SINK_M := 0.04  # how far (m) a deposit model sinks into the lowest ground point, so no gap shows
const MODEL_SIZE_SCALE: Array[float] = [0.75, 0.9, 1.05]  # model scale for small, medium, big deposits
const MODEL_SCALE_JITTER := 0.08  # random scale variation per cell (+/-, fraction)
const CLUMP_JITTER_PX := 6.0  # extra random distance (px) so clumps are not on a ring
const CLUMP_SCALE := Vector2(1.5, 1.9)  # clump size variation (the mesh is about 0.5 m wide, so this reads at game zoom)
const HASH_X := 73856093  # large primes for the cell hash
const HASH_Y := 19349663
const HASH_MASK := 0xFFFFFF  # keeps the hash small and positive
const ROCK_PALETTE_SHIFT := 16  # Fold the high byte into the low bits to vary nearby boulder colours.
const PROP_CHUNK := 64  # cells per side of a batch: the deposit models and clumps of one chunk share MultiMeshes (few per model, so big batches cost little)

const BANNER_OFFSET_PX := Vector2(88.0, 26.0)  # beside the crash pod, clear of its hull (#245)
const BANNER_POLE_H := 2.35  # height (m) of the colony banner pole
const BANNER_POLE_R := 0.045  # radius (m) of the banner pole
const BANNER_CLOTH_SIZE := Vector2(0.76, 1.12)  # width x height (m) of the hanging banner cloth
const BANNER_BASE_COLOR := Color(0.16, 0.19, 0.23)
const BANNER_METAL_COLOR := Color(0.58, 0.62, 0.66)

var world: World
var terrain: TerrainView
var _props: Dictionary = {}  # Vector2i -> Sprite3D: deposits without a model (jungle and golden trees)
var _models := {}  # Vector2i -> {path, xf}: deposits drawn as models, batched per chunk in _batches
var _clumps := {}  # Vector2i -> {xf, mat}: grass clump beside a plains rock, batched per chunk too
var _batches := {}  # Vector2i chunk -> Array of MultiMeshInstance3D (one per model path / clump material)
var _batch_cells := {}  # Vector2i chunk -> {cell: true} for the cells in that chunk with a model or clump
var _dirty_chunks := {}  # Vector2i chunk -> true, rebuilt by _flush_chunks
var _bulk := false  # true while setup runs: chunks are built once at the end
var _palm_seed := 0  # the world seed, so each world mixes the palm models its own way
var _ranges: DroneRangeView  # tints machines inside drone range; told when a model node is replaced
var _prop_meshes := {}  # model path -> Mesh (the one mesh of a deposit model, shared by every instance)
var _view_ppm := 0.0  # screen pixels per metre of ground, 0 until a camera was seen (every model stays near)
var _view_fwd := Vector3.FORWARD  # ground direction the camera looks along
var _building_lods := {}  # Building -> {near_path, far_path, group, size, is_far}: machines that have a far mesh (#351)
var _clump_mesh: ArrayMesh  # shared by every clump, built on first use
var _clump_mats: Array[StandardMaterial3D] = []  # one shared material per colour variant
var _buildings := {}  # Building -> Node3D
var _glows := {}  # Building -> Array of {mat, base, name, cur, target, span, last}: emit_* materials this building drives
var _spinners := {}  # Building -> Array of {node, name, cur, rate}: anim_* nodes this building turns
var _steams := {}  # Smelter -> Array[Dictionary]: pooled puff states (<= STEAM_MAX_PER_MACHINE each)
var _mailboxes: Array[Building] = []  # their flag shows unread mail
var _steam_mmi: MultiMeshInstance3D = null
var _steam_mm: MultiMesh = null
var _settlers := {}  # Settler -> {model, anim}
var _players := {}  # Player -> {model, picks, anim, motion, ghost}
var _floats := {}  # Player -> MeshInstance3D: the fishing float
var _buddies := {}  # Player -> Node3D: the buddy bot
var yard: ColonyYard  # the shared soil under all buildings
var _tint := -1.0
var _drones := {}  # Drone -> {node, rotors, ball, cargo_id}
var _rings := {}  # hub Building -> Node3D (range outline)
var _banner: Node3D = null  # procedural colony banner beside the crash pod (#245)
var _banner_cloth_mat: StandardMaterial3D = null


## With `frames` the props are made over several frames, for the loading screen.
func setup(p_world: World, p_terrain: TerrainView, frames: SceneTree = null) -> void:
	world = p_world
	terrain = p_terrain
	name = "StopgapViews"
	_palm_seed = world.gen.seed_value
	_bulk = true
	var slice_start := Time.get_ticks_msec()
	for c: Vector2i in world.gen.deposits:
		refresh_prop(c)
		# by time, not count: the first prop of each model also loads it
		if frames != null and Time.get_ticks_msec() - slice_start >= LOADING_SLICE_MS:
			await frames.process_frame
			slice_start = Time.get_ticks_msec()
	_bulk = false
	_flush_chunks()
	yard = ColonyYard.new()
	add_child(yard)
	yard.setup(world, terrain)
	for b: Building in world.buildings.values():
		_on_building_placed(b)
	world.colony.settler_added.connect(add_settler)
	world.colony.visitor_arrived.connect(add_settler)
	world.colony.settler_removed.connect(_remove_settler)
	for s in world.colony.settlers:
		add_settler(s)
	world.deposit_depleted.connect(refresh_prop)
	world.deposit_restored.connect(refresh_prop)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgrading.connect(_on_building_removed)  # drop the old tier's model,
	world.building_upgraded.connect(_on_building_placed)  # then add the new one
	world.building_painted.connect(_on_building_painted)
	world.colony_identity_changed.connect(_refresh_colony_banner)
	_ranges = DroneRangeView.new()  # after the connects above, so it sees each new model
	add_child(_ranges)
	_ranges.setup(world, terrain, _buildings)


## Creates, moves or removes the prop for one cell to match the logic. Deposits are lit glTF models
## (real shadows, grounded on the terrain) drawn as MultiMeshes per chunk; types without a model keep the old
## billboard sprite.
func refresh_prop(cell: Vector2i) -> void:
	var info := world.sprite_info(cell)
	_refresh_clump(cell, info)
	if info.is_empty() or world.building_at(cell) != null:  # mined out, or built over: nothing stays behind
		_free_prop(cell)
		return
	var type: String = world.gen.deposits[cell].type
	var path := _model_path_for(cell, type)
	if path != "":
		_free_sprite(cell)
		_set_model(cell, path)
	else:
		_set_model(cell, "")
		_refresh_sprite_prop(cell, info)


func _free_prop(cell: Vector2i) -> void:
	_free_sprite(cell)
	_set_model(cell, "")


func _free_sprite(cell: Vector2i) -> void:
	var old: Node3D = _props.get(cell)
	if old != null:
		old.queue_free()
		_props.erase(cell)


## True if `cell` shows a deposit, as a model or a sprite.
func has_prop(cell: Vector2i) -> bool:
	return _models.has(cell) or _props.has(cell)


## True if `cell` shows its deposit as a glTF model (batched), not a sprite.
func has_model_prop(cell: Vector2i) -> bool:
	return _models.has(cell)


## World transform of a deposit model (identity if the cell has none), for tests.
func model_transform(cell: Vector2i) -> Transform3D:
	return (_models[cell].xf as Transform3D) if _models.has(cell) else Transform3D.IDENTITY


## Number of deposit models and clumps currently drawn, summed over the batches (for tests and perf checks).
func batched_count(clumps_only := false) -> int:
	var total := 0
	for chunk: Vector2i in _batches:
		for mmi: MultiMeshInstance3D in _batches[chunk]:
			if not clumps_only or mmi.material_override != null:
				total += mmi.multimesh.instance_count
	return total


## Number of MultiMeshInstance3D nodes that draw deposit models and clumps.
func batch_count() -> int:
	var total := 0
	for chunk: Vector2i in _batches:
		total += (_batches[chunk] as Array).size()
	return total


## The glTF model for a deposit cell, or "" when the type is drawn as a sprite (other trees, missing files).
func _model_path_for(cell: Vector2i, type: String) -> String:
	if type == "tree_palm":
		# Shifting x by the seed reshuffles the hash; the low byte is dropped because it barely varies.
		var pick := (_cell_hash(cell + Vector2i(_palm_seed, 0)) >> 8) % PALM_VARIANTS.size()
		return "res://assets/models/trees/%s.glb" % PALM_VARIANTS[pick]
	if Items.is_tree(type):
		return ""
	var variant_hash := _cell_hash(cell)
	if type == "rock":
		variant_hash ^= variant_hash >> ROCK_PALETTE_SHIFT
	var path := Items.model_path(type, variant_hash % Items.VARIANTS)
	return path if ResourceLoader.exists(path) else ""


func _cell_hash(cell: Vector2i) -> int:
	return ((cell.x * HASH_X) ^ (cell.y * HASH_Y)) & HASH_MASK


func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / PROP_CHUNK), floori(float(cell.y) / PROP_CHUNK))


## Where a deposit stands (px): the cell centre plus its jitter and the sprite drop.
func _deposit_px(cell: Vector2i, info: Dictionary) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (info.jitter as Vector2) \
		+ Vector2(0.0, float(info.drop) * float(info.scale))


## Lowest ground height (m) under the model's footprint, so a deposit on a slope sits in the hill, never above it.
func _footprint_ground(px: Vector2) -> float:
	var low := terrain.height_at_px(px)
	for off: Vector2 in FOOT_POINTS:
		low = minf(low, terrain.height_at_px(px + off * FOOT_R_PX))
	return low


## Remembers the model (`path`, or "" for none) a cell shows and marks its chunk for a rebuild.
func _set_model(cell: Vector2i, path: String) -> void:
	var chunk := _chunk_of(cell)
	if path == "":
		if _models.erase(cell):
			_unlist_cell(cell, chunk)
			_mark_dirty(chunk)
		return
	var h := _cell_hash(cell)
	var info := world.sprite_info(cell)
	var px := (Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (info.jitter as Vector2)
	var size: int = world.gen.deposits[cell].size
	var uniform := MODEL_SIZE_SCALE[clampi(size, 0, MODEL_SIZE_SCALE.size() - 1)] \
		* (1.0 + (float((h >> 14) % 9) / 8.0 - 0.5) * 2.0 * MODEL_SCALE_JITTER)
	if path.ends_with("palm_pup.glb"):
		uniform *= PALM_PUP_DEPOSIT_SCALE
	var basis := Basis(Vector3.UP, float((h >> 6) % 360) * TAU / 360.0).scaled(Vector3.ONE * uniform)
	var near_mesh := _prop_mesh(path)
	var rec := {"path": path, "xf": Transform3D(basis, Space.to_3d(px, _footprint_ground(px) - MODEL_SINK_M)),
		"far_path": LodRule.far_path(path) if near_mesh != null else "", "far": false}
	if rec.far_path != "":
		rec.group = LodRule.group_of(path)
		rec.size = near_mesh.get_aabb().size
		rec.k = Space.screen_px(rec.size, basis, 1.0, _view_fwd)
		rec.far = _view_ppm > 0.0 and LodRule.next_far(rec.group, float(rec.k) * _view_ppm, false)
	_models[cell] = rec
	_list_cell(cell, chunk)
	_mark_dirty(chunk)


func _list_cell(cell: Vector2i, chunk: Vector2i) -> void:
	if not _batch_cells.has(chunk):
		_batch_cells[chunk] = {}
	_batch_cells[chunk][cell] = true


## Drops `cell` from its chunk's list once it has neither a model nor a clump.
func _unlist_cell(cell: Vector2i, chunk: Vector2i) -> void:
	if _models.has(cell) or _clumps.has(cell):
		return
	if _batch_cells.has(chunk):
		_batch_cells[chunk].erase(cell)


func _mark_dirty(chunk: Vector2i) -> void:
	_dirty_chunks[chunk] = true
	if not _bulk:
		_flush_chunks()


## Rebuilds the MultiMeshes of every chunk whose models or clumps changed.
func _flush_chunks() -> void:
	for chunk: Vector2i in _dirty_chunks:
		_build_batches(chunk)
	if not _dirty_chunks.is_empty():
		_dirty_chunks.clear()
		_drop_unused_far_meshes()  # an instance may have left the far tier or been mined out


func _build_batches(chunk: Vector2i) -> void:
	for mmi: MultiMeshInstance3D in _batches.get(chunk, []):
		mmi.queue_free()
	var by_model := {}  # model path -> Array[Transform3D]
	var by_clump := {}  # material index -> Array[Transform3D]
	var cells: Dictionary = _batch_cells.get(chunk, {})
	for cell: Vector2i in cells:
		if _models.has(cell):
			var path: String = _models[cell].far_path if _models[cell].far else _models[cell].path
			if not by_model.has(path):
				by_model[path] = []
			by_model[path].append(_models[cell].xf)
		if _clumps.has(cell):
			var m: int = _clumps[cell].mat
			if not by_clump.has(m):
				by_clump[m] = []
			by_clump[m].append(_clumps[cell].xf)
	var made: Array[MultiMeshInstance3D] = []
	for path: String in by_model:
		var mesh := _prop_mesh(path)
		if mesh == null and path.get_file().get_basename().ends_with(LodRule.FAR_SUFFIX):
			mesh = _prop_mesh(path.replace(LodRule.FAR_SUFFIX, ""))  # a far file without a mesh: keep the near one
		if mesh != null:
			made.append(_make_batch("Props_%d_%d_%s" % [chunk.x, chunk.y, path.get_file().get_basename()], mesh, by_model[path]))
	for m: int in by_clump:
		var mmi := _make_batch("Clumps_%d_%d_%d" % [chunk.x, chunk.y, m], _clump_mesh, by_clump[m])
		mmi.material_override = _clump_mats[m]
		made.append(mmi)
	_batches[chunk] = made


## Re-reads the camera scale once a frame. Nothing is re-checked while the zoom and yaw stay put, so a paused
## world keeps its tiers until the player zooms (#343).
func _follow_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		set_view(Space.px_per_metre(cam), LodRule.view_forward(cam))


## Tells the views how big a metre of ground is on screen (`px_per_m`) and where the camera looks (`forward`),
## then moves every plant, rock and machine to the tier that size asks for. A no-op when the view barely changed.
func set_view(px_per_m: float, forward: Vector3) -> void:
	var turned := _view_fwd.angle_to(forward) > LodRule.MIN_VIEW_CHANGE
	var zoomed := absf(px_per_m - _view_ppm) > _view_ppm * LodRule.MIN_VIEW_CHANGE
	if not turned and not zoomed:
		return
	_view_ppm = px_per_m
	_view_fwd = forward
	for cell: Vector2i in _models:
		var rec: Dictionary = _models[cell]
		if rec.far_path == "":
			continue
		if turned:
			rec.k = Space.screen_px(rec.size, (rec.xf as Transform3D).basis, 1.0, forward)
		var far := LodRule.next_far(rec.group, float(rec.k) * px_per_m, rec.far)
		if far != rec.far:
			rec.far = far
			_dirty_chunks[_chunk_of(cell)] = true
	_flush_chunks()
	for b: Building in _building_lods.keys():
		if _buildings.has(b):
			_retier_building(b)


## Far meshes stay loaded only while an instance uses them: loading every far scene up front costs 40.5 MiB of textures.
func _drop_unused_far_meshes() -> void:
	var used := {}
	for rec: Dictionary in _models.values():
		if rec.far:
			used[rec.far_path] = true
	for path: String in _prop_meshes.keys():
		if path.get_file().get_basename().ends_with(LodRule.FAR_SUFFIX) and not used.has(path):
			_prop_meshes.erase(path)


## True if the deposit model in `cell` currently draws its far mesh (for tests).
func is_far_prop(cell: Vector2i) -> bool:
	return _models.has(cell) and _models[cell].far


## True if the machine `b` currently shows its far model (for tests).
func is_far_building(b: Building) -> bool:
	return _building_lods.has(b) and _building_lods[b].is_far


## Number of far deposit meshes held in memory (for tests and the perf report).
func far_mesh_count() -> int:
	var total := 0
	for path: String in _prop_meshes:
		if path.get_file().get_basename().ends_with(LodRule.FAR_SUFFIX):
			total += 1
	return total


func _make_batch(batch_name: String, mesh: Mesh, list: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


## The mesh of a deposit model (every deposit GLB is one MeshInstance3D at the origin), loaded once per path.
func _prop_mesh(path: String) -> Mesh:
	if not _prop_meshes.has(path):
		var model := ModelLoader.instance(path)
		var meshes := ModelLoader.mesh_instances(model)
		_prop_meshes[path] = meshes[0].mesh if not meshes.is_empty() else null
		model.free()
	return _prop_meshes[path]


func _refresh_sprite_prop(cell: Vector2i, info: Dictionary) -> void:
	var s := _props.get(cell) as Sprite3D
	if s == null:
		s = Sprite3D.new()
		s.name = "Prop_%d_%d" % [cell.x, cell.y]
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED  # faces the camera, so it keeps its drawn proportions
		s.shaded = false
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD  # the baked soft shadows would show as boxes where the sprite meets the ground
		s.alpha_scissor_threshold = ALPHA_CUT
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		s.centered = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		_props[cell] = s
	var scale_px: float = info.scale
	var region: Rect2 = info.region
	s.texture = info.texture
	s.region_enabled = true
	s.region_rect = region
	s.pixel_size = scale_px * Space.PX_TO_M
	var anchor: Vector2 = info.anchor
	# A non-centred Sprite3D has its bottom-left corner at `offset` (y up): put the ground point on the node.
	s.offset = Vector2(-anchor.x, anchor.y - region.size.y)
	var px := _deposit_px(cell, info)
	s.position = Space.to_3d(px, terrain.height_at_px(px))
	s.modulate = SPRITE_SHADE.lerp(Color.WHITE, maxf(_tint, 0.0))


## Records one grass clump beside the rock in `cell` while it is an exposed plains rock, otherwise drops it.
func _refresh_clump(cell: Vector2i, info: Dictionary) -> void:
	var chunk := _chunk_of(cell)
	var wanted: bool = not info.is_empty() and world.building_at(cell) == null \
		and world.gen.deposits[cell].type == CLUMP_TYPE and world.gen.region_at(cell) == CLUMP_REGION
	if not wanted:
		if _clumps.erase(cell):
			_unlist_cell(cell, chunk)
			_mark_dirty(chunk)
		return
	if _clump_mesh == null:
		_build_clump()
	var h := _cell_hash(cell)
	var side: Vector2 = (CLUMP_SIDES[h % CLUMP_SIDES.size()] as Vector2).normalized()
	var dist := CLUMP_ROCK_R_PX + CLUMP_GAP_PX + float((h >> 4) % 5) / 4.0 * CLUMP_JITTER_PX
	var px := (Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (info.jitter as Vector2) + side * dist
	var uniform := lerpf(CLUMP_SCALE.x, CLUMP_SCALE.y, float((h >> 12) % 8) / 7.0)
	var basis := Basis(Vector3.UP, float((h >> 8) % 360) * TAU / 360.0).scaled(Vector3.ONE * uniform)
	_clumps[cell] = {"xf": Transform3D(basis, Space.to_3d(px, terrain.height_at_px(px))), "mat": 1 if (h >> 16) % 100 < CLUMP_TEAL_SHARE else 0}
	_list_cell(cell, chunk)
	_mark_dirty(chunk)


## Builds the one clump mesh (a rosette of broad, folded low-poly leaves rising steeply, flat shaded) and the
## two shared materials. Vertex colours hold only the shading; the material gives the hue.
func _build_clump() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CLUMP_SEED
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var outer := rng.randi_range(CLUMP_OUTER_LEAVES.x, CLUMP_OUTER_LEAVES.y)
	var yaw0 := rng.randf() * TAU
	for i in outer + CLUMP_INNER_LEAVES:
		var inner := i >= outer
		var yaw: float
		var pitch: float
		var len: float
		var root: float
		if inner:
			yaw = yaw0 + TAU * (float(i - outer) + rng.randf()) / CLUMP_INNER_LEAVES
			pitch = deg_to_rad(rng.randf_range(CLUMP_INNER_PITCH.x, CLUMP_INNER_PITCH.y))
			len = rng.randf_range(CLUMP_INNER_LEN_M.x, CLUMP_INNER_LEN_M.y)
			root = 0.0
		else:
			yaw = yaw0 + TAU * (float(i) + rng.randf_range(-CLUMP_YAW_JITTER, CLUMP_YAW_JITTER)) / outer
			pitch = deg_to_rad(rng.randf_range(CLUMP_LEAF_PITCH.x, CLUMP_LEAF_PITCH.y))
			len = rng.randf_range(CLUMP_LEAF_LEN_M.x, CLUMP_LEAF_LEN_M.y)
			root = CLUMP_ROOT_M
		var bend := deg_to_rad(rng.randf_range(CLUMP_TIP_BEND.x, CLUMP_TIP_BEND.y))
		var width := rng.randf_range(CLUMP_LEAF_W_M.x, CLUMP_LEAF_W_M.y) * (0.8 if inner else 1.0)
		var shade := 1.0 + rng.randf_range(-CLUMP_SHADE_VAR, CLUMP_SHADE_VAR)
		var dir := Vector3(sin(yaw), 0.0, cos(yaw))
		var across := Vector3(dir.z, 0.0, -dir.x)
		var up := Vector3.UP
		var base := dir * root
		var d1 := dir * cos(pitch) + up * sin(pitch)
		var d2 := dir * cos(pitch - bend) + up * sin(pitch - bend)
		var mid_c := base + d1 * len * CLUMP_LEAF_SPLIT
		var tip := mid_c + d2 * len * (1.0 - CLUMP_LEAF_SPLIT)
		var fold := up * width * CLUMP_LEAF_FOLD
		var hw := width * 0.5
		var bc := base + fold
		var bl := base - across * hw * CLUMP_BASE_W
		var br := base + across * hw * CLUMP_BASE_W
		var mc := mid_c + fold
		var ml := mid_c - across * hw
		var mr := mid_c + across * hw
		var s_root := CLUMP_SHADE_ROOT * shade
		var s_mid := lerpf(CLUMP_SHADE_ROOT, CLUMP_SHADE_TIP, 0.6) * shade
		var s_tip := CLUMP_SHADE_TIP * shade
		# Six facets per leaf (a folded blade bent at the tip), each with its own vertices so the normals stay flat.
		var tris: Array = [
			[bl, bc, mc, s_root, s_root, s_mid], [bl, mc, ml, s_root, s_mid, s_mid],
			[bc, br, mr, s_root, s_root, s_mid], [bc, mr, mc, s_root, s_mid, s_mid],
			[ml, mc, tip, s_mid, s_mid, s_tip], [mc, mr, tip, s_mid, s_mid, s_tip]]
		for t: Array in tris:
			var a: Vector3 = t[0]
			var b: Vector3 = t[1]
			var c: Vector3 = t[2]
			var n := (b - a).cross(c - a).normalized()
			if n.y < 0.0:
				n = -n
			for k in 3:
				var v: float = t[k + 3]
				verts.append(t[k])
				cols.append(Color(v, v, v))
				norms.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_NORMAL] = norms
	_clump_mesh = ArrayMesh.new()
	_clump_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for col in CLUMP_COLORS:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = col
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.85
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_clump_mats.append(mat)


## Visual heading can be diagonal even though interaction targets are on the four grid axes.
class PlayerMotion:
	var heading := Vector2.DOWN
	var last_facing := Vector2.ZERO
	var hold_left := 0.0
	var cadence := 1.0
	var swing := PickSwing.new()
	var carrying := false  # the pick is in both hands between swings

	func update(model: Node3D, ap: AnimationPlayer, velocity: Vector2, facing: Vector2, swinging: bool, delta: float, sitting := false) -> void:
		var speed := velocity.length()
		var walking := speed > MOVE_SPEED_MIN and not swinging and not sitting
		if walking:
			heading = velocity
		elif swinging or sitting or facing != last_facing:
			# Only a new interaction direction should override the last heading on release.
			heading = facing
		last_facing = facing
		model.rotation.y = StopgapViews._turn(model.rotation.y, heading, delta)
		if ap == null:
			return
		if swinging or sitting:
			hold_left = 0.0
			cadence = 1.0
		elif walking:
			hold_left = STOP_HOLD
			# The baked foot travels backwards at Player.SPEED. Match ground travel even with boots.
			cadence = maxf(MIN_CADENCE, speed / Player.SPEED)
		elif hold_left > 0.0:
			hold_left = maxf(0.0, hold_left - delta)
			cadence = move_toward(cadence, MIN_CADENCE, delta / STOP_HOLD)
		else:
			# speed_scale affects both clips. Restore breathing gradually as the walk fades.
			cadence = move_toward(cadence, 1.0, delta / STOP_BLEND)
		ap.speed_scale = cadence
		var clip := "mine" if swinging else ("sit" if sitting and ap.has_animation("sit") else ("walk" if walking or hold_left > 0.0 else "idle"))
		if carrying and clip in ["walk", "idle"]:
			clip += CARRY_SUFFIX
		if ap.current_animation != clip:
			var settling := clip.begins_with("idle") and ap.current_animation.begins_with("walk")
			ap.play(clip, STOP_BLEND if settling else CLIP_BLEND)
		if swinging and delta > 0.0:
			# The player advances the clip later this frame. This rate makes it arrive at the swing's phase.
			var length := ap.current_animation_length
			var gap := swing.phase * length - ap.current_animation_position
			ap.speed_scale = wrapf(gap, -length / 2.0, length / 2.0) / delta


static func _turn(yaw: float, heading: Vector2, delta: float) -> float:
	# Local +Z corresponds to logic +Y. Exponential easing keeps the same response across frame rates.
	return lerp_angle(yaw, atan2(heading.x, heading.y), 1.0 - exp(-FACE_TURN * delta))


func add_player(p: Player) -> void:
	var m := ModelLoader.instance("res://assets/models/characters/colonist.glb")
	ModelLoader.tint_colonist(m, p.suit_color, p.accent_color)
	m.name = "Colonist%d" % p.player_index
	var ap := _loop_from_idle(m)
	var skel := ModelLoader.find_skeleton(m)
	var picks: Array[MeshInstance3D] = []
	for mi in ModelLoader.mesh_instances(m):
		if mi.name.begins_with(PICK_PREFIX):
			picks.append(mi)
	add_child(m)
	var tool := _make_scanner_device()
	m.add_child(tool.root)
	add_xray(m, p.accent_color, 1.0)
	_players[p] = {"model": m, "picks": picks, "anim": ap, "skel": skel, "motion": PlayerMotion.new(),
		"scanner_tool": tool, "using_sit_pose": false}
	var ghost := BuildGhost.new()
	add_child(ghost)
	ghost.setup(p, world, terrain)
	_players[p].ghost = ghost
	var paste := PasteGhost.new()
	add_child(paste)
	paste.setup(p, world, terrain)
	_players[p].paste_ghost = paste
	var rover := RoverView.new()
	add_child(rover)
	rover.setup(p, terrain, m)
	_players[p].rover = rover


## Removes the model and build ghost of a player who left the run (local co-op).
func remove_player(p: Player) -> void:
	if not _players.has(p):
		return
	var v: Dictionary = _players[p]
	(v.model as Node).queue_free()
	(v.ghost as Node).queue_free()
	(v.paste_ghost as Node).queue_free()
	(v.rover as Node).queue_free()
	_players.erase(p)
	if _buddies.has(p):
		(_buddies[p] as Node3D).queue_free()
		_buddies.erase(p)


## Visitors keep their species when they move in. Residents are hidden indoors.
func add_settler(s: Settler) -> void:
	if _settlers.has(s):  # a visitor already stands in the yard when it moves in
		return
	var m := ModelLoader.instance(Characters.settler_model(s.settler_name))
	m.name = "Settler_%s" % s.settler_name
	var ap := _loop_from_idle(m)
	add_child(m)
	add_xray(m, s.accent_color, XRAY_SETTLER_STRENGTH)
	_settlers[s] = {"model": m, "anim": ap}


## Loops every clip of a colonist model and starts "idle". Returns its AnimationPlayer, or null.
func _loop_from_idle(model: Node) -> AnimationPlayer:
	var ap := ModelLoader.find_animation_player(model)
	if ap != null:
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	return ap


## Keeps a colonist readable behind tall machines: a see-through tinted silhouette drawn over the meshes
## only where something nearer covers them (xray_outline.gdshader). One shared-shader material per colonist.
static func add_xray(model: Node, color: Color, strength: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = XRAY_SHADER
	mat.set_shader_parameter("tint", color.lightened(0.35))
	mat.set_shader_parameter("strength", strength)
	mat.render_priority = 1
	for mi in ModelLoader.mesh_instances(model):
		if not mi.name.begins_with(PICK_PREFIX):
			mi.material_overlay = mat
	return mat


func _remove_settler(s: Settler) -> void:
	var v: Dictionary = _settlers.get(s, {})
	if not v.is_empty():
		(v.model as Node3D).queue_free()
	_settlers.erase(s)


func _sync_settlers(delta: float) -> void:
	for s: Settler in _settlers:
		if not is_instance_valid(s):
			continue
		var v: Dictionary = _settlers[s]
		var m: Node3D = v.model
		m.visible = not s.at_home
		if s.at_home:
			continue
		m.position = Space.to_3d(s.global_position, terrain.height_at_px(s.global_position))
		m.rotation.y = _turn(m.rotation.y, s.facing, delta)
		var ap: AnimationPlayer = v.anim
		if ap != null and _run_animation(ap):
			var clip := "walk" if s.moving else "idle"
			if ap.current_animation != clip:
				ap.play(clip, CLIP_BLEND)


func _on_building_placed(b: Building) -> void:
	refresh_prop(b.cell)
	if b.id == Buildings.CABLE:
		return  # CableView draws the whole route
	var model: String = Buildings.def(b.id).get("model", "")
	var m := _make_building_model(b, model)
	if m == null:
		return
	add_child(m)
	m.position = Space.to_3d(b.global_position, terrain.height_at_px(b.global_position))  # the footprint centre
	m.rotation.y = b.rot * -PI / 2.0  # a quarter turn takes the model's long X axis onto map y
	_buildings[b] = m
	_collect_effects(b, m)
	if b.id == "crash_pod":
		_place_colony_banner(b)
	if b is Mailbox:
		_mailboxes.append(b)
		(b as Mailbox).sync_flag(m)
	_register_building_lod(b, model, m)


## The model node of a building: the glTF at `model` ("" for the stand-ins), tinted and scaled, not yet in the tree.
func _make_building_model(b: Building, model: String) -> Node3D:
	var m: Node3D
	if b is Rover:
		m = RoverModel.new()  # its glTF model plus the headlight beams
	elif model != "":
		m = ModelLoader.instance(model)
	elif b.id == "wind_turbine":
		m = _make_turbine()  # no model yet (#238): a stand-in whose anim_rotor turns with the output
	else:
		m = b.stopgap_model()
	if m == null:
		return null
	m.name = "Building_%s_%d_%d" % [b.id, b.cell.x, b.cell.y]
	var def := Buildings.def(b.id)
	if def.has("tint"):
		tint_model(m, def.tint)
	m.scale = def.get("model_scale", Vector3.ONE)
	return m


## Remembers a machine that has a far mesh, so `set_view` / `_retier_building` can switch it. The near model gives the bounding box.
func _register_building_lod(b: Building, model: String, near: Node3D) -> void:
	var far := LodRule.far_path(model)
	if far == "":
		return
	_building_lods[b] = {"near_path": model, "far_path": far, "group": LodRule.group_of(model),
		"size": LodRule.model_size(near), "is_far": false}
	_retier_building(b)


## Switches a machine to the tier its current on-screen height asks for.
func _retier_building(b: Building) -> void:
	var lod: Dictionary = _building_lods[b]
	var m: Node3D = _buildings[b]
	var px := Space.screen_px(lod.size, m.basis, _view_ppm, _view_fwd)
	var far := _view_ppm > 0.0 and LodRule.next_far(lod.group, px, lod.is_far)
	if far != lod.is_far:
		_swap_building_model(b, far)


## Replaces a machine's model by its near or far version. Lamp glow and spinner state carry over, so nothing jumps.
func _swap_building_model(b: Building, far: bool) -> void:
	var lod: Dictionary = _building_lods[b]
	var m := _make_building_model(b, lod.far_path if far else lod.near_path)
	if m == null:
		return
	var old: Node3D = _buildings[b]
	var glows_before: Array = _glows.get(b, [])
	var spinners_before: Array = _spinners.get(b, [])
	var steam_before: Array = _steams.get(b, [])
	remove_child(old)
	add_child(m)
	m.transform = old.transform
	_buildings[b] = m
	_glows.erase(b)
	_spinners.erase(b)
	_collect_effects(b, m)
	if b.has_paint():
		_on_building_painted(b)
	if b.id == "crash_pod":
		_place_colony_banner(b)
	_carry_effect_state(_glows.get(b, []), glows_before, ["cur", "target", "span"])
	for g: Dictionary in _glows.get(b, []):
		g.last = -1.0  # the new material copy has not been given the carried glow yet
	_carry_effect_state(_spinners.get(b, []), spinners_before, ["cur", "rate"])
	for sp: Dictionary in _spinners.get(b, []):
		for old_sp: Dictionary in spinners_before:
			if old_sp.name == sp.name:
				(sp.node as Node3D).rotation = (old_sp.node as Node3D).rotation  # keep the blade angle
	if _steams.has(b):
		_steams[b] = steam_before
	old.queue_free()
	lod.is_far = far
	if _ranges != null:
		_ranges.refresh()  # the overlay sat on the old node


## Copies `keys` from the entries of `before` into the entry with the same name in `after`.
static func _carry_effect_state(after: Array, before: Array, keys: Array[String]) -> void:
	for entry: Dictionary in after:
		for prev: Dictionary in before:
			if prev.name == entry.name:
				for key in keys:
					entry[key] = prev[key]


func _on_building_painted(b: Building) -> void:
	var m: Node3D = _buildings.get(b)
	if m == null:
		return
	if b.has_paint():
		ModelLoader.paint_materials(m, b.get_paint_color())
	elif Buildings.def(b.id).has("tint"):
		# Tier colours are overrides too. Rebuild them from the shared base mesh.
		tint_model(m, Buildings.def(b.id).tint)
	else:
		ModelLoader.clear_paint_materials(m)


## Stopgap look of a tier without its own model: every material but the glowing ones takes `tint`.
static func tint_model(m: Node3D, tint: Color) -> void:
	for mi in ModelLoader.mesh_instances(m):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or sm.resource_name.begins_with(EMIT_PREFIX):
				continue
			var copy := sm.duplicate() as StandardMaterial3D
			copy.albedo_color *= tint
			mi.set_surface_override_material(i, copy)


## Finds the emit_* materials (copied, so each building has its own) and anim_* nodes of a model.
func _collect_effects(b: Building, m: Node3D) -> void:
	var lamp_boost := 1.0 + FOG_LAMP_BOOST * Weather.intensity_now("fog")
	var glows: Array[Dictionary] = []
	for mi in ModelLoader.mesh_instances(m):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or not sm.resource_name.begins_with(EMIT_PREFIX):
				continue
			var copy := sm.duplicate() as StandardMaterial3D
			mi.set_surface_override_material(i, copy)
			var init_k := b.emission_scale(sm.resource_name) * lamp_boost
			glows.append({"mat": copy, "base": copy.emission_energy_multiplier, "name": sm.resource_name,
				"cur": init_k, "target": init_k, "span": 0.0, "last": -1.0})
	if not glows.is_empty():
		_glows[b] = glows
	var spinners: Array[Dictionary] = []
	for n in m.find_children(ANIM_PREFIX + "*", "Node3D", true, false):
		spinners.append({"node": n, "name": n.name, "cur": 0.0, "rate": 0.0})
	if not spinners.is_empty():
		_spinners[b] = spinners
	if b is Smelter:
		_steams[b] = []
		_ensure_steam_pool()


func _update_effects(delta: float) -> void:
	for b: Building in _mailboxes:
		if is_instance_valid(b):
			(b as Mailbox).sync_flag(_buildings[b] as Node3D)
	var dt := GameClock.scaled(delta)
	var lamp_boost := 1.0 + FOG_LAMP_BOOST * Weather.intensity_now("fog")
	# off screen nothing is animated: with hundreds of machines that was half the frame. They ease in when seen.
	var cam := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect().grow(EFFECT_MARGIN)
	for b: Building in _glows:
		if not is_instance_valid(b) or not _in_view(b, cam, screen):
			continue
		for g: Dictionary in _glows[b]:
			var target := b.emission_scale(g.name) * lamp_boost
			var cur := float(g.cur)
			if dt > 0.0:
				var span := float(g.span)
				if absf(target - cur) > 0.001:
					if span == 0.0 or absf(target - float(g.target)) > 0.001:
						span = maxf(absf(target - cur), 0.01)
						g.span = span
						g.target = target
					cur = move_toward(cur, target, (span / EFFECT_EASE_SECONDS) * dt)
					g.cur = cur
				else:
					cur = target
					g.cur = cur
					g.target = target
					g.span = 0.0
			if absf(cur - float(g.last)) > 0.001:
				g.last = cur
				(g.mat as StandardMaterial3D).emission_energy_multiplier = float(g.base) * cur
	for b: Building in _spinners:
		if not is_instance_valid(b) or not _in_view(b, cam, screen):
			continue
		for sp: Dictionary in _spinners[b]:
			var target := b.spin_speed(sp.name)
			var cur := float(sp.cur)
			var rate := float(sp.rate)
			if dt > 0.0:
				if target != 0.0:
					rate = maxf(rate, absf(target))
				if rate > 0.0:
					cur = move_toward(cur, target, (rate / EFFECT_EASE_SECONDS) * dt)
					sp.cur = cur
					sp.rate = rate if target != 0.0 or cur != 0.0 else 0.0
				else:
					cur = 0.0
					sp.cur = 0.0
			if cur != 0.0 and dt > 0.0:
				(sp.node as Node3D).rotate_y(cur * dt)
	_update_steam(dt)


## Is `b`'s model on `screen`? Without a camera (a bare test view) everything counts as seen.
func _in_view(b: Building, cam: Camera3D, screen: Rect2) -> bool:
	var model := _buildings.get(b) as Node3D
	return cam == null or model == null or screen.has_point(cam.unproject_position(model.global_position))


func _ensure_steam_pool() -> void:
	if _steam_mmi != null:
		return
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 6
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mesh.material = mat
	_steam_mm = MultiMesh.new()
	_steam_mm.transform_format = MultiMesh.TRANSFORM_3D
	_steam_mm.use_colors = true
	_steam_mm.mesh = mesh
	_steam_mm.instance_count = STEAM_POOL_MAX
	_steam_mm.visible_instance_count = 0
	_steam_mmi = MultiMeshInstance3D.new()
	_steam_mmi.name = "SmelterSteamPool"
	_steam_mmi.multimesh = _steam_mm
	_steam_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_steam_mmi)


func _update_steam(dt: float) -> void:
	if _steams.is_empty():
		if _steam_mm != null:
			_steam_mm.visible_instance_count = 0
		return
	_ensure_steam_pool()
	var used := 0
	for b: Building in _steams.keys():
		if used >= STEAM_POOL_MAX:  # nothing left to draw the other machines' puffs with
			break
		if not is_instance_valid(b) or not _buildings.has(b):
			_steams.erase(b)
			continue
		var puffs: Array = _steams[b]
		if b.status_state() != Building.State.RUNNING:
			puffs.clear()
			continue
		var m: Node3D = _buildings[b]
		var origin := m.global_position + m.global_transform.basis * STEAM_CHIMNEY_LOCAL
		if puffs.is_empty():
			# Stagger initial ages so a running smelter immediately shows rising puffs.
			for i in STEAM_MAX_PER_MACHINE:
				puffs.append({
					"age": float(i) * (STEAM_LIFETIME / float(STEAM_MAX_PER_MACHINE)),
					"phase": float(i) * 1.1,
				})
		elif dt > 0.0:
			for p: Dictionary in puffs:
				p.age = fmod(float(p.age) + dt, STEAM_LIFETIME)
		for p: Dictionary in puffs:
			if used >= STEAM_POOL_MAX:
				break
			var t := clampf(float(p.age) / STEAM_LIFETIME, 0.0, 1.0)
			var r := lerpf(STEAM_START_R, STEAM_END_R, t)
			var ph := float(p.phase)
			var off := Vector3(
				sin(ph + t * 2.5) * STEAM_DRIFT_M * t,
				t * STEAM_RISE_SPEED * STEAM_LIFETIME,
				cos(ph + t * 2.1) * STEAM_DRIFT_M * t
			)
			var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), origin + off)
			var alpha := STEAM_COLOR.a * sin(t * PI)
			_steam_mm.set_instance_transform(used, xf)
			_steam_mm.set_instance_color(used, Color(STEAM_COLOR.r, STEAM_COLOR.g, STEAM_COLOR.b, alpha))
			used += 1
	_steam_mm.visible_instance_count = used


## Active steam puff count for one building (0 when idle).
func steam_count(b: Building) -> int:
	if not _steams.has(b):
		return 0
	return (_steams[b] as Array).size()


## Total active steam puffs currently drawn in the shared pool.
func total_steam_count() -> int:
	return _steam_mm.visible_instance_count if _steam_mm != null else 0


## Maximum capacity of the shared steam MultiMesh pool.
func steam_pool_capacity() -> int:
	return STEAM_POOL_MAX


func _on_building_removed(b: Building) -> void:
	_glows.erase(b)
	_spinners.erase(b)
	_steams.erase(b)
	_mailboxes.erase(b)
	_building_lods.erase(b)
	refresh_prop(b.cell)
	if _rings.has(b):
		(_rings[b] as Node3D).queue_free()
		_rings.erase(b)
	var m: Node3D = _buildings.get(b)
	if m != null:
		m.queue_free()
	_buildings.erase(b)
	if b.id == "crash_pod":
		_remove_colony_banner()


func _place_colony_banner(pod: Building) -> void:
	_remove_colony_banner()
	var root := Node3D.new()
	root.name = "ColonyBanner"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.22
	base_mesh.bottom_radius = 0.28
	base_mesh.height = 0.14
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = BANNER_BASE_COLOR
	base_mat.roughness = 0.72
	var base := MeshInstance3D.new()
	base.mesh = base_mesh
	base.material_override = base_mat
	base.position = Vector3(0.0, 0.07, 0.0)
	root.add_child(base)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = BANNER_POLE_R * 0.85
	pole_mesh.bottom_radius = BANNER_POLE_R
	pole_mesh.height = BANNER_POLE_H
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = BANNER_METAL_COLOR
	metal_mat.metallic = 0.65
	metal_mat.roughness = 0.35
	var pole := MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.material_override = metal_mat
	pole.position = Vector3(0.0, BANNER_POLE_H * 0.5, 0.0)
	root.add_child(pole)

	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = BANNER_POLE_R * 0.65
	bar_mesh.bottom_radius = BANNER_POLE_R * 0.65
	bar_mesh.height = BANNER_CLOTH_SIZE.x + 0.18
	var bar := MeshInstance3D.new()
	bar.mesh = bar_mesh
	bar.material_override = metal_mat
	bar.position = Vector3(0.0, BANNER_POLE_H - 0.12, 0.0)
	bar.rotation.z = PI * 0.5
	root.add_child(bar)

	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = BANNER_POLE_R * 1.5
	finial_mesh.height = BANNER_POLE_R * 3.0
	var finial := MeshInstance3D.new()
	finial.mesh = finial_mesh
	finial.material_override = metal_mat
	finial.position = Vector3(0.0, BANNER_POLE_H + BANNER_POLE_R, 0.0)
	root.add_child(finial)

	var cloth_mesh := QuadMesh.new()
	cloth_mesh.size = BANNER_CLOTH_SIZE
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_mat.roughness = 0.82
	var flag_tex := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
	cloth_mat.albedo_texture = flag_tex
	cloth_mat.emission_enabled = true
	cloth_mat.emission_texture = flag_tex
	cloth_mat.emission_energy_multiplier = 0.35
	var cloth := MeshInstance3D.new()
	cloth.name = "FlagCloth"
	cloth.mesh = cloth_mesh
	cloth.material_override = cloth_mat
	cloth.position = Vector3(0.0, BANNER_POLE_H - 0.12 - BANNER_CLOTH_SIZE.y * 0.5, 0.06)
	root.add_child(cloth)

	var pos_px := pod.global_position + BANNER_OFFSET_PX
	var ground_y := terrain.height_at_px(pos_px)
	root.position = Space.to_3d(pos_px, ground_y)
	add_child(root)
	_banner = root
	_banner_cloth_mat = cloth_mat


func _refresh_colony_banner() -> void:
	if _banner_cloth_mat != null and world != null:
		var flag_tex := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
		_banner_cloth_mat.albedo_texture = flag_tex
		_banner_cloth_mat.emission_texture = flag_tex


func _remove_colony_banner() -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.queue_free()
	_banner = null
	_banner_cloth_mat = null


func _process(delta: float) -> void:
	_follow_camera()
	var turn_delta := 0.0 if GameClock.is_paused() else delta  # models stop turning mid-way on pause
	_sync_players(turn_delta)
	_sync_settlers(turn_delta)
	_update_effects(delta)
	_sync_drones(delta)
	_sync_rings()
	var light := GameClock.daylight()
	if absf(light - _tint) > TINT_STEP:
		_tint = light
		for n: Node3D in _props.values():
			if n is Sprite3D:  # models are lit by the sun; only the pre-lit sprites need a hand-made night tint
				(n as Sprite3D).modulate = SPRITE_SHADE.lerp(Color.WHITE, light)


## Applies a procedural seated pose directly onto `skel` when no "sit" clip is present on colonist.glb.
## `pose_kind` is "chair" (bench) or "ground" (bonfire); `pelvis_y` is height (m) above the ground pivot.
static func apply_sit_pose(skel: Skeleton3D, pose_kind: String, pelvis_y: float) -> void:
	if skel == null:
		return
	var is_ground := pose_kind == "ground"
	var chest_pitch := SIT_GROUND_CHEST_PITCH if is_ground else SIT_CHAIR_CHEST_PITCH
	var head_pitch := SIT_GROUND_HEAD_PITCH if is_ground else SIT_CHAIR_HEAD_PITCH
	var thigh_pitch := SIT_GROUND_THIGH_PITCH if is_ground else SIT_CHAIR_THIGH_PITCH
	var shin_pitch_rel := SIT_GROUND_SHIN_PITCH_REL if is_ground else SIT_CHAIR_SHIN_PITCH_REL
	var boot_pitch_rel := -(thigh_pitch + shin_pitch_rel)  # keep boot soles horizontal
	var arm_pitch := SIT_GROUND_ARM_PITCH if is_ground else SIT_CHAIR_ARM_PITCH
	var elbow_pitch_rel := SIT_GROUND_ELBOW_PITCH_REL if is_ground else SIT_CHAIR_ELBOW_PITCH_REL
	var pelvis_idx := skel.find_bone("anim_pelvis")
	if pelvis_idx >= 0:
		skel.set_bone_pose_position(pelvis_idx, Vector3(0.0, pelvis_y - Decor.COLONIST_PELVIS_REST_Y, 0.0))
		skel.set_bone_pose_rotation(pelvis_idx, skel.get_bone_rest(pelvis_idx).basis.get_rotation_quaternion())
	var rots := {
		"anim_chest": Quaternion(Vector3.RIGHT, chest_pitch),
		"anim_head": Quaternion(Vector3.RIGHT, head_pitch),
		"anim_thigh_l": Quaternion(Vector3.RIGHT, thigh_pitch),
		"anim_thigh_r": Quaternion(Vector3.RIGHT, thigh_pitch),
		"anim_shin_l": Quaternion(Vector3.RIGHT, shin_pitch_rel),
		"anim_shin_r": Quaternion(Vector3.RIGHT, shin_pitch_rel),
		"anim_boot_l": Quaternion(Vector3.RIGHT, boot_pitch_rel),
		"anim_boot_r": Quaternion(Vector3.RIGHT, boot_pitch_rel),
		"anim_arm_l": Quaternion(Vector3.RIGHT, arm_pitch),
		"anim_arm_r": Quaternion(Vector3.RIGHT, arm_pitch),
		"anim_sleeve_l": Quaternion(Vector3.RIGHT, elbow_pitch_rel),
		"anim_sleeve_r": Quaternion(Vector3.RIGHT, elbow_pitch_rel),
		"anim_glove_l": Quaternion.IDENTITY,
		"anim_glove_r": Quaternion.IDENTITY,
	}
	for bone_name: String in rots:
		var idx := skel.find_bone(bone_name)
		if idx >= 0:
			skel.set_bone_pose_rotation(idx, rots[bone_name] as Quaternion)


func _sync_players(delta: float) -> void:
	for p: Player in _players:
		if not is_instance_valid(p):
			continue
		var v: Dictionary = _players[p]
		_sync_float(p)
		_sync_buddy(p)
		var m: Node3D = v.model
		var ap: AnimationPlayer = v.anim
		var skel: Skeleton3D = v.skel
		var motion: PlayerMotion = v.motion
		var sitting := p.is_sitting()
		var seat_b: Building = p.sitting_on if sitting else null
		var seat: Dictionary = {}
		if seat_b != null and Decor.is_seat_id(seat_b.id):
			seat = Decor.seat_world_transform(seat_b.id, Space.to_3d(seat_b.global_position, 0.0), seat_b.rot, 0.0)
		var has_sit_clip := ap != null and ap.has_animation("sit")
		var use_sit_clip := has_sit_clip and not seat.is_empty() and bool(seat.get("use_sit_clip", false))
		if sitting and not seat.is_empty():
			var seat_pos: Vector3 = seat["clip_position"] if use_sit_clip else seat["position"]
			var ground_y := terrain.height_at_px(Space.to_2d(seat_pos)) if bool(seat["ground_at_seat"]) \
				else terrain.height_at_px(seat_b.global_position)
			var seat_yaw: float = float(seat["yaw"])
			var seat_facing: Vector2 = seat["facing_2d"]
			motion.heading = seat_facing
			motion.last_facing = p.facing
			m.rotation.y = seat_yaw
			if not use_sit_clip:
				m.position = Vector3(seat_pos.x, ground_y, seat_pos.z)
				if ap != null:
					ap.active = false
				v["using_sit_pose"] = true
				for mi: MeshInstance3D in v.picks:
					mi.visible = false
				_sync_scanner_tool(p, v.scanner_tool, false)
				apply_sit_pose(skel, str(seat["pose"]), float(seat["pelvis_y"]))
				continue
			m.position = Vector3(seat_pos.x, ground_y + float(seat["clip_height_offset"]), seat_pos.z)
			if bool(v["using_sit_pose"]):
				v["using_sit_pose"] = false
				if ap != null:
					ap.active = true
		else:
			if bool(v["using_sit_pose"]):
				v["using_sit_pose"] = false
				if skel != null:
					var pelvis_idx := skel.find_bone("anim_pelvis")
					if pelvis_idx >= 0:
						skel.set_bone_pose_position(pelvis_idx, skel.get_bone_rest(pelvis_idx).origin)
				if ap != null:
					ap.active = true
					ap.play("idle", CLIP_BLEND)
			m.position = Space.to_3d(p.global_position, terrain.height_at_px(p.global_position))
		if ap != null and not _run_animation(ap):
			continue  # paused: the pose and the pick stay as they are
		_sync_swing(p, motion.swing, delta)
		var swinging := motion.swing.is_active()
		motion.carrying = _carries_pick(p)
		for mi: MeshInstance3D in v.picks:
			mi.visible = swinging or motion.carrying
		_sync_scanner_tool(p, v.scanner_tool, swinging)
		motion.update(m, ap, p.velocity, p.facing, swinging, delta, sitting)


## Keeps the pick in step with the hit under way, or lets the last one play out.
func _sync_swing(p: Player, swing: PickSwing, delta: float) -> void:
	if p.is_swinging():
		var hit_seconds := p.hit_time(world.deposit_at(p.target_cell).type) / GameClock.speed()
		swing.follow(swing.predict(delta / hit_seconds) if world.mirror_mode else p.mine_progress, hit_seconds)
	elif p.velocity.length() > MOVE_SPEED_MIN or p.is_sitting():
		swing.stop()
	else:
		swing.release(delta)


## True when the pick is in the hands between swings: nothing else needs them.
static func _carries_pick(p: Player) -> bool:
	return p.gear.has(Player.CHOP_TOOL) and p.inventory.count(Scanner.ITEM) == 0 \
		and not p.is_sitting() and not p.is_sleeping() and not p.fishing.is_active()


## Freezes `ap` while the game is paused. True while it runs, so the caller may switch clips.
func _run_animation(ap: AnimationPlayer) -> bool:
	var paused := GameClock.is_paused()
	ap.speed_scale = 0.0 if paused else 1.0
	return not paused


## A hovering stand-in for the player's buddy bot: it bobs, bounces for a goal and shivers in a storm.
func _sync_buddy(p: Player) -> void:
	if p.buddy == null:
		if _buddies.has(p):
			(_buddies[p] as Node3D).queue_free()
			_buddies.erase(p)
		return
	if not _buddies.has(p):
		_buddies[p] = _make_buddy()
	var node: Node3D = _buddies[p]
	var bot := p.buddy
	var seconds := GameClock.anim_time  # holds still on pause, like the fishing float
	var excite := BUDDY_HAPPY_BOB if bot.reaction() == "goal" else 1.0
	var bob := sin(seconds * BUDDY_BOB_RATE * excite) * BUDDY_BOB_M * excite
	var shake := sin(seconds * BUDDY_SHIVER_RATE) * BUDDY_SHIVER_M if bot.reaction() == "storm" else 0.0
	var px := bot.global_position
	node.position = Space.to_3d(px, terrain.height_at_px(px) + BUDDY_ALT_M + bob) + Vector3(shake, 0, 0)
	if bot.velocity.length() > MOVE_SPEED_MIN:
		node.rotation.y = atan2(bot.velocity.x, bot.velocity.y)


## A round body with one eye on its +Z face (the front).
func _make_buddy() -> Node3D:
	var root := Node3D.new()
	root.name = "BuddyBot"
	root.add_child(_ball(BUDDY_R_M, BUDDY_BODY))
	var eye := _ball(BUDDY_EYE_R_M, BUDDY_EYE)
	eye.position.z = BUDDY_R_M
	root.add_child(eye)
	add_child(root)
	return root


func _ball(radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	return node


## The float of a player's fishing line: it bobs on the water, and dips under on a bite.
func _sync_float(p: Player) -> void:
	if not _floats.has(p):
		_floats[p] = _make_float()
	var node: MeshInstance3D = _floats[p]
	node.visible = p.fishing.is_active()
	if not node.visible:
		return
	var px := world.center_of(p.fishing.cell)
	var bob := sin(GameClock.anim_time * FLOAT_BOB_RATE) * FLOAT_BOB_M
	var offset := -FLOAT_DIP_M if p.fishing.has_bite() else bob
	node.position = Space.to_3d(px, maxf(terrain.height_at_px(px), 0.0) + FLOAT_Y_M + offset)


func _make_float() -> MeshInstance3D:
	var node := _ball(FLOAT_R_M, FLOAT_COLOR)
	node.name = "FishingFloat"
	add_child(node)
	return node


## One flying model per drone, with a coloured ball for what it carries.
func _sync_drones(delta: float) -> void:
	var turn := DRONE_ROTOR_SPEED * GameClock.scaled(delta)
	for d in _drones.keys():  # untyped: a freed drone can't be assigned to a typed variable
		if not is_instance_valid(d):
			(_drones[d].node as Node3D).queue_free()
			_drones.erase(d)
	for d: Drone in get_tree().get_nodes_in_group("drones"):  # a co-op client also has some without a hub
		if not _drones.has(d):
			var m := ModelLoader.instance(Buildings.DRONE_MODEL)
			m.name = "Drone"
			add_child(m)
			var ball := _ball(CARGO_R_M, Color.WHITE)  # takes the cargo's colour below
			ball.position = Vector3(0, -0.3, 0)
			m.add_child(ball)
			var rotors := m.find_children("anim_rotor_*", "Node3D", true, false)
			_drones[d] = {"node": m, "rotors": rotors, "ball": ball, "cargo_id": "-"}
		var v: Dictionary = _drones[d]
		for rotor: Node3D in v.rotors:
			rotor.rotate_y(turn)
		var n: Node3D = v.node
		n.position = Space.to_3d(d.global_position, terrain.height_at_px(d.global_position) + DRONE_ALT_M)
		var ball: MeshInstance3D = v.ball
		ball.visible = d.cargo > 0
		if d.cargo > 0 and v.cargo_id != d.cargo_id:
			v.cargo_id = d.cargo_id
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Items.item_color(d.cargo_id)
			ball.material_override = mat


## Stand-in wind turbine: a grey tower with a three-blade rotor on an `anim_rotor` node, so `_collect_effects`
## finds it and `spin_speed` turns it like any model.
func _make_turbine() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TURBINE_GREY
	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TURBINE_TOWER_R_M * 0.6
	cyl.bottom_radius = TURBINE_TOWER_R_M
	cyl.height = TURBINE_HEIGHT_M
	tower.mesh = cyl
	tower.material_override = mat
	tower.position.y = TURBINE_HEIGHT_M / 2.0
	root.add_child(tower)
	var rotor := Node3D.new()
	rotor.name = ANIM_PREFIX + "rotor"
	rotor.position.y = TURBINE_HEIGHT_M
	root.add_child(rotor)
	for k in TURBINE_BLADES:
		var angle := k * TAU / TURBINE_BLADES
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TURBINE_BLADE_W_M, TURBINE_BLADE_T_M, TURBINE_BLADE_M)
		blade.mesh = bm
		blade.material_override = mat
		blade.rotation.y = angle  # the long side points out from the hub along (sin, cos)
		blade.position = Vector3(sin(angle), 0.0, cos(angle)) * (TURBINE_BLADE_M / 2.0)
		rotor.add_child(blade)
	return root


## A square outline on the ground while a player targets a drone hub, showing how far its drones reach.
func _sync_rings() -> void:
	var targeted := {}
	for p: Player in _players:
		if is_instance_valid(p):
			var b := world.building_at(p.target_cell)
			if b != null and "drones" in b:
				targeted[b] = true
	for b: Building in targeted:
		if not _rings.has(b):
			_rings[b] = _make_ring(b)
	for b: Building in _rings:
		(_rings[b] as Node3D).visible = targeted.has(b) and not GameSession.photo_open


func _make_ring(hub: Building) -> Node3D:
	var root := Node3D.new()
	root.name = "HubRange"
	add_child(root)
	var half: float = (hub.RADIUS + 0.5) * World.TILE * Space.PX_TO_M
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.9, 1.0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var centre := Space.to_3d(hub.global_position, terrain.height_at_px(hub.global_position) + RING_Y_M)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var along: bool = side.x == 0.0
		bm.size = Vector3(half * 2.0 if along else RING_W_M, RING_W_M, RING_W_M if along else half * 2.0)
		strip.mesh = bm
		strip.material_override = mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.position = centre + side * half
		root.add_child(strip)
	return root


## Stopgap handheld scanner device until the Codex set A model lands: slate housing, glowing sonar screen,
## twin sensor prongs and a front lens ring that shifts to crystal blue once upgraded with a focus lens.
func _make_scanner_device() -> Dictionary:
	var root := Node3D.new()
	root.name = "StopgapScanner"
	root.position = SCANNER_POS
	root.rotation.x = SCANNER_TILT
	root.visible = false
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = SCANNER_BODY_COLOR
	body_mat.roughness = SCANNER_BODY_ROUGHNESS
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = SCANNER_BODY_SIZE
	body.mesh = bm
	body.material_override = body_mat
	root.add_child(body)

	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = SCANNER_SCREEN_COLOR
	screen_mat.emission_enabled = true
	screen_mat.emission = SCANNER_SCREEN_COLOR
	screen_mat.emission_energy_multiplier = SCANNER_EMIT_IDLE
	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = SCANNER_SCREEN_SIZE
	screen.mesh = sm
	screen.position = SCANNER_SCREEN_OFFSET
	screen.material_override = screen_mat
	root.add_child(screen)

	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = SCANNER_SCREEN_COLOR
	lens_mat.emission_enabled = true
	lens_mat.emission = SCANNER_SCREEN_COLOR
	lens_mat.emission_energy_multiplier = SCANNER_LENS_EMIT_BASE
	var lens := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = SCANNER_LENS_R_M
	cm.bottom_radius = SCANNER_LENS_R_M
	cm.height = SCANNER_LENS_H_M
	lens.mesh = cm
	lens.rotation.x = PI * 0.5
	lens.position = SCANNER_LENS_OFFSET
	lens.material_override = lens_mat
	root.add_child(lens)

	for side in [-1.0, 1.0]:
		var prong := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = SCANNER_PRONG_SIZE
		prong.mesh = pm
		prong.position = Vector3(side * SCANNER_PRONG_OFFSET.x, SCANNER_PRONG_OFFSET.y, SCANNER_PRONG_OFFSET.z)
		prong.rotation.y = -side * SCANNER_PRONG_YAW
		prong.material_override = body_mat
		root.add_child(prong)
	return {"root": root, "screen_mat": screen_mat, "lens_mat": lens_mat}


func _sync_scanner_tool(p: Player, tool: Dictionary, swinging: bool) -> void:
	var root: Node3D = tool.root
	var held := p.inventory.count(Scanner.ITEM) > 0 and not swinging and not p.fishing.is_active()
	root.visible = held
	if not held:
		return
	var active := p.scanner.is_ring_active()
	var screen_mat: StandardMaterial3D = tool.screen_mat
	screen_mat.emission_energy_multiplier = SCANNER_EMIT_ACTIVE if active else SCANNER_EMIT_IDLE
	var lens_col := SCANNER_LENS_COLOR if p.scanner.upgraded else SCANNER_SCREEN_COLOR
	var lens_mat: StandardMaterial3D = tool.lens_mat
	lens_mat.albedo_color = lens_col
	lens_mat.emission = lens_col
	lens_mat.emission_energy_multiplier = SCANNER_LENS_EMIT_ACTIVE if active else (SCANNER_LENS_EMIT_UPGRADED if p.scanner.upgraded else SCANNER_LENS_EMIT_BASE)
