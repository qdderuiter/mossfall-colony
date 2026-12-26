class_name World
extends Node2D
## Builds the map from WorldGen data and answers questions about it
## (what is at this cell, mine this deposit, can I collect water here).
## This is game logic only (it lives in the hidden 2D Logic layer); TerrainView and StopgapViews draw it in 3D.

## One hit on a deposit dropped `item_id` (the colony log counts what the players gather).
signal deposit_mined(cell: Vector2i, item_id: String)
## The same hit gave `count` more of `item_id`, because the deposit is a rare vein.
signal vein_bonus(cell: Vector2i, item_id: String, count: int)
## A hit landed on the deposit at `cell`, still there while this is emitted. For the views: unlike `deposit_mined`
## a co-op client emits it too, when the host reports the hit.
signal deposit_struck(cell: Vector2i, item_id: String)
## A player picked up `count` of `item_id` (drives the pickup chime and floating "+N Item" numbers).
signal item_picked_up(player: Player, item_id: String, count: int)
signal deposit_depleted(cell: Vector2i)
## A deposit was put back or changed by loading a save.
signal deposit_restored(cell: Vector2i)
signal building_placed(b: Building)
signal building_removed(b: Building)
signal building_upgrading(b: Building)  # about to grow: it still has its old id and footprint
signal building_upgraded(b: Building)
signal building_painted(b: Building)
signal item_seen(item: String)
## A species was caught for the first time (hook for a field journal).
signal fish_discovered(item: String)
## A wild plant was picked by hand (hook for a field journal).
signal plant_foraged(item: String)
## A hidden find was collected: `kind` is its Finds kind id (hook for the journal #202 and medals).
signal find_collected(kind: String)
## A machine finished a batch: `n` of `item` went to its output.
signal item_made(item: String, n: int)
## Something happened that the colony log may be waiting for (see GoalTracker.note).
signal goal_event(event: String, n: int)
## A weather event (see Weather.EVENTS) began or ran its course.
signal weather_started(id: String)
signal weather_ended(id: String)
signal meteor_landed(cell: Vector2i)  # a fall is over: the deposit and its crater are there
signal craters_changed
## A colony log goal was finished (not while an old save is loaded).
signal goal_finished
## A deposit was pinged by a scan. Hook for the scanner pulse (#223) to emit.
signal scanned(cell: Vector2i)
## The colony's name or flag changed (#245).
signal colony_identity_changed

## When a part's `from_save` runs: before the save's buildings are placed, or after.
enum Phase { BEFORE_BUILDINGS, AFTER_BUILDINGS }
## When `build` calls a part's `setup`: before the map is filled, or in `_fill_map`, which may run on a worker thread.
enum Setup { BEFORE_MAP, ON_WORKER }
## Where a part's `update` runs each frame: in every world, before the power, or not in a client mirror, after the power.
enum Tick { EVERYWHERE, ON_HOST }
## The seconds that `update` gets: real ones, or game ones, which follow the game speed and stop with a pause.
enum Clock { REAL, GAME }
## What a part's `build_error` is asked for: a new building, or one that grows into its next tier.
enum Build { PLACE, UPGRADE }

const TILE := 64
const SOLID_LAYER := 1  # collision layer bit of what stops everyone: water, rocks and buildings
const SOFT_LAYER := 4  # trees and bio plants: they stop people on foot, a rover drives over them (2 is settlers)
const WATER_SOURCE := 0
const SAVE_VERSION := 6  # format of `snapshot` (1 had no deposits and pickups, 2 no weather tally, 3 no meteor deposits, 4 one shared power grid, 5 no meteor craters); older versions still load
const METEOR_TYPES: Array[String] = ["crystal", "gold", "uranium"]  # the rare minerals a meteor can leave
const METEOR_CRYSTAL_CHANCE := 0.50  # chance a depleted meteor deposit drops a tuning crystal (#243)
const CRYSTAL_DROP_CHANCE := 0.12  # chance a depleted highlands crystal deposit drops a tuning crystal (#243)
const VENT_HINT := "A vent steams there"
const RARE_VEIN_BONUS := 1  # extra items per hit on a sparkling vein
const GIFT_SPREAD := 28.0  # px between gifted pickups that did not fit in the pod
const METEOR_RADIUS_MIN := 5  # cells from the colony centre
const METEOR_RADIUS_MAX := 9
const METEOR_TRIES := 60  # random spots tried before scanning the rings
const METEOR_FALL_SECONDS := 2.0  # real time from first sight to impact, so it can be seen at any game speed
const NEIGHBOURS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
## Deposits and trees are Blender renders (tools/blender/resource_sprites.py),
## drawn at the colonist's scale. Trees: render pixels x 0.4 = world pixels.
## Deposits are rendered at 2x for surface detail: render pixels x 0.2.
const RES_SCALE := 0.4
const RES_TILE := 160  # TILE / RES_SCALE
const DEPOSIT_SCALE := 0.2
const DEPOSIT_TILE := 320  # TILE / DEPOSIT_SCALE
const DEPOSIT_SHEET := preload("res://assets/resources/deposits.png")
const TREE_SHEET := preload("res://assets/resources/trees.png")
const DEPOSIT_CELL := Vector2i(448, 512)
const DEPOSIT_ANCHOR := Vector2i(224, 392)  # ground point under the deposit, in its cell
const TREE_CELL := Vector2i(448, 640)
const TREE_ANCHOR := Vector2i(224, 560)
const LONG_AGO_HOUR := -1000.0  # an absolute hour well before any run starts, for what an older save does not date
const GROUND_DROP := 20  # tree render px the ground point sits below the cell centre
const DEPOSIT_GROUND_DROP := 40  # same for deposit render px (2x)
## Sub-cell offsets in world px, indexed by a deposit's `jitter`, so sprites never line up on the grid.
const JITTERS: Array[Vector2] = [Vector2(0, 0), Vector2(9, -4), Vector2(-10, 3), Vector2(5, 7),
	Vector2(-6, -7), Vector2(11, 5), Vector2(-3, 8), Vector2(7, -8)]

## The folders that are searched for world parts. The script of a part declares one row, `const WORLD_PART := {...}`:
## - key: its name for `part`, and its key in the save
## - setup (optional): [a Setup, its place in that group]; without it nothing calls the part's `setup`. A part ON_WORKER
##   must not touch the scene tree
## - tick (optional): [a Tick, its place in that group, a Clock]; without it nothing calls the part's `update(delta)`
## - blocks (optional): [its place among the parts asked for Build.PLACE, the same for Build.UPGRADE]; without it nothing
##   calls the part's `build_error(cell, rule)`, which says why no building with that place rule can stand on `cell`, or ""
## A row with a phase puts the part in the save through `to_save` and `from_save`; `snapshot` and `restore` name the colony
## and the sky drops themselves. The rest of such a row is for `snapshot`, `restore` and SnapshotShape:
## - phase (optional): a Phase
## - order: a number that places it among the parts of its phase
## - default: what `from_save` gets when a save has no such key
## - shape: what SnapshotShape asks of the saved value
## - saved_if (optional): a property of the part; the key is left out of the save while it is false
## - after_load (optional): a method of the part, called right after its `from_save`
## A new part needs no field here: its script has `static func of(world: World)`, which returns `world.part(key)`.
static var part_roots: PackedStringArray = ["res://scripts/buildings", "res://scripts/core", "res://scripts/features",
	"res://scripts/npc", "res://scripts/world"]

@export var objects_parent: Node2D  # y-sorted node shared with players

