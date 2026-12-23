extends "res://tests/test_base.gd"
## Runtime LOD switching (#351): plants, rocks and machines draw their `_lod` mesh by on-screen height, with hysteresis.

const REFERENCE_PX_PER_M := 64.0 / 1.47  # pixels per metre at zoom 1 and 900 px height
const GAP_FRACTION := 0.5  # a height this far between "enter far" and "restore near"
const PROBE_MARGIN_PX := 1.0  # pixels past a threshold
const ZOOM_NEAR := 2.0
const ZOOM_FAR := 1.25
const BIG_PX_PER_M := 10000.0  # every model is far above its restore height
const TINY_PX_PER_M := 0.01  # every model is far below its enter height


func run() -> bool:
	_test_rule()
	await _test_runtime()
	return true


## Each group enters far at or below its enter height, returns at or above its restore height, and keeps the tier between.
func _test_rule() -> void:
	print("LOD rule")
	for group: String in LodRule.GROUPS:
		var enter: float = LodRule.GROUPS[group][LodRule.ENTER_PX]
		var restore: float = LodRule.GROUPS[group][LodRule.RESTORE_PX]
		var mid := lerpf(enter, restore, GAP_FRACTION)
		var ok := LodRule.next_far(group, enter, false) and not LodRule.next_far(group, enter + PROBE_MARGIN_PX, false)
		ok = ok and not LodRule.next_far(group, restore, true) and LodRule.next_far(group, restore - PROBE_MARGIN_PX, true)
		ok = ok and not LodRule.next_far(group, mid, false) and LodRule.next_far(group, mid, true)
		check(ok, "%s: far at or below %d px, near at or above %d px, kept in the gap" % [group, enter, restore])
	check(LodRule.GROUPS.rock[LodRule.ENTER_PX] == 66.0 and LodRule.GROUPS.machines[LodRule.RESTORE_PX] == 250.0
		and LodRule.GROUPS.small_plants[LodRule.ENTER_PX] == 90.0 and LodRule.GROUPS.trees[LodRule.RESTORE_PX] == 350.0,
		"the group thresholds are the ones from the ticket")
	var px := Space.screen_px(Vector3(1.0, 2.0, 1.0), Basis.IDENTITY, REFERENCE_PX_PER_M, Vector3.FORWARD)
	var expected := (2.0 * cos(deg_to_rad(48.0)) + 1.0 * sin(deg_to_rad(48.0))) * REFERENCE_PX_PER_M
	check(is_equal_approx(px, expected), "projected height is (height cos 48 + depth sin 48) x 64 / 1.47 at zoom 1")
	var scaled := Space.screen_px(Vector3(1.0, 2.0, 1.0), Basis.IDENTITY.scaled(Vector3.ONE * 0.5), REFERENCE_PX_PER_M, Vector3.FORWARD)
	check(is_equal_approx(scaled, expected * 0.5), "instance scale shrinks the projected height")
	check(LodRule.far_path("res://assets/models/deposits/rock.glb").ends_with("rock_lod.glb")
		and LodRule.far_path("res://assets/models/deposits/iron.glb") == "", "only models with a far mesh get a far path")


func _test_runtime() -> void:
	print("LOD switching at runtime")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	var rock := _model_cell(world, views, "rock")
	var plant := _model_cell(world, views, "plant")
	check(rock != Vector2i(-1, -1) and plant != Vector2i(-1, -1), "the seed-42 world has a rock and a plant with far meshes")
	if rock == Vector2i(-1, -1) or plant == Vector2i(-1, -1):
		main.queue_free()
		return
	var batched := views.props.batched_count()
	views.set_view(TINY_PX_PER_M, Vector3.FORWARD)
	check(views.props.is_far_prop(rock) and views.props.is_far_prop(plant) and views.props.far_mesh_count() > 0, "zoomed far out, rocks and plants use far meshes")
	check(views.props.batched_count() == batched, "switching tiers keeps every instance")
	var rock_k: float = views.props._models[rock].k
	var mid_ppm := lerpf(66.0, 80.0, GAP_FRACTION) / rock_k
	views.set_view(mid_ppm, Vector3.FORWARD)
	check(views.props.is_far_prop(rock), "inside the gap a far rock stays far")
	views.set_view(BIG_PX_PER_M, Vector3.FORWARD)
	check(not views.props.is_far_prop(rock) and views.props.far_mesh_count() == 0, "zoomed in, near meshes return and unused far meshes unload")
	views.set_view(mid_ppm, Vector3.FORWARD)
	check(not views.props.is_far_prop(rock), "inside the gap a near rock stays near")
	var rock_enter: float = LodRule.GROUPS.rock[LodRule.ENTER_PX]
	var rock_restore: float = LodRule.GROUPS.rock[LodRule.RESTORE_PX]
	views.set_view((rock_enter - PROBE_MARGIN_PX) / rock_k, Vector3.FORWARD)
	check(views.props.is_far_prop(rock), "a rock just under its enter height goes far")
	views.set_view((rock_restore + PROBE_MARGIN_PX) / rock_k, Vector3.FORWARD)
	check(not views.props.is_far_prop(rock), "a rock just over its restore height is near again")
	await _test_machine(main)
	await _test_paused(main, rock)
	main.queue_free()


