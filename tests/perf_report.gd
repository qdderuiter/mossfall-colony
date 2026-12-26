class_name PerfReport
extends Node
## Scene and renderer cost report for one seed. Headless run (counts only, the dummy renderer reports zeros for draw
## calls and memory):
##   godot --headless --path . res://tests/perf_report.tscn -- seed=42 [out=/tmp/perf.json] [colony=1]
## hart=1 stands the player beside a Luminant Hart; harts=0 removes every animal (for with/without frame times).
## running=N places N running smelters beside the pod. meadow=1 centres the densest ground-cover batch. at=x,y stands the player on that cell, as in screenshot.gd. shore_plants=0 removes the shore scatter (for with/without frame times). far=1 previews the authored LODs in this process only.
## res=1920x1080 (or res=full) applies the preset in that window with V-sync off; without it preset= applies the settings defaults,
## fullscreen and V-sync on. base=500 settlers=30 builds a large base of that many buildings and residents (#283).
## elapsed=<game seconds> sets the time of day.
## rare=<type|1|all> stands the player beside a rare vein (see tests/screenshot.gd).
## colony=1 builds the reference colony. stress=1 does too and adds STRESS_COUNT trees and rocks round the player. For frame and load
## times pass --resolution 1920x1080 --disable-vsync and frames=600; the run waits WARMUP_FRAMES before sampling.
## render_gpu_ms_avg close to frame_ms_avg means the GPU sets the frame rate; compare script cost with --headless --fixed-fps 60 then.
## tests/screenshot.gd calls PerfReport.collect() with perf=1 for the real Forward+ numbers (lavapipe).
## place=N (with colony=1) has the player place each of PLACE_IDS N times and reports the median and worst placement
## frame in place_ms (#616); compare script cost with --headless --fixed-fps 60.

const MONITORS := {
	"fps": Performance.TIME_FPS,
	"process_ms": Performance.TIME_PROCESS,
	"physics_ms": Performance.TIME_PHYSICS_PROCESS,
	"objects_in_frame": Performance.RENDER_TOTAL_OBJECTS_IN_FRAME,
	"primitives_in_frame": Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME,
	"draw_calls_in_frame": Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME,
	"video_mem_bytes": Performance.RENDER_VIDEO_MEM_USED,
	"texture_mem_bytes": Performance.RENDER_TEXTURE_MEM_USED,
	"buffer_mem_bytes": Performance.RENDER_BUFFER_MEM_USED,
	"static_mem_bytes": Performance.MEMORY_STATIC,
	"object_count": Performance.OBJECT_COUNT,
	"node_count": Performance.OBJECT_NODE_COUNT,
	"orphan_nodes": Performance.OBJECT_ORPHAN_NODE_COUNT,
}
const USEC_PER_MS := 1000.0  # Time.get_ticks_usec() uses microseconds

const LOD_MODELS := [
	"trees/tree_jungle", "trees/tree_golden", "trees/tree_palm",
	"trees/palm_tall", "trees/palm_leaning", "trees/palm_pup",
	"deposits/rock", "deposits/plant_0", "deposits/plant_1", "deposits/plant_2",
	"buildings/refinery", "buildings/grow_dome", "buildings/silo",
]
const MODEL_PATH := "res://assets/models/%s.glb"
const WARMUP_FRAMES := 45  # frames before timing the steady view, so shader compiles are not sampled
const STRESS_COUNT := 5000  # extra MultiMesh instances, about a full map of props
const STRESS_TREE_SHARE := 0.8  # the rest are rocks
const STRESS_HALF_EXTENT := Vector2(14.0, 12.0)  # metres round the player, roughly the 1080p view
const STRESS_SEED := 99
const FRAME_PERCENTILE := 0.95
const SCREENSHOT_TOOL := preload("res://tests/screenshot.gd")
const PLACE_IDS: Array[String] = ["smelter", "drill", "fabricator", "silo"]  # the machines #616 times
const PLACE_TAIL_FRAMES := 2  # frames after a placement that also count, so work deferred to them is timed too
const PLACE_SEARCH := 40  # cells round the crash pod searched for free spots
const BASE_CYCLE: Array[String] = ["smelter", "smelter", "solar", "crate"]  # base=N repeats this mix of machines, power and storage
const BASE_SPACING := 3  # cells between base=N buildings, so a 2x2 smelter keeps a walkway
const BASE_MAX_RINGS := 40  # rings of BASE_SPACING cells round the crash pod; 40 reaches the island's edge
const BASE_HABITATS := 8  # homes the base=N settlers are split over
const STAGGER_STEP := 0.618034  # golden ratio fraction: spreads batch start points evenly over a recipe