## A client mirror draws host state without advancing the colony or writing saves.
var mirror_mode: bool = false
var requests: Requests  # a co-op client's line to its host; null when this game runs the colony itself
var gen: WorldGen
var terrain: TileMapLayer
var terrain_view: TerrainView
var deposit_layer: TileMapLayer
var tree_layer: TileMapLayer
var _deposit_source_id := 0
var _tree_source_id := 1
var buildings := {}  # anchor Vector2i -> Building (each building once)
var _storages: Array[Building] = []  # cache for storages()
var _storages_stale := true
var _occupied := {}  # every covered Vector2i -> Building
var _pristine := {}  # Vector2i -> deposit dictionary as generated, to tell what a save changed
var restore_count := 0  # how many times a save was loaded into this world
var _drilled := {}  # Vector2i -> the deposit dictionary a building replaced, restored on removal
var _variant_rank := {}  # type -> sheet rows ordered small, medium, big (by sprite area)
var power := PowerGrid.new()
var weather_seen := {}  # event id -> how many times it ran its course (saved)
var weather_dialog_seen := {}  # "event_id:day:phase" -> true, shown EventDialog keys (saved)
var _weather_active: Array[String] = []
var _comet_rewarded := -1  # start hour of the last comet whose crystals fell (saved)
var _rain_hour := -1  # last whole game hour whose rain has been delivered; -1 = not looked yet
var _meteors := {}  # cell -> true for the meteor deposits that fell this run (saved)
var craters := {}  # cell -> salt (start hour of the shower) for every meteor impact (saved)
var _falling := {}  # {cell, type, jitter, salt, left} while a meteor is in the air (not saved: it falls again)
var _parts := _make_parts()  # key -> the world part; above the fields that read it
var _ticking := {Tick.EVERYWHERE: _parts_of(tick_keys(Tick.EVERYWHERE)), Tick.ON_HOST: _parts_of(tick_keys(Tick.ON_HOST))}
var _blocking := {Build.PLACE: _parts_of(block_keys(Build.PLACE)), Build.UPGRADE: _parts_of(block_keys(Build.UPGRADE))}
var colony: Colony = part("colony")
var sky_drops: SkyDrops = part("sky_drops")  # what fell from the sky and is still there to collect (saved)
var trade: Trade = part("trade")  # the orbital trade ship's offers and what was bought
var charter: Charter = part("charter")  # the colony's permanent bonus, "" until it is chosen (saved)
var logistics := Logistics.new()
var forage: Forage = part("forage")  # wild plants to pick by hand
var finds: Finds = part("finds")  # hidden glyph stones, bottles and crystals to collect (saved as the collected ones)
var poi: Poi = part("poi")  # wrecks, ruins and the grotto (saved as the seen and opened flags)
var vents: Vents = part("vents")  # geothermal vents (saved as the seen flags; none in older saves)
var survey_map: SurveyMap = part("survey_map")  # the case that holds the map (saved; older saves have the map)
var forestry: Forestry = part("forestry")  # saplings, stumps and the trees grown from them
var roads: Roads = part("roads")  # road cells (saved)
var machine_sparkle := MachineSparkle.new(self)  # picks the machine that asks for a tap
var haul: HaulRoutes = part("trucks")  # depot pairs and their trucks (saved)
var fauna: Fauna = part("fauna")  # wild animals (home cells and trust are saved)
var daily: DailyTasks = part("daily")  # the bulletin board's tasks and streak (saved with the snapshot)
var letters: Letters = part("letters")  # daily orbital postcards and gift claims (saved with the snapshot)
var sleep: NightSleep  # the night being slept through, set by main.gd; null in a bare world
var stats: Stats  # production and power statistics, set by main.gd (saved with the snapshot)
var goals: GoalTracker  # the colony log, set by main.gd (saved with the snapshot)
var caught_fish := {}  # fish item -> true, once caught (saved; the journal's fish entries)
var prospected := {}  # cell -> deposit type, the deposits prospectors have marked
var seen_items := {}  # item -> true, once the colony has held or made it (unlocks recipes and buildings)
var first_built := {}  # building id -> the absolute hour its first one went up (saved; settlers talk about new ones)
var colony_name: String = ColonyIdentity.DEFAULT_NAME
var colony_emblem: int = 0
var colony_palette: int = 0


func build(p_gen: WorldGen, prepared_view: TerrainView = null, frames: SceneTree = null) -> void:
	gen = p_gen
	Weather.world_seed = gen.seed_value
	Weather.called = Weather.new_run_calls.duplicate()
	_set_up_parts(Setup.BEFORE_MAP)
	BootClock.step("world parts")
	await _build_water_collision(frames)
	BootClock.step("water collision")
	terrain_view = prepared_view  # a Node3D: the 3D scene (main.gd) adds it
	if terrain_view == null:
		terrain_view = TerrainView.new()
		terrain_view.setup(gen)

	await FrameBudget.off_main(_rank_sheet_rows, frames)  # the tiles below ask for the ranks
	BootClock.step("sheet ranks")

	deposit_layer = _make_resource_layer("Deposits", DEPOSIT_SCALE, _make_deposit_tileset())
	tree_layer = _make_resource_layer("Trees", RES_SCALE, _make_tree_tileset())
	BootClock.step("deposit and tree tilesets")

	for c in gen.deposits:
		_set_deposit_tile(c)
	_pristine = gen.deposits.duplicate(true)
	BootClock.step("deposit tiles")
	if frames != null:
		await frames.process_frame  # the tile layers above get their frame first
	await FrameBudget.off_main(_fill_map, frames)
	BootClock.step("plants, finds, sites, vents and animals")


## Orders the pictures of every deposit type by size, for `_variant_for`.
func _rank_sheet_rows() -> void:
	_variant_rank.clear()
	# read here, once each: a sheet comes back from the graphics card, and fetching it per type cost 0.3 s
	var tree_pixels := TREE_SHEET.get_image()
	var deposit_pixels := DEPOSIT_SHEET.get_image()
	for type in Items.DEPOSITS:
		var tree := Items.is_tree(type)
		_variant_rank[type] = _rank_variants(tree_pixels if tree else deposit_pixels, \
			TREE_CELL if tree else DEPOSIT_CELL, (Items.TREE_SHEET if tree else Items.DEPOSIT_SHEET).find(type))


## Decides where the wild plants, finds, sites, vents and animals of the map are. Each step reads the whole map and
## none touches the scene tree, so `build` may run this on a worker thread.
func _fill_map() -> void:
	_set_up_parts(Setup.ON_WORKER)


func _set_up_parts(group: Setup) -> void:
	for key in setup_keys(group):
		part(key).setup(self)


func _exit_tree() -> void:
	if terrain_view != null and terrain_view.get_parent() == null:
		terrain_view.free()


func cell_of(world_pos: Vector2) -> Vector2i:
	return terrain.local_to_map(terrain.to_local(world_pos))


func center_of(cell: Vector2i) -> Vector2:
	return terrain.to_global(terrain.map_to_local(cell))


## Everything a 3D view needs to draw the deposit or tree at `cell` as a sprite (stop-gap until the models):
## the sheet texture, the cell's region in it, the ground point in that region, the world px per sheet px
## and how far (sheet px) that ground point sits below the cell centre. Empty if nothing is there.
func sprite_info(cell: Vector2i) -> Dictionary:
	var d: Dictionary = gen.deposits.get(cell, {})
	if d.is_empty():
		return {}
	var tree := Items.is_tree(d.type)
	var size := TREE_CELL if tree else DEPOSIT_CELL
	var col := (Items.TREE_SHEET if tree else Items.DEPOSIT_SHEET).find(d.type)
	var row := _variant_for(d.type, cell, d.size)
	return {
		"texture": TREE_SHEET if tree else DEPOSIT_SHEET,
		"region": Rect2(col * size.x, row * size.y, size.x, size.y),
		"anchor": Vector2(TREE_ANCHOR if tree else DEPOSIT_ANCHOR),
		"scale": RES_SCALE if tree else DEPOSIT_SCALE,
		"drop": GROUND_DROP if tree else DEPOSIT_GROUND_DROP,
		"jitter": JITTERS[d.jitter],
	}


