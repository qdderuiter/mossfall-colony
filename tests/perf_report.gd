class_name PerfReport
extends Node
## Scene and renderer cost report for one seed. Headless run (counts only, the dummy renderer reports zeros for draw
## calls and memory):
##   godot --headless --path . res://tests/perf_report.tscn -- seed=42 [out=/tmp/perf.json] [colony=1]
## tests/screenshot.gd calls PerfReport.collect() with perf=1 for the real Forward+ numbers (lavapipe).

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
const SECONDS_TO_MS := 1000.0  # frame time unit conversion

var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = int(args.get("seed", "42"))
	add_child(main)
	for i in int(args.get("frames", "10")):
		await get_tree().process_frame
	var report := collect(main)
	var text := JSON.stringify(report, "\t")
	print(text)
	if args.has("out"):
		var f := FileAccess.open(args.out, FileAccess.WRITE)
		f.store_string(text)
	get_tree().quit()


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
	if world != null:
		out["buildings"] = world.buildings.size()
		out["deposits"] = world.gen.deposits.size()
	if views != null and views.get("yard") != null:
		out["yard_tiles"] = views.yard.tile_count()
		out["yard_decals"] = views.yard.find_children("*", "Decal", true, false).size()
	return out


static func count_nodes(root: Node) -> int:
	var n := 1
	for c in root.get_children():
		n += count_nodes(c)
	return n