var args := {}
var _far_scenes: Array[PackedScene] = []  # Hold the temporary cache entries until the report finishes.


func _ready() -> void:
	SaveSystem.dir = "user://perf_saves"  # a long run can pass midnight and autosave: keep the real saves safe
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	if args.has("res"):
		_use_window(String(args.res))
	if args.has("preset") and GameSettings.GRAPHICS_PRESETS.has(String(args.preset)):
		GameSettings.apply_graphics_preset(String(args.preset), true, false)
	if args.get("far") == "1":
		for model: String in LOD_MODELS:
			var far := load(MODEL_PATH % (model + "_lod")) as PackedScene
			far.take_over_path(MODEL_PATH % model)
			_far_scenes.append(far)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = int(args.get("seed", "42"))
	add_child(main)
	await get_tree().process_frame
	var load_ms := Time.get_ticks_msec()  # engine start to the first frame of a playable run
	var batch := {}
	if args.has("elapsed"):
		GameClock.elapsed = float(args.elapsed)
	if args.get("hart") == "1":
		var p: Player = main.get_node("Logic/Objects/Player1")
		p.global_position = main.world.fauna.position_of(main.world.fauna.animals[0]) + Vector2.LEFT * World.TILE * 3.0
		main.camera.snap_to_target()
	if args.has("rare"):
		SCREENSHOT_TOOL.stand_by_rare_vein(main, String(args.rare))
	if args.get("harts") == "0":
		main.world.fauna.animals.clear()
		main.fauna_view.queue_free()
	if args.get("meadow") == "1":
		batch = _focus_meadow(main)
	if args.has("at"):
		var cell := String(args.at).split(",")
		main.get_node("Logic/Objects/Player1").global_position = main.world.center_of(Vector2i(int(cell[0]), int(cell[1])))
		main.camera.snap_to_target()
	if args.get("shore_plants") == "0":
		main.shore_scatter.free()
	var stress: bool = args.get("stress") == "1"
	if stress or args.get("colony") == "1":
		SCREENSHOT_TOOL.place_colony(main.world, main.get_node("Logic/Objects/Player1"))
	if args.has("running"):  # running=N: N running smelters, for the status lamp and output badge cost (#517)
		SCREENSHOT_TOOL.place_running_machines(main.world, int(args.running))
	if stress:
		_add_stress(main)
	if args.has("base"):
		_add_large_base(main.world, int(args.base), int(args.get("settlers", "0")))
	main.meadow.finish_pending()  # the staged colony's soil and cover, so the sampled frames are steady ones
	for i in WARMUP_FRAMES:
		await get_tree().process_frame
	if args.get("footprints") == "1":  # footprints=1: a full ring of prints and six grass benders in view (#256)
		_add_footprints(main)
	var frames := maxi(1, int(args.get("frames", "10")))
	var times := PackedFloat32Array()
	var root := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(root, true)
	var render_cpu := 0.0
	var render_gpu := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / USEC_PER_MS)
		last = now
		render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(root)
		render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(root)
	var report := collect(main, (last - start) / USEC_PER_MS / frames)
	if args.has("place"):
		report["place_ms"] = await time_placing(main, int(args.place))
	times.sort()
	report["frame_ms_p95"] = times[ceili(frames * FRAME_PERCENTILE) - 1]  # nearest-rank percentile
	report["frame_ms_p50"] = times[frames / 2]
	report["frame_ms_p99"] = times[ceili(frames * 0.99) - 1]
	report["frame_ms_max"] = times[frames - 1]
	report["render_cpu_ms_avg"] = render_cpu / frames
	report["render_gpu_ms_avg"] = render_gpu / frames
	report["load_ms"] = load_ms
	report["window"] = str(get_viewport().get_visible_rect().size)
	report["window_px"] = str(DisplayServer.window_get_size())  # physical pixels; "window" is in UI units
	report["vsync_mode"] = DisplayServer.window_get_vsync_mode()  # 0 is off
	report["screen_refresh_hz"] = DisplayServer.screen_get_refresh_rate()
	report["render_scale"] = get_viewport().scaling_3d_scale
	report["preset"] = String(args.get("preset", ""))
	report["settlers"] = main.world.colony.settlers.size()
	if not batch.is_empty():
		report["meadow_batch"] = batch
	if args.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args.shot)
	var text := JSON.stringify(report, "\t")
	print(text)
	if args.has("out"):
		var f := FileAccess.open(args.out, FileAccess.WRITE)
		f.store_string(text)
	get_tree().quit()