func map_rect() -> Rect2:
	return Rect2(global_position, Vector2.ONE * gen.grid * TILE)


func deposit_at(cell: Vector2i) -> Dictionary:
	return gen.deposits.get(cell, {})


func is_water(cell: Vector2i) -> bool:
	return gen.is_water(cell)


## Water with land on at least one of its four sides: the only cells a fishing line can be cast into.
func is_water_edge(cell: Vector2i) -> bool:
	return gen.in_bounds(cell) and gen.is_water(cell) \
		and NEIGHBOURS.any(func(d: Vector2i) -> bool: return not gen.is_water(cell + d))


## Records a catch; only the first of each species is announced.
func discover_fish(item: String) -> void:
	if not caught_fish.has(item):
		caught_fish[item] = true
		fish_discovered.emit(item)


## Name tag of the deposit at `cell`, e.g. "Iron deposit (rich)". Trees have no purity.
func deposit_label(cell: Vector2i) -> String:
	var type: String = gen.deposits[cell].type
	if Items.is_tree(type):
		return Items.deposit_name(type)
	var traits := gen.purity_at(cell) + (", sparkling" if is_rare_vein(cell) else "")
	return "%s (%s)" % [Items.deposit_name(type), traits]


## Is the deposit at `cell` one of the map's sparkling veins? Not once a meteor or a tree stands there instead.
func is_rare_vein(cell: Vector2i) -> bool:
	var d := deposit_at(cell)
	return gen.rare_veins.has(cell) and not d.is_empty() and not d.get("meteor", false) and not Items.is_tree(d.type)


## Items the next hit on the deposit at `cell` drops.
func hit_yield(cell: Vector2i) -> int:
	return 1 + (RARE_VEIN_BONUS if is_rare_vein(cell) else 0)


## One hit on a deposit. Returns the item it drops (`hit_yield` of them, asked before the hit), or "" if nothing is there.
func hit_deposit(cell: Vector2i) -> String:
	var d: Dictionary = gen.deposits.get(cell, {})
	if d.is_empty():
		return ""
	var item: String = Items.DEPOSITS[d.type].item
	deposit_struck.emit(cell, item)
	d.hits -= 1
	if not mirror_mode:
		deposit_mined.emit(cell, item)
		if is_rare_vein(cell):
			vein_bonus.emit(cell, item, RARE_VEIN_BONUS)
	if d.hits <= 0:
		gen.deposits.erase(cell)
		_erase_resource(cell)
		terrain_view.update_deposit(cell)
		if not mirror_mode and d.get("meteor", false):
			goal_event.emit("meteor_mined", 1)
		if not mirror_mode and Items.is_tree(d.type):
			forestry.fell(cell)
		deposit_depleted.emit(cell)
	return item


## Rolls a tuning crystal drop when a meteor or highlands crystal deposit is mined out (#243).
func roll_tuning_crystal(is_meteor: bool, is_crystal: bool) -> String:
	var chance := METEOR_CRYSTAL_CHANCE if is_meteor else (CRYSTAL_DROP_CHANCE if is_crystal else 0.0)
	if chance <= 0.0 or randf() >= chance:
		return ""
	return Items.CRYSTALS[randi() % Items.CRYSTALS.size()]


## The deposit at `cell`, also when a building covers it; {} when there is none.
func deposit_under(cell: Vector2i) -> Dictionary:
	return gen.deposits.get(cell, _drilled.get(cell, {}))


## Everything the host can change about `cell`; a client mirror takes it in with `mirror_cell`.
func cell_state(cell: Vector2i) -> Dictionary:
	return {"deposit": deposit_under(cell), "sapling": forestry.saplings.get(cell), "stump": forestry.stumps.get(cell),
		"planted": forestry.planted.has(cell), "regrow_at": forage.regrow_at(cell), "found": finds.is_collected(cell),
		"poi_seen": poi.is_seen(cell), "poi_opened": poi.is_opened(cell),
		"crater": craters.get(cell), "road": roads.has(cell)}


func mirror_cell(cell: Vector2i, state: Dictionary) -> void:
	_mirror_deposit(cell, state.deposit)
	forestry.mirror_cell(cell, state.sapling, state.stump, state.planted)
	forage.mirror_cell(cell, state.regrow_at)
	finds.mirror_cell(cell, state.found)
	poi.mirror_cell(cell, state.poi_seen, state.poi_opened)
	roads.mirror_cell(cell, state.road)
	if state.crater != null and not craters.has(cell):
		craters[cell] = state.crater
		craters_changed.emit()
		meteor_landed.emit(cell)


func _mirror_deposit(cell: Vector2i, d: Dictionary) -> void:
	# A cell the host drills still reports its deposit, so a building here that disagrees is one the host removed.
	if building_at(cell) != null and d.is_empty() == _drilled.has(cell):
		remove_building(cell)
	if _drilled.has(cell):
		_drilled[cell] = d.duplicate()
		return
	_show_mirrored_hit(cell, d)
	if d.is_empty():
		if gen.deposits.erase(cell):
			_erase_resource(cell)
			terrain_view.update_deposit(cell)
			deposit_depleted.emit(cell)
	else:
		var old: Dictionary = gen.deposits.get(cell, {})
		gen.deposits[cell] = d.duplicate()
		if d.get("meteor", false):
			_meteors[cell] = true
		if d.get("meteor", false) or Items.is_tree(d.type):
			gen.purity.erase(cell)  # as in `grow_tree` and `_put_meteor`
		if old.get("type") != d.type:
			_set_deposit_tile(cell)
			terrain_view.update_deposit(cell)
			deposit_restored.emit(cell)


## The host only sends what a deposit has become, so a client sees a hit as the same deposit with fewer hits left.
func _show_mirrored_hit(cell: Vector2i, now: Dictionary) -> void:
	var old := deposit_at(cell)
	if old.is_empty():
		return
	var last_hit: bool = now.is_empty() and old.hits == 1  # more hits left: it was removed, not mined out
	var one_of_many: bool = now.get("type") == old.type and int(now.get("hits", 0)) < int(old.hits)
	if last_hit or one_of_many:
		deposit_struck.emit(cell, Items.DEPOSITS[old.type].item)


## Stands a tree of `type` on `cell` (grown from a sapling, or loaded).
func grow_tree(cell: Vector2i, type: String, hits: int) -> void:
	gen.deposits[cell] = {"type": type, "hits": hits, "size": 1, "jitter": 0}
	gen.purity.erase(cell)  # trees have none, whatever was mined out here before
	_set_deposit_tile(cell)
	terrain_view.update_deposit(cell)
	deposit_restored.emit(cell)


func remove_tree(cell: Vector2i) -> void:
	if gen.deposits.erase(cell):
		_erase_resource(cell)
		terrain_view.update_deposit(cell)
		deposit_restored.emit(cell)


func _process(delta: float) -> void:
	_track_fall(delta)
	_tick_parts(Tick.EVERYWHERE, delta)
	if not mirror_mode:
		power.update(buildings.values(), GameClock.scaled(delta))
		machine_sparkle.update(GameClock.scaled(delta))
		_tick_parts(Tick.ON_HOST, delta)
		_track_weather()
		_track_rain()
	_see_sites()
	if terrain_view:
		var light := GameClock.daylight()
		terrain_view.set_daylight(light)
		terrain_view.set_season_tint(Seasons.tint_now())


func _tick_parts(group: Tick, delta: float) -> void:
	for ticking: RefCounted in _ticking[group]:
		var clock: Clock = ticking.WORLD_PART.tick[2]
		ticking.update(GameClock.scaled(delta) if clock == Clock.GAME else delta)  # a part before it may change the speed


func _parts_of(keys: Array[String]) -> Array[RefCounted]:
	var parts: Array[RefCounted] = []
	parts.assign(keys.map(part))
	return parts


