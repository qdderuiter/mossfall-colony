class_name MilestoneDecor
extends Node3D
## Draws what the colony's stages (Milestones) add to the settlement: lamps round the crash pod, stone paths to the
## homes, and banners. Only a picture: nothing here is on the map, so it blocks neither building nor walking, and it is
## planned again around whatever is built. The plan follows from the map alone, so co-op clients need no message for it.

const LAMP_MODEL := "res://assets/models/buildings/lamp_post.glb"
const LAMP_SCALE := 0.75  # smaller than a lamp post the player builds, which can be demolished and these can't
const LAMP_COUNT := 8
const LAMP_RING := 5.0  # cells from the crash pod
const BANNER_COUNT := 4
const BANNER_RING := 3.6  # cells from the crash pod, inside the lamps
const SPOT_SEARCH := 2  # cells a lamp or banner may stand from its place on the ring; else it is left out
const PATH_REACH := 20  # cells from the crash pod to a home that still gets a path (inside Colony.PATH_WINDOW)

const PAVERS_PER_SIDE := 2  # a path cell holds this many flagstones each way
const PAVER_RADIUS_M := 0.38
const PAVER_HEIGHT_M := 0.1
const PAVER_LIFT_M := 0.035  # how far a stone's top is above the ground
const PAVER_EDGES := 7
const PAVER_SHIFT_M := 0.08  # most a stone lies off its place, so the rows are not ruled
const PAVER_SIZES := Vector2(0.78, 1.05)  # smallest and largest, relative to PAVER_RADIUS_M
const PAVER_DARK := Color(0.50, 0.46, 0.41)
const PAVER_LIGHT := Color(0.71, 0.66, 0.57)

const POLE_HEIGHT_M := 2.2  # a little under the crash pod's own banner
const POLE_RADIUS_M := 0.035
const POLE_COLOR := Color(0.58, 0.62, 0.66)
const CLOTH_SIZE_M := Vector2(0.66, 1.0)
const CLOTH_DROP_M := 0.1  # from the top of the pole to the cloth
const CLOTH_GLOW := 0.3  # keeps the flag readable after dark

const NOTHING := {"lamps": [], "paths": [], "banners": []}

var world: World
var terrain: TerrainView
var meadow: MeadowScatter  # keeps its grass off the paths
var _plan := NOTHING  # decor kind -> the cells it stands on
var _stale := true  # the map or the stage changed since the plan was made
var _restyle := false  # the colony's colours changed: same plan, new look
var _lantern: StandardMaterial3D  # shared by every lamp
var _lantern_energy := 1.0  # of the model's own material


func setup(p_world: World, p_terrain: TerrainView, p_meadow: MeadowScatter = null) -> void:
	name = "MilestoneDecor"
	world = p_world
	terrain = p_terrain
	meadow = p_meadow
	world.colony.milestones.changed.connect(_mark_stale)
	for placed: Signal in [world.building_placed, world.building_removed, world.building_upgraded]:
		placed.connect(_mark_stale.unbind(1))
	for grown: Signal in [world.deposit_restored, world.forestry.changed]:
		grown.connect(_mark_stale.unbind(1))
	world.colony_identity_changed.connect(func() -> void: _restyle = true)


## The cells `decor` ("lamps", "paths" or "banners") stands on now.
func cells_of(decor: String) -> Array:
	return _plan[decor]


func _process(_delta: float) -> void:
	refresh()
	if _lantern != null:
		_lantern.emission_energy_multiplier = _lantern_energy * _lamp_glow()


## Plans again when something changed, and redraws when that gives another plan.
func refresh() -> void:
	if not _stale and not _restyle:
		return
	var plan := _make_plan() if _stale else _plan
	_stale = false
	if plan != _plan or _restyle:
		_restyle = false
		_plan = plan
		_draw_plan()


func _mark_stale() -> void:
	_stale = true


# --- Planning -----------------------------------------------------------------