## Sets the window the next preset is applied in: windowed at `res` ("1920x1080") or fullscreen ("full"), V-sync off.
static func _use_window(res: String) -> void:
	GameSettings.path = "user://perf_settings.cfg"  # never touch the real user://settings.cfg
	GameSettings.vsync = false
	GameSettings.fullscreen = res == "full"
	if res != "full":
		GameSettings.resolution = Vector2i(int(res.get_slice("x", 0)), int(res.get_slice("x", 1)))


## Fills rings round the crash pod with running machines until the world holds `total` buildings, then moves
## `settlers` residents into the first BASE_HABITATS of them.
static func _add_large_base(world: World, total: int, settlers: int) -> void:
	world.note_item("frame")
	world.power.legacy_shared_grid = true  # one shared grid, so the machines need no cables
	world.power.ratio = 1.0
	var homes: Array[Habitat] = []
	for r in range(1, BASE_MAX_RINGS):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or world.buildings.size() >= total:
					continue
				var cell := world.gen.spawn_cell + Vector2i(dx, dy) * BASE_SPACING
				var is_home := homes.size() < BASE_HABITATS and settlers > 0
				var id: String = "habitat" if is_home else BASE_CYCLE[world.buildings.size() % BASE_CYCLE.size()]
				if world.placement_error(id, cell) != "":
					continue
				var placed := world.place_building(id, cell)
				if is_home:
					var home := placed as Habitat
					home.pantry = Habitat.PANTRY_MAX
					homes.append(home)
				elif id == "smelter":
					var machine := placed as Machine
					var recipe: String = SCREENSHOT_TOOL.RUNNING_RECIPES[dx & 3]
					machine.set_recipe(recipe)
					for item: String in Recipes.RECIPES[recipe]["in"]:
						machine.deliver(item, machine.input_cap(item))
					# spread the batches, as in play: machines finishing on one frame stall it (see docs/engine-report.md)
					machine.progress = fposmod(world.buildings.size() * STAGGER_STEP, 1.0) * float(Recipes.RECIPES[recipe].time)
	for i in settlers:
		if not homes.is_empty():
			world.colony.spawn_settler(homes[i % homes.size()])