## Gifts ({item: count}, goal rewards and festival treats) go into the crash pod, or onto the ground beside it when it is full.
func give_items(items: Dictionary) -> void:
	var pod := find_building("crash_pod")
	for item: String in items:
		var left: int = items[item]
		if pod != null and pod.storage != null:
			left = pod.storage.add(item, left)
		_drop_pickups(item, left, pod.global_position + Vector2(0, TILE) if pod != null else Vector2.ZERO)


## Puts `count` of `item` into the storages nearest to `at`, of those `reaches` says yes to; what none of them takes
## lies there as pickups.
func stow_items(item: String, count: int, at: Vector2, reaches := func(_b: Building) -> bool: return true) -> void:
	var stores := buildings.values().filter(func(b: Building) -> bool: return b.is_storage() and b.accepts_delivery(item) and reaches.call(b))
	stores.sort_custom(func(a: Building, b: Building) -> bool:
		return at.distance_squared_to(a.global_position) < at.distance_squared_to(b.global_position))
	for b: Building in stores:
		if count > 0:
			count = b.deliver(item, count)
	_drop_pickups(item, count, at)


func _drop_pickups(item: String, count: int, base: Vector2) -> void:
	for i in count:
		_drop_pickup(item, base + Vector2((i % 5 - 2) * GIFT_SPREAD, 0))


## One item lying still on the ground at `at`.
func _drop_pickup(item: String, at: Vector2) -> void:
	pop_pickup(item, at).settle()


## One item that pops out of the ground at `at`.
func pop_pickup(item: String, at: Vector2) -> Pickup:
	var p := preload("res://scripts/world/pickup.gd").new()
	p.world = self
	p.item_id = item
	var parent := objects_parent if objects_parent else self
	parent.add_child(p)
	p.global_position = at
	return p


## Tells the colony log when a weather event starts or ends, and tallies the ones that ended.
func _track_weather() -> void:
	var now := Weather.active_now()
	for id in _weather_active:
		if not id in now:
			weather_seen[id] = int(weather_seen.get(id, 0)) + 1
			weather_ended.emit(id)
	for id in now:
		if not id in _weather_active:
			if id == "meteor_shower":
				_drop_shower_meteor()
			elif id == "comet":
				_drop_comet_crystals()
			if SkyEvents.FALLS.has(id):
				var salt := int(Weather.event_start(Weather.world_seed, id, GameClock.absolute_hours()))
				sky_drops.begin(id, salt, _colony_centre(), _meteor_fits)
			if id in SkyEvents.IDS:
				goal_event.emit(id + "_seen", 1)  # medal hook
			weather_started.emit(id)
	_weather_active = now


## Starts the fall of the shower that is on, unless its meteor already left a crater.
func _drop_shower_meteor() -> void:
	var salt := int(Weather.event_start(Weather.world_seed, "meteor_shower", GameClock.absolute_hours()))
	if not salt in craters.values():
		spawn_meteor(salt)


## The crystals of the comet that is on, unless they already fell.
func _drop_comet_crystals() -> void:
	var salt := int(Weather.event_start(Weather.world_seed, "comet", GameClock.absolute_hours()))
	if salt == _comet_rewarded:
		return
	_comet_rewarded = salt
	for cell: Vector2i in SkyEvents.crystal_cells(gen.seed_value, salt, _colony_centre(), _meteor_fits):
		_drop_pickup(SkyEvents.COMET_ITEM, center_of(cell))


## The cell sky events aim round: the crash pod.
func _colony_centre() -> Vector2i:
	var pod := find_building("crash_pod")
	return pod.cell if pod != null else gen.spawn_cell


## Once per game hour, rain tops up everything that takes water. Not saved: a load starts at its own hour.
func _track_rain() -> void:
	var hour := int(floorf(GameClock.absolute_hours()))
	if _rain_hour >= 0:
		var water := Weather.water_between(Weather.world_seed, _rain_hour, hour)
		if water > 0:
			for b: Building in buildings.values():
				b.rain_refill(water)
	_rain_hour = hour


## Picks the wild plant at `cell`. Returns the item it gives, or "" when there is nothing to pick.
func pick_plant(cell: Vector2i) -> String:
	var item := forage.pick(cell)
	if item != "":
		plant_foraged.emit(item)
	return item


## Collects the hidden find at `cell` once. Returns its kind, or "" when there is nothing to collect.
func collect_find(cell: Vector2i) -> String:
	var kind := finds.collect(cell)
	if kind != "":
		find_collected.emit(kind)
	return kind


func _see_sites() -> void:
	var cells: Array[Vector2i] = []
	for p: Node2D in get_tree().get_nodes_in_group("players"):
		cells.append(cell_of(p.global_position))
	if not mirror_mode:  # a co-op client hears about sites from its host
		poi.see(cells)
	vents.see(cells)


## The whole run as JSON-safe data: seed, time, buildings, what the colony has seen, stored power,
## the settlers, changed deposits, loose pickups and the colony log. Zones and logistics jobs are rebuilt from the
## seed and the buildings, not saved.
func snapshot() -> Dictionary:
	var list: Array[Dictionary] = []
	for b: Building in buildings.values():
		list.append(b.to_save())
	var drops: Array[Dictionary] = []
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("pickups"):
			drops.append(p.to_save())
	var data := {"version": SAVE_VERSION, "seed": gen.seed_value, "gen_version": gen.version, "elapsed": GameClock.elapsed, "buildings": list,
		"rules": GameSession.rules.merged({"map_size": gen.map_size}, true),  # the size rebuilds this map from the seed
		"colony_name": colony_name, "colony_flag": {"emblem": colony_emblem, "palette": colony_palette},
		"seen_items": seen_items.keys(), "first_built": first_built.duplicate(), "power_stored": power.stored, "legacy_shared_grid": power.legacy_shared_grid, "colony": colony.to_save(),
		"purity": not gen.flat_purity,  # saves without this key are from before purity: all normal
		"drone_cargo": _drone_cargo_list(), "deposits": _deposit_changes(), "pickups": drops, "goals": goals.to_save() if goals != null else {},
		"stats": stats.to_save() if stats != null else {},
		"weather": {"seen": weather_seen.duplicate(), "dialog_seen": weather_dialog_seen.keys(), "meteors": _meteor_list(), "craters": _crater_list(), "comet_reward": _comet_rewarded, "called": Weather.called.duplicate(),
			"sky_drops": sky_drops.to_save(), "sky_fallen": sky_drops.fallen.duplicate()},
		"caught_fish": caught_fish.keys(),
		"prospected": prospected.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, prospected[c]])}
	for script in saved_part_scripts():
		var row: Dictionary = script.WORLD_PART
		var saved := part(row.key)
		if not row.has("saved_if") or bool(saved.get(row.saved_if)):
			data[row.key] = saved.to_save()
	return data


static func _part_scripts() -> Array[Script]:
	return DeclaredScripts.with_constant(&"WORLD_PART", part_roots)


## The keys of the parts that are set up in `group`, first to last.
static func setup_keys(group: Setup) -> Array[String]:
	return _keys_in("setup", group)


## The keys of the parts that tick in `group`, first to last.
static func tick_keys(group: Tick) -> Array[String]:
	return _keys_in("tick", group)


## The keys of the parts whose row has a `field` of [group, place, ...] in `group`, by place.
static func _keys_in(field: String, group: int) -> Array[String]:
	var places: Array[Array] = []
	for script in _part_scripts():
		var row: Dictionary = script.WORLD_PART
		if row.has(field) and row[field][0] == group:
			places.append([row[field][1], row.key])
	return _keys_by_place(places)


## The keys of the parts that can block `build`, in the order they are asked.
static func block_keys(build: Build) -> Array[String]:
	var places: Array[Array] = []
	for script in _part_scripts():
		var row: Dictionary = script.WORLD_PART
		if row.has("blocks"):
			places.append([row.blocks[build], row.key])
	return _keys_by_place(places)