func _make_plan() -> Dictionary:
	var milestones := world.colony.milestones
	var pod := world.find_building("crash_pod")
	if milestones.stage == 0 or pod == null:
		return NOTHING
	var paths := _plan_paths(pod)
	var taken := {}  # from the first stage on lamps keep off the later paths, so they need not move for them
	for c in paths:
		taken[c] = true
	var lamps := _ring(pod.cell, LAMP_COUNT, LAMP_RING, taken)
	var banners := _ring(pod.cell, BANNER_COUNT, BANNER_RING, taken)
	return {"lamps": lamps if milestones.has_decor("lamps") else [], "paths": paths if milestones.has_decor("paths") else [],
		"banners": banners if milestones.has_decor("banners") else []}


## The cells of the walkways from the crash pod to every home in reach, nearest home first. Each one branches off the
## closest walkway already there.
func _plan_paths(pod: Building) -> Array[Vector2i]:
	var colony := world.colony
	var cells: Array[Vector2i] = [colony.nearest_free(pod.cell + Vector2i.DOWN)]
	for door in _doors(pod.cell):
		var from := cells[0]
		for c in cells:
			if _steps(c, door) < _steps(from, door):
				from = c
		for c in colony.find_path(pod.cell, from, door):
			if not cells.has(c):
				cells.append(c)
	return cells


func _doors(centre: Vector2i) -> Array[Vector2i]:
	var doors: Array[Vector2i] = []
	for b: Building in world.buildings.values():
		if b is Habitat and _steps((b as Habitat).door_cell(), centre) <= PATH_REACH:
			doors.append((b as Habitat).door_cell())
	doors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:  # ties by cell: a client may have built in another order
		return a < b if _steps(a, centre) == _steps(b, centre) else _steps(a, centre) < _steps(b, centre))
	return doors


