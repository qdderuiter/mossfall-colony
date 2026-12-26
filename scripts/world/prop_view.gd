class_name PropView
extends Node3D
## What grows and lies on the ground: deposits, palms and the grass beside plains rocks as models in one batch per
## chunk, and the other trees as upright sprites. Reads the 2D logic and never changes it.

## The deposit models changed: one appeared, went or swapped to another mesh.
signal props_changed

const SPRITE_SHADE := Color(0.18, 0.2, 0.34)  # sprite tint at night (they are pre-lit, so we dim them by hand)
const TINT_STEP := 0.02  # daylight change that triggers a sprite re-tint
## Models of a harvestable palm, picked per cell: two of each full palm to one pup, so most read as trees.
const PALM_VARIANTS: Array[String] = ["palm_tall", "palm_tall", "palm_leaning", "palm_leaning", "palm_pup"]
const PALM_MODEL := "res://assets/models/trees/%s.glb"  # the file of a PALM_VARIANTS entry
const PALM_PUP_DEPOSIT_SCALE := 2.0  # the pup GLB is 0.38 m high: too small to read as a tree with wood in it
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
const NO_TASK := -1  # WorkerThreadPool hands out task ids from 0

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
var _prop_meshes := {}  # model path -> Mesh (the one mesh of a deposit model, shared by every instance)
var _view_ppm := 0.0  # screen pixels per metre of ground, 0 until a camera was seen (every model stays near)
var _view_fwd := Vector3.FORWARD  # ground direction the camera looks along
var _clump_mesh: ArrayMesh  # shared by every clump, built on first use
var _clump_mats: Array[StandardMaterial3D] = []  # one shared material per colour variant
var _tint := -1.0

static var _ahead_task := NO_TASK  # the WorkerThreadPool task of `load_models_ahead`
static var _ahead_models: Array[Resource] = []  # what that task has read, held until the props have their meshes


## Starts reading every deposit model on a worker thread and returns at once. The `setup` that follows finds them in
## memory: read as the first prop of each kind came by, they took 0.4 s out of the loading screen's frames. One
## thread reads them one after the other, because twenty at once held the screen still for a quarter of a second.
static func load_models_ahead() -> void:
	if _ahead_task != NO_TASK:
		return
	var paths := model_paths()
	_ahead_task = WorkerThreadPool.add_task(func() -> void:
		for path in paths:
			_ahead_models.append(load(path)))


## Every model file a deposit can be drawn with.
static func model_paths() -> PackedStringArray:
	var paths := {}  # path -> true, because PALM_VARIANTS names a model more than once
	for palm in PALM_VARIANTS:
		paths[PALM_MODEL % palm] = true
	for type: String in Items.DEPOSITS:
		if Items.is_tree(type):
			continue  # the palms are in already, and the other trees are sprites
		for variant in Items.VARIANTS:
			var path := Items.model_path(type, variant)
			if ResourceLoader.exists(path):
				paths[path] = true
	return PackedStringArray(paths.keys())


## With `frames` the props are made over several frames, for the loading screen.
func setup(p_world: World, p_terrain: TerrainView, frames: SceneTree = null) -> void:
	world = p_world
	terrain = p_terrain
	name = "PropView"
	_palm_seed = world.gen.seed_value
	_bulk = true
	if _ahead_task != NO_TASK:
		while frames != null and not WorkerThreadPool.is_task_completed(_ahead_task):
			await frames.process_frame  # a model still being read would hold up the first prop that asks for it
		WorkerThreadPool.wait_for_task_completion(_ahead_task)
		_ahead_task = NO_TASK
	if frames == null and WorldReuse.on:
		_reuse_props()
	else:
		var slice_end := FrameBudget.loading_slice_end()
		for c: Vector2i in world.gen.deposits:
			refresh_prop(c)
			# by time, not count: the first prop of each model also loads it
			if frames != null and FrameBudget.passed(slice_end):
				await frames.process_frame
				slice_end = FrameBudget.loading_slice_end()
	_bulk = false
	_flush_chunks()
	_ahead_models.clear()  # `_prop_meshes` holds every mesh in use
	world.deposit_depleted.connect(refresh_prop)
	world.deposit_restored.connect(refresh_prop)
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)