## The keys of `places`, a list of [place, key], by place.
static func _keys_by_place(places: Array[Array]) -> Array[String]:
	places.sort()
	var keys: Array[String] = []
	keys.assign(places.map(func(place: Array) -> String: return place[1]))
	return keys


## The scripts of the parts that save themselves, in the order of their keys in a save. Static, because a client
## checks a join snapshot before it has a world.
static func saved_part_scripts() -> Array[Script]:
	var scripts := _part_scripts().filter(func(script: Script) -> bool: return script.WORLD_PART.has("phase"))
	scripts.sort_custom(func(a: Script, b: Script) -> bool: return _part_rank(a) < _part_rank(b))
	return scripts


static func _part_rank(script: Script) -> Array:
	var row: Dictionary = script.WORLD_PART
	return [row.phase, row.order, row.key]


static func _make_parts() -> Dictionary[String, RefCounted]:
	var parts: Dictionary[String, RefCounted] = {}
	for script in _part_scripts():
		var key: String = script.WORLD_PART.key
		assert(not parts.has(key), "two world parts have the key '%s'" % key)
		parts[key] = script.new()
	return parts


## This world's instance of the world part with `key`.
func part(key: String) -> RefCounted:
	return _parts[key]


## Cargo in the air as [hub x, hub y, drone slot, item, count]. Kept out of the hub's own save data, which
## undo and co-op reuse: an undone removal would bring back cargo that already went to storage.
func _drone_cargo_list() -> Array:
	var rows := []
	for b: Building in buildings.values():
		if b is DroneHub:
			var fleet: Array = (b as DroneHub).drones
			for slot in fleet.size():
				var d: Drone = fleet[slot]
				if d.cargo > 0:
					rows.append([b.cell.x, b.cell.y, slot, d.cargo_id, d.cargo])
	return rows


## Puts the saved cargo back into the drones, which then look for a destination (old saves have none).
func _restore_drone_cargo(rows: Array) -> void:
	for row: Array in rows:
		var hub := building_at(Vector2i(int(row[0]), int(row[1]))) as DroneHub
		var slot := int(row[2])
		if hub != null and slot < hub.drones.size() and Items.ITEMS.has(str(row[3])):
			var d: Drone = hub.drones[slot]
			d.cargo_id = str(row[3])
			d.cargo = int(row[4])


func set_colony_identity(p_name: String, p_emblem: int, p_palette: int) -> void:
	var norm := ColonyIdentity.normalize({"name": p_name, "emblem": p_emblem, "palette": p_palette})
	colony_name = str(norm["name"])
	colony_emblem = int(norm["emblem"])
	colony_palette = int(norm["palette"])
	colony_identity_changed.emit()


func colony_identity() -> Dictionary:
	return {"name": colony_name, "emblem": colony_emblem, "palette": colony_palette}


## A meteor starts to fall towards a free cell 5 to 9 cells from the colony centre (the crash pod). The
## rare-mineral deposit and its crater appear when it lands, METEOR_FALL_SECONDS later (`land_meteor`).
## The spot and mineral follow from the world seed and `salt` (the event's start hour), so a run repeats.
## Returns the cell, or (-1, -1) when nothing fits.
func spawn_meteor(salt: int) -> Vector2i:
	var centre := _colony_centre()
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * 7919 + salt
	var type: String = METEOR_TYPES[rng.randi() % METEOR_TYPES.size()]
	var spot := Vector2i(-1, -1)
	for i in METEOR_TRIES:
		var r := rng.randf_range(METEOR_RADIUS_MIN, METEOR_RADIUS_MAX)
		var a := rng.randf() * TAU
		var c := centre + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		if _meteor_fits(c):
			spot = c
			break
	if spot.x < 0:  # crowded or watery: scan the rings in order
		for r in range(METEOR_RADIUS_MIN, gen.grid):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if spot.x < 0 and maxi(absi(dx), absi(dy)) == r and _meteor_fits(centre + Vector2i(dx, dy)):
						spot = centre + Vector2i(dx, dy)
			if spot.x >= 0:
				break
	if spot.x >= 0:
		_falling = {"cell": spot, "type": type, "jitter": rng.randi_range(0, WorldGen.JITTER_COUNT - 1),
			"salt": salt, "left": METEOR_FALL_SECONDS}
	return spot


## The meteor in the air as {cell, progress 0..1}, or {}.
func falling_meteor() -> Dictionary:
	if _falling.is_empty():
		return {}
	return {"cell": _falling.cell, "progress": 1.0 - float(_falling.left) / METEOR_FALL_SECONDS}


## Ends the fall now: the deposit and the crater appear on the target cell.
func land_meteor() -> void:
	if _falling.is_empty():
		return
	var meteor := _falling
	_falling = {}
	var cell: Vector2i = meteor.cell
	if not _meteor_fits(cell):  # built over during the fall: it comes down somewhere else
		spawn_meteor(meteor.salt)
		return
	_put_meteor(cell, meteor.type, Items.DEPOSITS[meteor.type].hits, meteor.jitter)
	craters[cell] = meteor.salt
	craters_changed.emit()
	sky_drops.track_meteor(cell)
	meteor_landed.emit(cell)


## A meteor deposit nobody mined out in time falls to dust; its crater stays.
func crumble_meteor(cell: Vector2i) -> void:
	if not deposit_at(cell).get("meteor", false):
		return
	gen.deposits.erase(cell)
	_erase_resource(cell)
	terrain_view.update_deposit(cell)
	deposit_depleted.emit(cell)


func _track_fall(delta: float) -> void:
	if _falling.is_empty() or GameClock.is_paused():
		return
	_falling.left = maxf(_falling.left - delta, 0.0)
	if _falling.left <= 0.0 and not mirror_mode:  # a client waits for the host's crater
		land_meteor()


## A client mirror shows the host's meteor in the air; `left` 0 means there is none.
func mirror_fall(cell: Vector2i, left: float) -> void:
	_falling = {"cell": cell, "left": left} if left > 0.0 else {}


func _crater_list() -> Array:
	return craters.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, craters[c]])


## Replaces the craters with the saved [x, y, salt] rows (old saves have none) and drops any meteor in the air.
func _restore_craters(list: Array) -> void:
	_falling = {}
	craters.clear()
	for row: Array in list:
		craters[Vector2i(int(row[0]), int(row[1]))] = int(row[2])
	craters_changed.emit()


func _meteor_fits(c: Vector2i) -> bool:
	return gen.in_bounds(c) and not gen.is_water(c) and not gen.deposits.has(c) and not _occupied.has(c) and not _drilled.has(c) \
		and not poi.spots.has(c) and c != survey_map.cell and not vents.covers(c) and not forestry.saplings.has(c) and not sky_drops.drops.has(c)


## Puts one meteor deposit on `c` (a big, rare one) and tells the views.
func _put_meteor(c: Vector2i, type: String, hits: int, jitter: int) -> void:
	gen.deposits[c] = {"type": type, "hits": hits, "size": 2, "jitter": jitter, "meteor": true}
	gen.purity.erase(c)  # a meteor is normal, whatever was mined out here before
	_meteors[c] = true
	forestry.clear_stumps([c])
	_set_deposit_tile(c)
	terrain_view.update_deposit(c)
	deposit_restored.emit(c)


## Meteor deposits that still stand, as [x, y, type, hits, jitter].
func _meteor_list() -> Array:
	var out := []
	for c: Vector2i in _meteors:
		var d: Dictionary = gen.deposits.get(c, {})
		if d.get("meteor", false):
			out.append([c.x, c.y, d.type, d.hits, d.jitter])
	return out