## Has player 1 place each of PLACE_IDS `count` times, paid from its own inventory, and times each placement frame:
## the place call and the rest of its frame, or the slowest of the PLACE_TAIL_FRAMES after it when that is worse.
## Returns {id: {placed, median, worst}} in ms. tests/features/test_place_stroke.gd checks the same numbers.
static func time_placing(main: Node, count: int) -> Dictionary:
	var tree := main.get_tree()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	for item: String in Items.ITEMS:
		world.note_item(item)  # unlocks every building on the list
	var out := {}
	for id in PLACE_IDS:
		var times := PackedFloat32Array()
		var cost: Dictionary = Buildings.def(id).cost
		for _i in count:
			var anchor := _free_anchor(world, id)
			if anchor == Player.NO_CELL:
				break
			p.inventory = Inventory.new(Gear.BASE_SLOTS)
			for item: String in cost:
				p.inventory.add(item, cost[item])
			p.start_placing(id)
			await tree.process_frame
			var start := Time.get_ticks_usec()
			p.cursor_cell = anchor + (Buildings.size_of(id, 0) - Vector2i.ONE) / 2  # ghost_anchor() of this cursor is `anchor`
			p.place_here()
			await tree.process_frame
			var slowest := Time.get_ticks_usec() - start  # usec
			for _k in PLACE_TAIL_FRAMES:
				var tail_start := Time.get_ticks_usec()
				await tree.process_frame
				slowest = maxi(slowest, Time.get_ticks_usec() - tail_start)
			times.append(slowest / USEC_PER_MS)
		p.close_build()
		out[id] = placing_stats(times)
	return out