static func _steps(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## `count` free cells evenly round `centre`. Notes them in `taken` with the cells next to them, so nothing stands in front
## of another. A place with nothing free near it is left out.
func _ring(centre: Vector2i, count: int, radius: float, taken: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in count:
		var at := Vector2.from_angle((i + 0.5) * TAU / count) * radius
		var spot := _free_spot(centre + Vector2i(at.round()), taken)
		if spot != Settler.NO_CELL:
			out.append(spot)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					taken[spot + Vector2i(dx, dy)] = true
	return out


func _free_spot(near: Vector2i, taken: Dictionary) -> Vector2i:
	for r in SPOT_SEARCH + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and not taken.has(c) and _is_bare(c):
					return c
	return Settler.NO_CELL


## Open ground with nothing to pick, find or grow on it that a lamp would hide.
func _is_bare(c: Vector2i) -> bool:
	return world.colony.is_open(c) and not world.forestry.saplings.has(c) and not world.forage.plants.has(c) \
		and not world.finds.spots.has(c) and not world.poi.spots.has(c)


# --- Drawing ------------------------------------------------------------------

func _draw_plan() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_lantern = null
	for c: Vector2i in _plan.lamps:
		_stand(_make_lamp(), c)
	if not (_plan.banners as Array).is_empty():
		var cloth := _cloth_material()
		for c: Vector2i in _plan.banners:
			_stand(_make_banner(cloth), c)
	if not (_plan.paths as Array).is_empty():
		add_child(_make_pavers(_plan.paths))
	if meadow != null:
		meadow.set_paved(_plan.paths)


func _stand(model: Node3D, cell: Vector2i) -> void:
	add_child(model)
	var px := world.center_of(cell)
	model.position = Space.to_3d(px, terrain.height_at_px(px))


func _colony_color() -> Color:
	return ColonyIdentity.palette_at(world.colony_palette)["secondary"]  # the bright one, so it shows on a thin post


func _make_lamp() -> Node3D:
	var lamp := ModelLoader.instance(LAMP_MODEL)
	lamp.scale = Vector3.ONE * LAMP_SCALE
	ModelLoader.paint_materials(lamp, _colony_color())
	for mi in ModelLoader.mesh_instances(lamp):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null or mat.resource_name != Decor.LAMP_MATERIAL:
				continue
			if _lantern == null:
				_lantern = mat.duplicate() as StandardMaterial3D
				_lantern_energy = mat.emission_energy_multiplier
			mi.set_surface_override_material(i, _lantern)
	return lamp


## Lit at the same hour, and as brightly, as the lamp posts the player builds.
static func _lamp_glow() -> float:
	return Decor.LAMP_LIT if GameClock.daylight() < Habitat.LIT_BELOW else Decor.LAMP_OFF


func _cloth_material() -> StandardMaterial3D:
	var flag := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = flag
	mat.emission_enabled = true
	mat.emission_texture = flag
	mat.emission_energy_multiplier = CLOTH_GLOW
	return mat


func _make_banner(cloth_mat: StandardMaterial3D) -> Node3D:
	var root := Node3D.new()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = POLE_COLOR
	var pole := MeshInstance3D.new()
	pole.mesh = _rod(POLE_HEIGHT_M, metal)
	pole.position.y = POLE_HEIGHT_M * 0.5
	root.add_child(pole)
	var top := POLE_HEIGHT_M - CLOTH_DROP_M
	var bar := MeshInstance3D.new()
	bar.mesh = _rod(CLOTH_SIZE_M.x, metal)
	bar.position.y = top
	bar.rotation.z = PI * 0.5
	root.add_child(bar)
	var quad := QuadMesh.new()
	quad.size = CLOTH_SIZE_M
	quad.material = cloth_mat
	var cloth := MeshInstance3D.new()
	cloth.mesh = quad
	cloth.position = Vector3(0.0, top - CLOTH_SIZE_M.y * 0.5, POLE_RADIUS_M * 2.0)  # just in front of the pole
	root.add_child(cloth)
	return root


static func _rod(length: float, mat: Material) -> CylinderMesh:
	var rod := CylinderMesh.new()
	rod.top_radius = POLE_RADIUS_M
	rod.bottom_radius = POLE_RADIUS_M
	rod.height = length
	rod.material = mat
	return rod


## Flat stones on every path cell, in one draw call. Size, turn and shade come from the cell, so they never change.
func _make_pavers(cells: Array) -> MultiMeshInstance3D:
	var stone := CylinderMesh.new()
	stone.top_radius = PAVER_RADIUS_M
	stone.bottom_radius = PAVER_RADIUS_M
	stone.height = PAVER_HEIGHT_M
	stone.radial_segments = PAVER_EDGES
	stone.rings = 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true  # like the colours above
	mat.roughness = 0.95
	stone.material = mat
	var stones := MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.use_colors = true
	stones.mesh = stone
	stones.instance_count = cells.size() * PAVERS_PER_SIDE * PAVERS_PER_SIDE
	var n := 0
	for cell: Vector2i in cells:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(cell)
		for iy in PAVERS_PER_SIDE:
			for ix in PAVERS_PER_SIDE:
				var place := (Vector2(ix, iy) + Vector2(0.5, 0.5)) / PAVERS_PER_SIDE - Vector2(0.5, 0.5)
				var shift := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * PAVER_SHIFT_M / Space.CELL_M
				var px := world.center_of(cell) + (place + shift) * World.TILE
				var turn := Basis(Vector3.UP, rng.randf() * TAU)
				var size := rng.randf_range(PAVER_SIZES.x, PAVER_SIZES.y)
				var at := Space.to_3d(px, terrain.height_at_px(px) + PAVER_LIFT_M - PAVER_HEIGHT_M * 0.5)
				stones.set_instance_transform(n, Transform3D(turn.scaled(Vector3(size, 1.0, size)), at))
				stones.set_instance_color(n, PAVER_DARK.lerp(PAVER_LIGHT, rng.randf()))
				n += 1
	var out := MultiMeshInstance3D.new()
	out.multimesh = stones
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # they lie flat
	return out