## Replaces the meteor deposits with the saved ones (old saves have none).
func _restore_meteors(list: Array) -> void:
	for c: Vector2i in _meteors.keys():
		if gen.deposits.get(c, {}).get("meteor", false):
			gen.deposits.erase(c)
			_erase_resource(c)
			terrain_view.update_deposit(c)
			deposit_restored.emit(c)
	_meteors.clear()
	for m: Array in list:
		var c := Vector2i(int(m[0]), int(m[1]))
		var type := str(m[2])
		if Items.DEPOSITS.has(type) and not gen.deposits.has(c) and not _occupied.has(c):
			_put_meteor(c, type, int(m[3]), int(m[4]))


## Deposits that differ from the generated map as [x, y, hits] (hits 0 = used up). A deposit under a
## building counts as it was when the building went on.
func _deposit_changes() -> Array:
	var changes := []
	for c: Vector2i in _pristine:
		var now := deposit_under(c)
		var hits: int = 0 if forestry.planted.has(c) else now.get("hits", 0)  # a regrown tree is saved by forestry
		if hits != _pristine[c].hits:
			changes.append([c.x, c.y, hits])
	return changes


## Rebuilds the run from `snapshot` data: removes every building, settler and pickup, then puts the
## saved deposits, buildings and pickups back. Version 1 data has no deposits or pickups and leaves them as they are.
func restore(d: Dictionary) -> void:
	restore_count += 1  # players' undo steps from before the load no longer apply
	if goals != null:
		goals.paused = true  # putting buildings back must not tick goals or pay rewards
	power.defer = true  # networks are worked out once, after every building is back
	gen.flat_purity = not bool(d.get("purity", false))
	var raw_flag: Variant = d.get("colony_flag", {})
	var flag_dict: Dictionary = raw_flag if raw_flag is Dictionary else {}
	var norm_id := ColonyIdentity.normalize({
		"name": d.get("colony_name", ""),
		"emblem": flag_dict.get("emblem", 0),
		"palette": flag_dict.get("palette", 0),
	})
	colony_name = str(norm_id["name"])
	colony_emblem = int(norm_id["emblem"])
	colony_palette = int(norm_id["palette"])
	colony_identity_changed.emit()
	for b: Building in buildings.values().duplicate():
		remove_building(b.cell)
	colony.from_save({})
	seen_items.clear()
	for item: String in d.get("seen_items", []):
		seen_items[item] = true
	caught_fish.clear()  # older saves have none
	for item: String in d.get("caught_fish", []):
		caught_fish[item] = true
	prospected.clear()  # older saves have none
	for p: Array in d.get("prospected", []):
		prospected[Vector2i(int(p[0]), int(p[1]))] = str(p[2])
	GameClock.elapsed = float(d.get("elapsed", 0.0))
	forestry.clear()  # before the deposits: grown trees stand where the generated map may have something else
	if d.has("deposits"):
		_restore_deposits(d.deposits)
	_restore_meteors(d.get("weather", {}).get("meteors", []))
	_restore_craters(d.get("weather", {}).get("craters", []))
	_restore_parts(d, Phase.BEFORE_BUILDINGS)
	for bd: Dictionary in d.get("buildings", []):
		if not Buildings.DEFS.has(str(bd.id)):  # a building removed from the game (the old oxygen generator)
			continue
		var b := place_building(bd.id, Vector2i(int(bd.cell[0]), int(bd.cell[1])), int(bd.rot))
		b.from_save(bd)
	# After the buildings, which noted themselves as new. An older save does not say when they went up: long ago, then.
	if d.has("first_built"):
		first_built = (d.first_built as Dictionary).duplicate()
	else:
		for id: String in first_built:
			first_built[id] = LONG_AGO_HOUR
	_restore_drone_cargo(d.get("drone_cargo", []))
	_restore_parts(d, Phase.AFTER_BUILDINGS)
	power.defer = false
	power.legacy_shared_grid = bool(d.get("legacy_shared_grid", int(d.get("version", 1)) < 5))  # old saves keep one shared grid
	power.rebuild(buildings.values())
	if int(d.get("version", 1)) < 5:
		power.stored = float(d.get("power_stored", 0.0))
	weather_seen.clear()  # version 2 and older saves have no tally
	var saved_seen: Dictionary = d.get("weather", {}).get("seen", {})
	for id: String in saved_seen:
		if Weather.EVENTS.has(id):
			weather_seen[id] = int(saved_seen[id])
	weather_dialog_seen.clear()  # older saves have no dialog_seen list
	var saved_dialog_seen: Array = d.get("weather", {}).get("dialog_seen", [])
	for k: Variant in saved_dialog_seen:
		weather_dialog_seen[str(k)] = true
	_comet_rewarded = int(d.get("weather", {}).get("comet_reward", -1))  # older saves have none
	sky_drops.from_save(d.get("weather", {}))  # older saves have none: their meteor deposits stay
	_rain_hour = -1
	_restore_called(d.get("weather", {}))
	_weather_active = Weather.active_now()  # a save made mid-storm resumes it without a second start
	# A meteor in the air is not saved, so it falls again. Saves without the craters key had theirs land at once.
	if "meteor_shower" in _weather_active and d.get("weather", {}).has("craters"):
		_drop_shower_meteor()
	colony.from_save(d.get("colony", {}))
	if d.has("pickups"):
		_restore_pickups(d.pickups)
	for b: Building in buildings.values():
		if b is DroneHub and not mirror_mode:
			(b as DroneHub).move_old_storage()
	if stats != null:
		stats.from_save(d.get("stats", {}))
	if goals != null:
		goals.paused = false
		goals.from_save(d.get("goals", {}))


## A save from before storms were called (#932) keeps the seed's schedule once it had a dust storm, else it waits for one.
func _restore_called(weather: Dictionary) -> void:
	if weather.has("called"):
		take_called(weather.called)
		return
	Weather.called = {}
	var first := Weather.first_day_of(gen.seed_value, "dust_storm", GameClock.day_number())
	var had_storm := weather_seen.has("dust_storm") \
		or (first > 0 and Weather.start_hour("dust_storm", first) <= GameClock.absolute_hours())
	if not had_storm:
		Weather.called = Weather.new_run_calls.duplicate()


## Takes over the called events of a save or of a co-op host.
func take_called(saved: Dictionary) -> void:
	var calls := {}
	for id: String in saved:
		if Weather.EVENTS.has(id):
			calls[id] = float(saved[id])
	Weather.called = calls


func _restore_parts(d: Dictionary, phase: Phase) -> void:
	for script in saved_part_scripts():
		var row: Dictionary = script.WORLD_PART
		if row.phase != phase:
			continue
		var loaded := part(row.key)
		loaded.from_save(d.get(row.key, row.default))
		if row.has("after_load"):
			loaded.call(row.after_load)


## Sets every deposit to the generated map plus the saved `changes` ([x, y, hits] lists).
func _restore_deposits(changes: Array) -> void:
	var target := {}
	for ch: Array in changes:
		target[Vector2i(int(ch[0]), int(ch[1]))] = int(ch[2])
	for c: Vector2i in _pristine:
		var hits: int = mini(target.get(c, _pristine[c].hits), _pristine[c].hits)  # trees took more hits in older saves
		var had := gen.deposits.has(c)
		if hits <= 0:
			if had:
				gen.deposits.erase(c)
				_erase_resource(c)
				terrain_view.update_deposit(c)
				deposit_restored.emit(c)
			continue
		if not had:
			gen.deposits[c] = _pristine[c].duplicate()
			_set_deposit_tile(c)
			terrain_view.update_deposit(c)
		gen.deposits[c].hits = hits
		if not had:
			deposit_restored.emit(c)