## Takes where the models and clumps stand from an earlier view of the same world (see WorldReuse), or places them. The
## copy is this view's own to change. The sprites are nodes, so every view makes its own.
func _reuse_props() -> void:
	_prop_meshes = WorldReuse.take("prop meshes", [], _read_models, _with_new_materials)
	var placed: Array = WorldReuse.take("props", _prop_inputs(), func() -> Array:
		for c: Vector2i in world.gen.deposits:
			refresh_prop(c)
		return [_models, _clumps, _batch_cells],
		func(kept: Array) -> Array: return kept.duplicate(true))
	_models = placed[0]
	_clumps = placed[1]
	_batch_cells = placed[2]
	for chunk: Vector2i in _batch_cells:
		_dirty_chunks[chunk] = true
	if not _clumps.is_empty() and _clump_mesh == null:
		_build_clump()
	for c: Vector2i in world.gen.deposits:
		if not has_prop(c) and world.building_at(c) == null:
			_refresh_sprite_prop(c, world.sprite_info(c))


## Every deposit model as {path: [mesh, the material of each surface]}. The files stay the same during a run, so
## nothing goes in the key.
func _read_models() -> Dictionary:
	var models := {}
	for path in model_paths():
		var mesh := _prop_mesh(path)
		models[path] = [mesh, range(mesh.get_surface_count()).map(
			func(i: int) -> Material: return mesh.surface_get_material(i).duplicate())]
	return models


## The meshes of `models` by path. Godot shares a mesh between all who draw it, so each view puts new materials on it:
## what an earlier test did to the old ones is gone.
static func _with_new_materials(models: Dictionary) -> Dictionary:
	var meshes := {}
	for path: String in models:
		var mesh: Mesh = models[path][0]
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, (models[path][1][i] as Material).duplicate())
		meshes[path] = mesh
	return meshes


## Everything `refresh_prop` reads for a model or a clump besides constants and the model files. What it reads from now
## on belongs in here too, or a test can get the props of another world.
func _prop_inputs() -> Array:
	var gen := world.gen
	var covered := gen.deposits.keys().filter(func(c: Vector2i) -> bool: return world.building_at(c) != null)
	return [gen.seed_value, gen.grid, hash(gen.regions), hash(gen.deposits), hash(gen.framing_palms), terrain.height_hash(), covered,
		_view_ppm, _view_fwd]


## The sprites are pre-lit, so they get a hand-made night tint. The sun lights the models.
func _process(_delta: float) -> void:
	var light := GameClock.daylight()
	if absf(light - _tint) > TINT_STEP:
		_tint = light
		for s: Sprite3D in _props.values():
			s.modulate = SPRITE_SHADE.lerp(Color.WHITE, light)


func _on_building_changed(b: Building) -> void:
	refresh_prop(b.cell)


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
	var framing: Dictionary = world.gen.framing_palms
	var path: String = PALM_MODEL % framing[cell] if type == "tree_palm" and framing.has(cell) else _model_path_for(cell, type)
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


## The mesh a deposit model draws now (near or far), or null if the cell has none.
func model_mesh(cell: Vector2i) -> Mesh:
	if not _models.has(cell):
		return null
	var far: Mesh = _prop_mesh(_models[cell].far_path) if _models[cell].far else null
	return far if far != null else _prop_mesh(_models[cell].path)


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
		return PALM_MODEL % PALM_VARIANTS[pick]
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
		props_changed.emit()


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


## Moves every plant and rock to the tier its size on screen asks for: a metre of ground is `px_per_m` pixels and the
## camera looks along `forward`.
func set_view(px_per_m: float, forward: Vector3) -> void:
	var turned := not forward.is_equal_approx(_view_fwd)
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
