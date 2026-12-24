extends "res://tests/test_base.gd"
## Scanner pulse (#223).


func run() -> bool:
	await _test_scanner()
	return true


## Scanner pulse (#223): fabricator recipe, exact 30-cell reveal on seed 42, 6 s cooldown, 45-cell focus lens
## upgrade, 20 s floating ping icons, night/fog/no-power operation, map + save persistence, unseen-mineral
## direction arrow, and 1.2 s ring decal visibility at zoom 1.25 and zoom 2.0.
func _test_scanner() -> void:
	print("Scanner pulse (#223)")
	var tag := "scanner: "
	check(Items.ITEMS.has(Scanner.ITEM) and Recipes.RECIPES.has(Scanner.ITEM), tag + "scanner item and recipe exist")
	var rec: Dictionary = Recipes.RECIPES[Scanner.ITEM]
	check(rec.machine == "fabricator" and rec["in"] == {"circuit": 1, "glass": 1} and rec.out == {"scanner": 1},
		tag + "scanner is crafted at the fabricator from 1 circuit + 1 glass")

	GameSession.set_character(1, "kael")  # no perk on scanning
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.collision_mask = 0
	GameClock.set_speed_index(1)

	# Craft a scanner in a fabricator with circuit + glass.
	world.seen_items.clear()
	check(not Recipes.is_unlocked(Scanner.ITEM, world.seen_items), tag + "scanner recipe starts locked before circuit and glass")
	world.note_item("circuit")
	world.note_item("glass")
	check(Recipes.is_unlocked(Scanner.ITEM, world.seen_items), tag + "scanner recipe unlocks once circuit and glass are seen")
	var fab_cell := _spot_near(world, "fabricator", world.gen.spawn_cell)
	var fab := world.place_building("fabricator", fab_cell) as Machine
	fab.set_recipe(Scanner.ITEM)
	fab.deliver("circuit", 1)
	fab.deliver("glass", 1)
	world.power.ratio = 1.0
	_run_machine(fab, float(rec.time) + 0.25)
	check(fab.storage.count(Scanner.ITEM) == 1, tag + "fabricator crafts 1 scanner from circuit + glass")
	world.remove_building(fab_cell)

	# Fixed seed 42: pulse reveals exactly the scannable (non-tree) deposits within 30 cells.
	world.prospected.clear()
	p.inventory.clear()
	p.inventory.add(Scanner.ITEM, 1)
	var origin := world.gen.spawn_cell + Vector2i(2, 2)
	p.global_position = world.center_of(origin)
	await get_tree().process_frame
	var tool_info: Dictionary = main.views._players[p].scanner_tool
	var tool_root: Node3D = tool_info.root
	check(tool_root != null and tool_root.visible, tag + "stopgap handheld scanner mesh is visible when carrying a scanner")

	var expected_30: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		var dtype: String = world.gen.deposits[c].type
		if not Items.is_tree(dtype) and (c - origin).length_squared() <= 30 * 30:
			expected_30.append(c)
	expected_30.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a - origin).length_squared()
		var db := (b - origin).length_squared()
		return da < db if da != db else (a.y < b.y if a.y != b.y else a.x < b.x))

	# Key/input path: p1_scan is bound to KEY_TAB, and pressing p1_scan fires the pulse at night in fog with zero power.
	var has_v_key := InputMap.has_action("p1_scan") and InputMap.action_get_events("p1_scan").any(func(ev: InputEvent) -> bool:
		return ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_TAB)
	check(has_v_key, tag + "p1_scan input action is registered with KEY_TAB")

	world.power.ratio = 0.0
	GameClock.elapsed = GameClock.DAY_LENGTH * 0.85  # deep night
	check(GameClock.daylight() < 0.15, tag + "night test runs in darkness (daylight %.2f)" % GameClock.daylight())
	Input.action_press("p1_scan")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_scan")
	check(p.scanner.is_ring_active() and p.scanner.cooldown_left > 5.8,
		tag + "pressing p1_scan (V key) fires the scanner pulse through Player._physics_process")
	check(p.scanner.last_revealed == expected_30 and expected_30.size() > 0,
		tag + "pulse reveals exactly the %d deposits within 30 cells on seed 42 (night, zero power)" % expected_30.size())
	var outside_clear := true
	for c: Vector2i in world.prospected:
		var dtype: String = world.gen.deposits.get(c, {}).get("type", "")
		if Items.is_tree(dtype) or (c - origin).length_squared() > 30 * 30:
			outside_clear = false
	check(world.prospected.size() == expected_30.size() and outside_clear,
		tag + "only deposits within 30 cells (and no trees) are marked in world.prospected")

	# Ring decal structure and visibility at zoom 1.25 and zoom 2.0 over the 1.2 s expansion.
	check(world.terrain_view.active_scan_ring_count() == 1, tag + "pulse spawns an active ring on TerrainView")
	var ring_node: Node3D = world.terrain_view.get_node_or_null("ScannerRing")
	var ring_decal := ring_node.get_node_or_null("ScannerRingDecal") as Decal if ring_node != null else null
	var ring_mesh := ring_node.get_node_or_null("ScannerRingShader") as MeshInstance3D if ring_node != null else null
	check(ring_decal != null and ring_decal.cull_mask == TerrainView.RENDER_LAYER_MASK and ring_mesh != null,
		tag + "TerrainView ring combines a terrain-layer Decal and the ring shader mesh")

	var step_to_012 := maxf(0.0, 0.12 - p.scanner.ring_age)
	p.scanner.tick(step_to_012, world)
	world.terrain_view.step_scan_rings(step_to_012)
	var r_m := world.terrain_view.scan_ring_radius_m(0)
	var center3 := Space.to_3d(p.global_position, world.terrain_view.height_at_px(p.global_position) + 0.07)
	var cam: CameraRig = main.camera
	var view_rect := get_viewport().get_visible_rect()
	if view_rect.size.x < 100.0 or view_rect.size.y < 100.0:
		view_rect = Rect2(Vector2.ZERO, Vector2(1600, 900))
	var vis_125 := true
	var vis_200 := true
	for z_val: float in [1.25, 2.0]:
		cam.base_zoom = z_val
		cam.snap_to_target()
		var in_count := 0
		for k in 8:
			var ang := float(k) * TAU / 8.0
			var sample := center3 + Vector3(cos(ang) * r_m, 0.0, sin(ang) * r_m)
			if not cam.is_position_behind(sample) and view_rect.has_point(cam.unproject_position(sample)):
				in_count += 1
		var ring_vis := r_m > 1.0 and in_count > 0
		if is_equal_approx(z_val, 1.25):
			vis_125 = ring_vis
		else:
			vis_200 = ring_vis
	cam.base_zoom = 1.25
	cam.snap_to_target()
	check(vis_125 and vis_200, tag + "expanding ring (r=%.2f m at 0.12 s) projects inside viewport at zoom 1.25 and zoom 2.0 (view=%s)" % [r_m, view_rect])

	# Arrow points to the nearest unseen mineral.
	world.seen_items.clear()
	var best_mineral := Scanner.NO_CELL
	var best_d2 := -1
	for c: Vector2i in world.gen.deposits:
		var dtype: String = world.gen.deposits[c].type
		if Items.is_tree(dtype) or dtype == "plant" or dtype == "rock" or world.prospected.has(c):
			continue
		var d2 := (c - origin).length_squared()
		if best_mineral == Scanner.NO_CELL or d2 < best_d2 or (d2 == best_d2 and (c.y < best_mineral.y if c.y != best_mineral.y else c.x < best_mineral.x)):
			best_mineral = c
			best_d2 = d2
	var arrow_dir := p.scanner.arrow_direction(p.global_position, world)
	var want_dir := (world.center_of(best_mineral) - p.global_position).normalized()
	var screen_dir := ScannerHud.screen_arrow_dir(cam, world, p)
	var p_scr := cam.unproject_position(Space.to_3d(p.global_position, world.terrain_view.height_at_px(p.global_position) + 0.65))
	var t_scr := cam.unproject_position(Space.to_3d(world.center_of(best_mineral), world.terrain_view.height_at_px(p.global_position) + 0.65))
	var want_scr := (t_scr - p_scr).normalized()
	check(p.scanner.arrow_target == best_mineral and best_mineral != Scanner.NO_CELL and arrow_dir.dot(want_dir) > 0.9999 and screen_dir.dot(want_scr) > 0.999,
		tag + "faint arrow points to the nearest unseen mineral at %s (%s)" % [best_mineral, world.gen.deposits[best_mineral].type])

	# Finish the 1.2 s ring expansion: ring frees itself, all deposits within 30 cells are lit for 20 s.
	p.scanner.tick(1.10, world)  # total ~1.30 s > 1.2 s ring duration
	world.terrain_view.step_scan_rings(1.10)
	await get_tree().process_frame
	var all_lit := expected_30.all(func(c: Vector2i) -> bool: return p.scanner.is_ping_lit(c))
	check(not p.scanner.is_ring_active() and world.terrain_view.active_scan_ring_count() == 0 and all_lit,
		tag + "ring decal finishes and frees after 1.2 s while all revealed deposits show floating icons")

	# Cooldown 6 s enforced (measure exact remaining cooldown_left so physics frame delta never drifts).
	check(not p.trigger_scan() and p.scanner.cooldown_left > 4.4, tag + "6 s cooldown blocks early re-scan")
	p.scanner.tick(p.scanner.cooldown_left - 0.05, world)  # 0.05 s left on the 6.0 s cooldown
	check(not p.trigger_scan() and p.scanner.cooldown_left > 0.0, tag + "6 s cooldown still enforced 0.05 s before expiry")
	p.scanner.tick(0.06, world)  # >= 6.0 s total; pings still have ~14 s left of their 20 s lifetime
	check(p.scanner.can_pulse(p.inventory) and p.scanner.pings.size() == expected_30.size(),
		tag + "cooldown clears at 6.0 s while 20 s floating icons remain lit")

	# Verify 20 s ping icon expiration before upgrading.
	p.scanner.tick(13.9, world)  # ~19.91 s since pulse -> farthest icons (delayed up to 1.2 s) and origin icon still check out
	check(p.scanner.pings.size() > 0, tag + "floating deposit icons stay up just before 20 s")
	p.scanner.tick(1.5, world)  # > 21.2 s total -> every icon's 1.2 s wave delay + 20 s display has expired
	check(p.scanner.pings.is_empty() and p.scanner.arrow_target == Scanner.NO_CELL,
		tag + "floating deposit icons and arrow expire cleanly after 20 s")

	# Lens upgrade gives 45 cells and consumes 1 focus_lens.
	var expected_45: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		var dtype: String = world.gen.deposits[c].type
		if not Items.is_tree(dtype) and (c - origin).length_squared() <= 45 * 45:
			expected_45.append(c)
	p.inventory.add(Scanner.LENS_ITEM, 1)
	check(p.scanner.range_cells(p.inventory) == 45, tag + "carrying a focus lens reports 45-cell range")
	var lens_fired := p.trigger_scan()
	check(lens_fired and p.scanner.upgraded and p.inventory.count(Scanner.LENS_ITEM) == 0
		and p.scanner.pulse_range == 45 and p.scanner.last_revealed.size() == expected_45.size()
		and expected_45.size() > expected_30.size(),
		tag + "focus lens upgrades scanner to 45 cells (%d -> %d deposits)" % [expected_30.size(), expected_45.size()])

	# Revealed deposits and lens upgrade persist on the map (world.prospected) and in saves.
	var saved_marks := world.prospected.duplicate()
	var world_snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var player_snap: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	world.prospected.clear()
	p.scanner.upgraded = false
	world.restore(world_snap)
	p.from_save(player_snap)
	var marks_match := world.prospected.size() == saved_marks.size()
	for c: Vector2i in saved_marks:
		marks_match = marks_match and world.prospected.get(c, "") == saved_marks[c]
	check(marks_match and p.scanner.upgraded and p.scanner.range_cells() == 45,
		tag + "revealed deposits (%d marks) and 45-cell lens upgrade persist across save and load" % world.prospected.size())

	GameClock.elapsed = 0.0
	GameClock.set_speed_index(1)
	world.power.ratio = 1.0
	main.queue_free()
	GameSession.character_ids.clear()
	await get_tree().process_frame
	_clear_test_saves()