func _restore_pickups(list: Array) -> void:
	for p in get_tree().get_nodes_in_group("pickups"):
		p.queue_free()
		p.remove_from_group("pickups")
	var parent := objects_parent if objects_parent else self
	for pd: Dictionary in list:
		var p := preload("res://scripts/world/pickup.gd").new()
		p.world = self
		p.item_id = str(pd.item)
		p.position = parent.to_local(Vector2(float(pd.x), float(pd.y)))
		parent.add_child(p)
		p.settle()


func find_building(id: String) -> Building:
	for b in buildings.values():
		if b.id == id:
			return b
	return null


## The building covering `cell` (any cell of its footprint), or null.
func building_at(cell: Vector2i) -> Building:
	return _occupied.get(cell)


## Why one more `id` may not stand, counting `coming` of them not placed yet; "" when it may. A reward
## decoration is limited to the copies earned, others to their `max`.
func limit_error(id: String, coming := 0) -> String:
	var reward := Buildings.is_reward(id)
	var limit := colony.wishes.earned(id) if reward else Buildings.max_of(id)
	if limit == 0 and not reward:
		return ""
	if buildings.values().filter(func(b: Building) -> bool: return b.id == id).size() + coming < limit:
		return ""
	return Wishes.EARN_HINT if reward else "Only %d of these can stand" % limit


## Returns "" if the building can go here, otherwise the reason it can't. `anchor` is the top-left cell.
func placement_error(id: String, anchor: Vector2i, rot := 0) -> String:
	if id == Roads.ID:
		return roads.placement_error(anchor)
	var rule := Buildings.place_rule(id)
	var cells := Buildings.footprint(id, anchor, rot)
	for c in cells:
		if not gen.in_bounds(c) or gen.is_water(c):
			return "Can't build on water"
		if _occupied.has(c):
			return "Something is already here"
		var blocked := _part_error(Build.PLACE, c, rule)
		if blocked != "":
			return blocked
	if Buildings.is_unique(id) and find_building(id) != null:
		return "Only one %s" % str(Buildings.def(id).name).to_lower().get_slice(" ", 1)  # "Signal spire" -> "spire"
	var full := limit_error(id)
	if full != "":
		return full
	if not Buildings.is_unlocked(id, seen_items):
		return Buildings.unlock_hint(id, seen_items)
	for c in cells:
		if rule == "deposit":
			if not gen.deposits.has(c):
				return "Place it on a deposit"
			if Items.is_tree(gen.deposits[c].type):
				return "Chop the tree instead"
		elif rule == "zone_vein":
			if gen.deposits.has(c) and Items.is_tree(gen.deposits[c].type):
				return "Chop the tree instead"  # other deposits are covered, not an obstacle
		elif gen.deposits.has(c):
			return "Clear the deposit first"
	var misplaced := _surroundings_error(rule, anchor, cells)
	if misplaced != "":
		return misplaced
	var size := Buildings.size_of(id, rot)
	var rect := Rect2(center_of(anchor) - Vector2.ONE * TILE / 2.0, Vector2(size) * TILE).grow(-2)
	for p in get_tree().get_nodes_in_group("players"):
		if id != Buildings.CABLE and rect.has_point(p.global_position):  # people walk over cables
			return "Step out of the way"
	return ""


## Why a world part lets nothing with this place `rule` be built on `cell`, "" when none objects.
func _part_error(build: Build, cell: Vector2i, rule: String) -> String:
	for blocking: RefCounted in _blocking[build]:
		var error: String = blocking.build_error(cell, rule)
		if error != "":
			return error
	return ""


## What a place `rule` misses on or around `cells`, "" when it is all there.
func _surroundings_error(rule: String, anchor: Vector2i, cells: Array[Vector2i]) -> String:
	if rule == "vent" and not vents.is_vent(anchor):
		return "Place it on a vent"
	if rule == "near_vent" and not vents.near(cells, HotSpring.VENT_REACH_CELLS):
		return HotSpring.NO_VENT_HINT
	if rule == "water_edge" and not cells.any(_touches_water):
		return "Needs water next to it"
	if rule == "zone_vein" and not _one_vein_zone(cells):
		return "Needs a vein zone"
	return ""


## "" if `b` can grow into its `upgrade` tier, else why not. Only the cells it does not cover yet must be free.
func upgrade_error(b: Building) -> String:
	var bigger: String = Buildings.upgrade_of(b.id).to
	var rule := Buildings.place_rule(bigger)
	for c in Buildings.footprint(bigger, b.cell, b.rot):
		if _occupied.get(c) == b:
			continue
		if not gen.in_bounds(c) or gen.is_water(c):
			return "Can't build on water"
		if _occupied.has(c):
			return "Something is already here"
		if gen.deposits.has(c):
			return "Clear the deposit first"
		var blocked := _part_error(Build.UPGRADE, c, rule)
		if blocked != "":
			return blocked
		var rect := Rect2(center_of(c) - Vector2.ONE * TILE / 2.0, Vector2.ONE * TILE).grow(-2)
		for p in get_tree().get_nodes_in_group("players"):
			if rect.has_point(p.global_position):
				return "Step out of the way"
	return ""


## Grows `b` into its next tier in place (check `upgrade_error` and pay first). It stays the same node,
## so residents, pantry and contents are untouched.
func upgrade_building(b: Building) -> void:
	building_upgrading.emit(b)
	b.change_id(Buildings.upgrade_of(b.id).to)
	_storages_stale = true
	var centre := center_of(b.cell) + Vector2(b.size - Vector2i.ONE) * TILE / 2.0
	b.position = (objects_parent if objects_parent else self).to_local(centre)
	for c in b.cells():
		_occupied[c] = b
	forestry.clear_stumps(b.cells())
	power.rebuild(buildings.values())
	_note_built(b.id)
	building_upgraded.emit(b)


## Remembers when the colony got its first `id`. A co-op client is told by the host instead.
func _note_built(id: String) -> void:
	if not mirror_mode and not first_built.has(id):
		first_built[id] = GameClock.absolute_hours()


## Game hours since the first `id` went up, INF when it never did.
func hours_since_first_built(id: String) -> float:
	return GameClock.absolute_hours() - float(first_built.get(id, -INF))


## Marks an item as seen; recipes and buildings that need it unlock.
func note_item(item: String) -> void:
	if not seen_items.has(item):
		seen_items[item] = true
		item_seen.emit(item)


func _touches_water(c: Vector2i) -> bool:
	for d in NEIGHBOURS:
		if gen.is_water(c + d):
			return true
	return false


## Do all `cells` lie in the same vein zone?
func _one_vein_zone(cells: Array[Vector2i]) -> bool:
	var first := gen.zone_at(cells[0])
	if first.get("type", "") != "vein":
		return false
	return cells.all(func(c: Vector2i) -> bool: return gen.zone_at(c).get("id", -1) == first.id)


func place_building(id: String, anchor: Vector2i, rot := 0) -> Building:
	var b: Building = load(Buildings.def(id).script).new()
	var size := Buildings.size_of(id, rot)
	var centre := center_of(anchor) + Vector2(size - Vector2i.ONE) * TILE / 2.0
	b.position = (objects_parent if objects_parent else self).to_local(centre)
	if Buildings.place_rule(id) == "deposit":
		b.set("deposit_type", gen.deposits[anchor].type)
		_drilled[anchor] = gen.deposits[anchor].duplicate()
		gen.deposits.erase(anchor)
		_erase_resource(anchor)
		terrain_view.update_deposit(anchor)
	elif Buildings.place_rule(id) == "zone_vein":  # an extractor covers deposits under it
		for c in Buildings.footprint(id, anchor, rot):
			if gen.deposits.has(c):
				_drilled[c] = gen.deposits[c].duplicate()
				gen.deposits.erase(c)
				_erase_resource(c)
				terrain_view.update_deposit(c)
	b.setup(id, anchor, self, rot)
	buildings[anchor] = b
	_storages_stale = true
	for c in b.cells():
		_occupied[c] = b
	forestry.clear_stumps(b.cells())
	(objects_parent if objects_parent else self).add_child(b)
	if id == "power_pole" and not power.defer:
		power.legacy_shared_grid = false  # the first pole ends the old shared grid
	power.rebuild(buildings.values())
	_note_built(id)
	building_placed.emit(b)
	return b