func _model_cell(world: World, views: StopgapViews, type: String) -> Vector2i:
	for cell: Vector2i in world.gen.deposits:
		if world.gen.deposits[cell].type == type and views.props.has_model_prop(cell) and views.props._models[cell].far_path != "":
			return cell
	return Vector2i(-1, -1)


## A refinery keeps its lamp glow, spinners and lamp nodes when it swaps to its far model and back.
func _test_machine(main: Node) -> void:
	var world: World = main.world
	var views: StopgapViews = main.views
	world.seen_items["glass"] = true  # the refinery unlocks with the first glass
	var spot := _spot_near(world, "refinery", world.gen.spawn_cell)
	check(spot != Vector2i(-1, -1), "a refinery fits near the pod")
	if spot == Vector2i(-1, -1):
		return
	var b := world.place_building("refinery", spot)
	views.set_view(BIG_PX_PER_M, Vector3.FORWARD)
	var near_model: Node3D = views.buildings._buildings[b]
	var lamps := _names(near_model.find_children("lamp_*", "Node3D", true, false))
	var glows := _entry_names(views.buildings._glows.get(b, []))
	var spinners := _entry_names(views.buildings._spinners.get(b, []))
	var steam_state: Array = views.buildings._steams.get(b, [])
	check(not glows.is_empty() and not spinners.is_empty() and not lamps.is_empty(), "the near refinery has glows, spinners and lamps to carry")
	check(not views.buildings.is_far_building(b), "a machine close up uses its near model")
	views.set_view(TINY_PX_PER_M, Vector3.FORWARD)
	var far_model: Node3D = views.buildings._buildings[b]
	check(views.buildings.is_far_building(b) and far_model != near_model and far_model.name == near_model.name, "a distant machine swaps to the far model")
	check(_names(far_model.find_children("lamp_*", "Node3D", true, false)) == lamps, "the far model has the same lamp_ nodes")
	check(_entry_names(views.buildings._glows.get(b, [])) == glows, "the far model has the same emit_ materials")
	check(_entry_names(views.buildings._spinners.get(b, [])) == spinners, "the far model has the same anim_ nodes")
	check(views.buildings._steams.get(b, []) == steam_state, "steam state survives the swap")
	check(far_model.transform.is_equal_approx(near_model.transform), "the far model stands where the near one did")
	var gap_ppm := lerpf(225.0, 250.0, GAP_FRACTION) / Space.screen_px(views.buildings._building_lods[b].size, far_model.basis, 1.0, Vector3.FORWARD)
	views.set_view(gap_ppm, Vector3.FORWARD)
	check(views.buildings.is_far_building(b), "inside the gap a far machine stays far")
	views.buildings._ranges._dirty = false
	views.set_view(BIG_PX_PER_M, Vector3.FORWARD)
	check(not views.buildings.is_far_building(b), "a machine zoomed in gets its near model back")
	check(views.buildings._ranges._dirty, "a tier swap makes the drone range view repaint the new node")
	await get_tree().process_frame


## Sorted names of nodes, to compare two models.
static func _names(nodes: Array) -> Array:
	var names: Array = nodes.map(func(n: Node) -> String: return n.name)
	names.sort()
	return names


## Sorted `name` fields of glow or spinner records.
static func _entry_names(entries: Array) -> Array:
	var names: Array = entries.map(func(e: Dictionary) -> String: return str(e.name))
	names.sort()
	return names


## While paused, tiers only change when the zoom does.
func _test_paused(main: Node, rock: Vector2i) -> void:
	var views: StopgapViews = main.views
	var cam: CameraRig = main.camera
	GameClock.set_speed_index(0)
	cam.zoom = ZOOM_NEAR
	cam.size = cam._view_size(ZOOM_NEAR)
	views._follow_camera()
	var before := views.props.is_far_prop(rock)
	for i in 5:
		views._process(0.1)
	check(views.props.is_far_prop(rock) == before, "a paused world at a steady zoom keeps its tiers")
	cam.zoom = ZOOM_FAR
	cam.size = cam._view_size(ZOOM_FAR)
	views._follow_camera()
	var rock_px: float = float(views.props._models[rock].k) * Space.px_per_metre(cam)
	check(views.props.is_far_prop(rock) == LodRule.next_far("rock", rock_px, before), "zooming while paused re-checks the tiers")