## Summary of placement frame times in ms, -1 when nothing was placed. "second_worst" is the slowest frame left
## after dropping the single worst, so one scheduling spike does not show in it.
static func placing_stats(times: PackedFloat32Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var n := sorted.size()
	if n == 0:
		return {"placed": 0, "median": -1.0, "second_worst": -1.0, "worst": -1.0}
	return {"placed": n, "median": sorted[n / 2], "second_worst": sorted[maxi(n - 2, 0)], "worst": sorted[n - 1]}


## The free anchor for `id` nearest the crash pod, NO_CELL when there is none in PLACE_SEARCH cells.
static func _free_anchor(world: World, id: String) -> Vector2i:
	for r in PLACE_SEARCH:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := world.gen.spawn_cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and world.placement_error(id, c) == "":
					return c
	return Player.NO_CELL


## The worst case of FootprintView. A revision without it adds nothing, so the same args compare before and after.
func _add_footprints(main: Node) -> void:
	var view: Variant = main.get("footprints")
	if view == null:
		return
	view.set_process(false)  # frozen, so its own walkers do not replace these
	var player: Player = main.get_node("Logic/Objects/Player1")
	var feet := PackedVector2Array()
	for i in FootprintView.MAX_PRINTS:
		var px := player.global_position + Vector2(i % 20 - 10, i / 20 - 5) * World.TILE * 0.5
		view.add_print(px, Vector2.RIGHT, 1, GameClock.elapsed)
		if i % 35 == 0:
			feet.append(px)
	view.set_benders(feet)
	for ring: MultiMeshInstance3D in [view.prints, view.puffs]:
		(ring.material_override as ShaderMaterial).set_shader_parameter("now", GameClock.elapsed)
	view.prints.visible = true


## A full map's worth of props in view, so later runs compare the same heavy scene.
func _add_stress(main: Node) -> void:
	var player: Player = main.get_node("Logic/Objects/Player1")
	var rng := RandomNumberGenerator.new()
	rng.seed = STRESS_SEED
	var centre := Space.to_3d(player.global_position)
	var trees := int(STRESS_COUNT * STRESS_TREE_SHARE)
	for entry: Array in [["trees/tree_jungle_lod", trees], ["deposits/rock", STRESS_COUNT - trees]]:
		# ModelLoader applies the leaf-card fix every in-game model gets; the raw GLB draws leaves
		# with a depth pre-pass material the game never shows.
		var model := ModelLoader.instance(MODEL_PATH % entry[0])
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mi.mesh
			mm.instance_count = entry[1]
			for i in mm.instance_count:
				var offset := Vector3(rng.randf_range(-STRESS_HALF_EXTENT.x, STRESS_HALF_EXTENT.x), 0.0,
					rng.randf_range(-STRESS_HALF_EXTENT.y, STRESS_HALF_EXTENT.y))
				var turn := Basis(Vector3.UP, rng.randf() * TAU)
				mm.set_instance_transform(i, Transform3D(turn, centre + offset) * mi.transform)
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			main.add_child(node)
		model.free()


## Count all species together, excluding the more coarsely batched edge stones and blossoms.
func _focus_meadow(main: Node) -> Dictionary:
	var counts := {}
	var best := Vector2i.ZERO
	for child in main.meadow.get_children():
		if not child.name.begins_with("Meadow_"):
			continue
		# MeadowScatter names batches Meadow_x_y_species.
		var parts := String(child.name).split("_")
		var batch := Vector2i(int(parts[1]), int(parts[2]))
		counts[batch] = counts.get(batch, 0) + child.multimesh.instance_count
		if counts[batch] > counts.get(best, 0):
			best = batch
	var side := MeadowScatter.CHUNK * MeadowScatter.BATCH
	var centre := best * side + Vector2i.ONE * (side / 2)
	main.get_node("Logic/Objects/Player1").global_position = main.world.center_of(centre)
	main.camera.base_zoom = float(args.get("zoom", "1.25"))
	main.camera.snap_to_target()
	return {"centre": str(centre), "plants": counts[best]}


## Counts and monitors for a running main scene. `frame_ms` (optional) is the measured average frame time.
static func collect(main: Node, frame_ms := -1.0) -> Dictionary:
	var tree := main.get_tree()
	var out := {"seed": main.world_seed, "renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"adapter": RenderingServer.get_video_adapter_name(), "scene_nodes": count_nodes(main)}
	if frame_ms >= 0.0:
		out["frame_ms_avg"] = frame_ms
	var mon := {}
	for key: String in MONITORS:
		mon[key] = Performance.get_monitor(MONITORS[key])
	out["monitors"] = mon
	out["shadow_pass"] = _shadow_pass(main.get_viewport().get_viewport_rid())
	out["total_tree_nodes"] = tree.get_node_count()
	var multi := {"instances": 0, "multimeshes": 0}
	var meadow: MeadowScatter = main.get("meadow")
	if meadow != null:
		multi["plants"] = meadow.instance_count()
		multi["plant_cells"] = meadow.planted_cells().size()
		multi["stones"] = meadow.edge_count("stone")
		multi["blossoms"] = meadow.edge_count("blossom")
		multi["edge_total"] = meadow.edge_count()
	for mmi in main.find_children("*", "MultiMeshInstance3D", true, false):
		multi["multimeshes"] += 1
		multi["instances"] += (mmi as MultiMeshInstance3D).multimesh.instance_count
	out["multimesh"] = multi
	var meshes := 0
	var tris := 0
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		meshes += 1
		for s in inst.mesh.get_surface_count():
			var arrays := inst.mesh.surface_get_arrays(s)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else (verts.size() if verts != null else 0)) / 3
	out["mesh_instances"] = meshes
	out["mesh_triangles_cpu"] = tris
	var views: Variant = main.get("views")
	var world: World = main.get("world")
	if views is StopgapViews:
		out["far_meshes_loaded"] = (views as StopgapViews).props.far_mesh_count()  # far deposit meshes in use (#351)
	if world != null:
		out["buildings"] = world.buildings.size()
		out["deposits"] = world.gen.deposits.size()
	if views != null and views.get("yard") != null:
		out["yard_tiles"] = views.yard.tile_count()
		out["yard_decals"] = views.yard.find_children("*", "Decal", true, false).size()
	return out


## What the shadow maps alone drew last frame; the monitors above count all passes together.
static func _shadow_pass(viewport: RID) -> Dictionary:
	var info := func(what: RenderingServer.ViewportRenderInfo) -> int:
		return RenderingServer.viewport_get_render_info(viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, what)
	return {"triangles": info.call(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"draw_calls": info.call(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}


static func count_nodes(root: Node) -> int:
	var n := 1
	for c in root.get_children():
		n += count_nodes(c)
	return n