## Lays one cable on each of `cells`; the networks are worked out once, after the last.
func lay_cable(cells: Array[Vector2i]) -> Array[Building]:
	var laid: Array[Building] = []
	power.defer = true
	for c in cells:
		laid.append(place_building(Buildings.CABLE, c))
	power.defer = false
	power.rebuild(buildings.values())
	return laid


## Every crate and silo, unordered. The HUD asks each frame, so the map is only walked after the buildings change.
func storages() -> Array[Building]:
	if _storages_stale:
		_storages_stale = false
		_storages.clear()
		for b: Building in buildings.values():
			if Logistics.BUILD_STORAGE_IDS.has(b.id):
				_storages.append(b)
	return _storages


## Removes the building covering `cell` (any of its cells) and frees all of them.
func remove_building(cell: Vector2i) -> Building:
	var b: Building = _occupied.get(cell)
	if b == null:
		return null
	buildings.erase(b.cell)
	_storages_stale = true
	for c in b.cells():
		_occupied.erase(c)
	power.rebuild(buildings.values())
	logistics.forget(b)
	b.on_removed()  # after it left the map, so nothing is handed back to itself
	if Buildings.place_rule(b.id) == "zone_vein":
		for c in b.cells():
			if _drilled.has(c):
				gen.deposits[c] = _drilled[c]
				_drilled.erase(c)
				_set_deposit_tile(c)
				terrain_view.update_deposit(c)
	if "deposit_type" in b:
		var t: String = b.get("deposit_type")
		gen.deposits[b.cell] = _drilled.get(b.cell, {"type": t, "hits": Items.DEPOSITS[t].hits, "size": 1, "jitter": 0})
		_drilled.erase(b.cell)
		_set_deposit_tile(b.cell)
		terrain_view.update_deposit(b.cell)
	building_removed.emit(b)
	b.collision_layer = 0
	b.collision_mask = 0
	b.queue_free()
	if b.get_parent() != null:
		b.get_parent().remove_child(b)  # drop its StaticBody2D from physics right away
	return b


func _set_deposit_tile(c: Vector2i) -> void:
	var d: Dictionary = gen.deposits[c]
	var type: String = d.type
	var variant := _variant_for(type, c, d.size)
	if Items.is_tree(type):
		tree_layer.set_cell(c, _tree_source_id, Vector2i(Items.TREE_SHEET.find(type), variant), d.jitter)
	else:
		deposit_layer.set_cell(c, _deposit_source_id, Vector2i(Items.DEPOSIT_SHEET.find(type), variant), d.jitter)


## Sheet row for a deposit of this size: the cluster anchor gets the biggest sprite.
func _variant_for(type: String, c: Vector2i, size: int) -> int:
	var rank: Array = _variant_rank[type]
	if size >= 2:
		return rank[2]
	if size == 1:
		return rank[1]
	return rank[posmod(hash(c), 2)]


## Rows of one column of a sheet (`img` holds its pixels) ordered by painted area, smallest first.
func _rank_variants(img: Image, cell: Vector2i, col: int) -> Array:
	var areas := []
	for row in Items.VARIANTS:
		var used := img.get_region(Rect2i(col * cell.x, row * cell.y, cell.x, cell.y)).get_used_rect()
		areas.append([used.get_area(), row])
	areas.sort()
	return areas.map(func(a: Array) -> int: return a[1])


func _erase_resource(c: Vector2i) -> void:
	deposit_layer.erase_cell(c)
	tree_layer.erase_cell(c)


## One layer of deposit or tree tiles. The Logic layer is hidden, so they exist for their collision shapes.
func _make_resource_layer(layer_name: String, layer_scale: float, ts: TileSet) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.scale = Vector2.ONE * layer_scale
	layer.tile_set = ts
	(objects_parent if objects_parent else self).add_child(layer)
	return layer


## With `frames` the water cells are laid over several frames, for the loading screen.
func _build_water_collision(frames: SceneTree = null) -> void:
	# The atlas needs a texture even though TerrainView draws the entire ground.
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	source.texture_region_size = Vector2i.ONE
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(TILE, TILE)
	tiles.add_physics_layer()
	tiles.add_source(source, WATER_SOURCE)
	source.create_tile(Vector2i.ZERO)
	var tile := source.get_tile_data(Vector2i.ZERO, 0)
	var half := TILE / 2.0
	var square := PackedVector2Array([Vector2(-half, -half), Vector2(half, -half),
		Vector2(half, half), Vector2(-half, half)])
	tile.add_collision_polygon(0)
	tile.set_collision_polygon_points(0, 0, square)

	terrain = TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.tile_set = tiles
	terrain.visible = false
	add_child(terrain)
	var slice_end := FrameBudget.loading_slice_end()
	for y in gen.grid:
		for x in gen.grid:
			var cell := Vector2i(x, y)
			if gen.is_water(cell):
				terrain.set_cell(cell, WATER_SOURCE, Vector2i.ZERO)
		# The layer makes the shapes of its new cells at the end of the frame, 0.1 s for a whole map. Here it makes
		# them now, once per band of whole physics quadrants, so that the bands can be shared out over frames.
		if frames != null and (y + 1) % terrain.physics_quadrant_size == 0:
			terrain.update_internals()
			if FrameBudget.passed(slice_end):
				await frames.process_frame
				slice_end = FrameBudget.loading_slice_end()


func _make_deposit_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(DEPOSIT_TILE, DEPOSIT_TILE)
	ts.add_physics_layer()
	ts.add_physics_layer()  # 1: bio plants
	ts.set_physics_layer_collision_layer(1, SOFT_LAYER)
	# Rocks block most of their cell (shape in deposit render px).
	var blob := PackedVector2Array()
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		blob.append(dir * Vector2(120, 80) + Vector2(0, DEPOSIT_GROUND_DROP - 16))
	_deposit_source_id = _add_sheet(ts, DEPOSIT_SHEET, Items.DEPOSIT_SHEET.size(), DEPOSIT_CELL, blob, DEPOSIT_SCALE,
		Items.DEPOSIT_SHEET.find("plant"))
	return ts


func _make_tree_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(RES_TILE, RES_TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, SOFT_LAYER)
	# Trees only block at the trunk.
	var trunk := PackedVector2Array()
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		trunk.append(dir * Vector2(30, 20) + Vector2(0, GROUND_DROP))
	_tree_source_id = _add_sheet(ts, TREE_SHEET, Items.TREE_SHEET.size(), TREE_CELL, trunk, RES_SCALE)
	return ts


## Adds one sheet (columns = types, rows = variants) as an atlas source.
## Alternative tile j is the same tile with its collision shape moved towards JITTERS[j] (world px, converted
## by the layer scale).
func _add_sheet(ts: TileSet, tex: Texture2D, cols: int, cell: Vector2i, shape: PackedVector2Array, layer_scale: float,
		soft_col := -1) -> int:
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = cell
	var id := ts.add_source(src)
	for col in cols:
		for row in Items.VARIANTS:
			var coords := Vector2i(col, row)
			src.create_tile(coords)
			for j in JITTERS.size():
				if j > 0:
					src.create_alternative_tile(coords, j)
				var off := JITTERS[j] / layer_scale  # render px
				var td := src.get_tile_data(coords, j)
				var physics := 1 if col == soft_col else 0
				td.add_collision_polygon(physics)
				var moved := PackedVector2Array()
				for pt in shape:
					moved.append(pt + off * 0.5)  # half shift keeps the blob mostly in its own cell
				td.set_collision_polygon_points(physics, 0, moved)
	return id
