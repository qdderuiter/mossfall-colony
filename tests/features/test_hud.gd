extends "res://tests/test_base.gd"
## HUD names, help, top bar, status lamps, name tags and beacons.


func run() -> bool:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	await _test_hud_names(main)
	_test_stack_split_clicks(main)
	_test_ui_scale_bounds(main)
	_test_bars_clear_minimap(main)
	_test_hint_text_size(main)
	await _test_idle_redraws(main)
	main.queue_free()
	await get_tree().process_frame
	await _test_log_column()
	await _test_always_names()
	_test_fps_counter()
	await _test_beacons()
	return true


const TOAST_WAIT := 4.0  # seconds that outlast any HUD toast


## #606: the last-event chip is a twin of the "H help  L log" badge, directly under it, in co-op too.
func _test_log_column() -> void:
	print("Icon under the Log badge")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var second := GameSession.character_for(2)
	main.spawn_player(2, second.suit, second.accent)
	var hud = main.hud
	var chip: Button = hud._event_chip
	var hidden_before := not chip.visible
	hud.event_dialog.last_event = {"key": "fog:1:warn", "id": "fog", "icon": "☁", "title": "Morning fog approaching",
		"body": "Hard to see far.", "color": Color.WHITE}
	await get_tree().process_frame
	await get_tree().process_frame

	var view: Vector2 = chip.get_viewport_rect().size
	var badge: Rect2 = hud.log_badge_rect(view.x)
	var rect := chip.get_global_rect()
	check(rect.size.is_equal_approx(badge.size) and chip.get_theme_stylebox("normal") is StyleBoxEmpty
		and chip.get_child_count() == 1 and (chip.get_child(0) as Control).show_behind_parent,
		"the event chip has the Log badge's size and draws its pill frame (%s, badge %s)" % [rect.size, badge.size])

	var misses: Array[String] = []
	if not (is_equal_approx(rect.end.x, badge.end.x) and is_equal_approx(rect.position.y - badge.end.y, hud.HUD_GAP)):
		misses.append("chip %s not under badge %s" % [rect, badge])
	for size: Vector2 in [Vector2(1280, 720), Vector2(1600, 900)]:
		var at := Rect2(rect.position + Vector2(size.x - view.x, 0.0), rect.size)
		var cluster_end: float = (size.x + hud.top_bar.size.x + hud.top_bar.companion_width) * 0.5
		var others := {
			"forecast and speed chips": Rect2(cluster_end - hud.top_bar.companion_width, TopBar.TOP, hud.top_bar.companion_width, TopBar.HEIGHT),
			"alert strip": Rect2(AlertStrip.POS, Vector2(AlertStrip.ICON, size.y - AlertStrip.POS.y)),
			"minimap": hud.minimap_rect(size),
			"deposit list and pins": Rect2(0.0, minf(DepositList.TOP, PinnedRecipesPanel.TOP), size.x, size.y),
			"log badge": hud.log_badge_rect(size.x),
		}
		for other: String in others:
			if at.intersects(others[other]):
				misses.append("meets %s at %s" % [other, size])
	check(hud.players.size() == 2 and misses.is_empty(),
		"co-op: the chip shares the Log badge's right edge, HUD_GAP below it, clear of other controls at 1280x720 and 1600x900 %s" % [misses])

	chip.pressed.emit()
	check(hidden_before and chip.visible and chip.tooltip_text == "Morning fog approaching" and chip.text == "☁" and hud.event_dialog.is_open,
		"the chip still hides until an event, shows its icon and title, and reopens it on click")
	main.queue_free()
	await get_tree().process_frame


## Status lamps above machines (#368): 18-cell cap, single MultiMesh batch, distinct shapes, blue OUTPUT_FULL, <= 1s update, zero node allocations.
func _test_status_lamps(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	check(lamps != null, "main wires StatusLamps")
	check(StatusLamps.MAX_RADIUS_CELLS == 18.0, "status lamps are limited to 18 cells")
	check(lamps.get_child_count() == 2 and lamps.batch_node() is MultiMeshInstance3D, "status lamps use one batched MultiMeshInstance3D draw plus one for output badges (#517)")

	var shapes := {}
	var tiles := {}
	var all_states := [
		Building.State.RUNNING,
		Building.State.NO_INPUT,
		Building.State.OUTPUT_FULL,
		Building.State.NO_POWER,
		Building.State.IDLE,
	]
	for st: Building.State in all_states:
		shapes[StatusLamps.state_shape(st)] = true
		tiles[StatusLamps.state_tile(st)] = true
	check(shapes.size() == 5 and tiles.size() == 5, "all five lamp states have distinct shapes and atlas tiles")
	var out_col := StatusLamps.state_color(Building.State.OUTPUT_FULL)
	check(out_col.b > out_col.r and out_col.b > out_col.g, "OUTPUT_FULL lamp colour is blue (not red)")

	var prev_zoom: float = main.camera.zoom
	var prev_base_zoom: float = main.camera.base_zoom
	var prev_ratio := world.power.ratio
	var prev_speed := GameClock.speed_index
	GameClock.set_speed_index(1)
	main.camera.base_zoom = 1.25
	main.camera.snap_to_target()

	var focus_cell := world.cell_of(main.camera.focus_px())
	var near_cell := _free_cell_near(world, focus_cell + Vector2i(3, 0), [])
	var far_cell := _free_cell_near(world, focus_cell + Vector2i(24, 0), [near_cell])
	var near_sm := world.place_building("smelter", near_cell) as Machine
	var far_sm := world.place_building("smelter", far_cell) as Machine
	world.power.ratio = 1.0
	near_sm.recipe = ""
	lamps.refresh()

	check(lamps.lamp_state_for(near_sm) == Building.State.IDLE, "lamp shows nearby machine within 18 cells")
	check(lamps.lamp_state_for(far_sm) == -1, "lamp skips machine beyond 18 cells")
	check(lamps.batch_node().visible and main.camera.zoom == 1.25, "lamps are visible at zoom 1.25")

	var children_before := lamps.get_child_count()
	near_sm.recipe = "iron_plate"
	near_sm.inputs.clear()
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.NO_INPUT, "lamp updates to NO_INPUT within 1 game second")

	near_sm.inputs["iron_ore"] = 2
	near_sm.progress = float(Recipes.RECIPES["iron_plate"].time) * 0.5
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.RUNNING, "lamp updates to RUNNING within 1 game second")
	check(is_equal_approx(lamps.lamp_progress_for(near_sm), 0.5), "RUNNING lamp uploads live recipe progress ratio to MultiMesh (#497)")
	near_sm.progress = 0.0

	near_sm.storage.add("iron_plate", Machine.OUTPUT_MAX)
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.OUTPUT_FULL, "lamp updates to OUTPUT_FULL within 1 game second")

	world.power.ratio = 0.0
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.NO_POWER, "lamp updates to NO_POWER within 1 game second")
	check(lamps.get_child_count() == children_before, "lamp updates allocate no extra child nodes")

	var view_cam: Camera3D = main.get_viewport().get_camera_3d()
	var lamp_rects := lamps.screen_rects(view_cam)
	check(lamp_rects.size() == lamps.visible_lamp_count() and not lamp_rects.is_empty(), "every drawn lamp has a screen rect for tag layout")
	var on_lamp: Array[Rect2] = [Rect2(lamp_rects[0].get_center() - Vector2(40, 10), Vector2(80, 20))]
	var moved := TagLayout.resolve(on_lamp, lamp_rects, Rect2(-10000, -10000, 20000, 20000))
	check(not TagLayout.blocked(moved[0], [] as Array[Rect2], lamp_rects), "a tag over a status lamp is moved clear of it")
	check(main.hud.status_lamps == lamps, "the HUD lays its tags out around the status lamps")

	# #369: Settings toggle for machine lamps and no lamp/name-tag overlap at 1600x900
	var saved_lamps_setting := GameSettings.machine_lamps
	GameSettings.machine_lamps = false
	GameSettings.save()
	GameSettings.machine_lamps = true
	GameSettings.load_and_apply()
	check(not GameSettings.machine_lamps, "machine_lamps setting saves and loads back")
	lamps.refresh()
	check(not lamps.batch_node().visible and lamps.visible_lamp_count() == 0, "machine_lamps=false hides status lamps")
	GameSettings.machine_lamps = true
	GameSettings.save()
	lamps._process(0.01)
	check(lamps.batch_node().visible and lamps.visible_lamp_count() > 0, "machine_lamps=true shows status lamps again")

	var menu_lamps: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu_lamps)
	menu_lamps._on_settings()
	var lamp_toggle: CheckButton = null
	for cb in menu_lamps._panel.find_children("*", "CheckButton", true, false):
		if (cb as CheckButton).text == "MACHINE LAMPS":
			lamp_toggle = cb as CheckButton
			break
	check(lamp_toggle != null and lamp_toggle.button_pressed == GameSettings.machine_lamps, "Settings menu has MACHINE LAMPS toggle reflecting current setting")
	if lamp_toggle != null:
		lamp_toggle.button_pressed = false
		check(not GameSettings.machine_lamps, "toggling MACHINE LAMPS off updates GameSettings.machine_lamps")
		lamps._process(0.01)
		check(not lamps.batch_node().visible, "toggling MACHINE LAMPS off hides lamps")
		lamp_toggle.button_pressed = true
		check(GameSettings.machine_lamps, "toggling MACHINE LAMPS on restores GameSettings.machine_lamps")
	menu_lamps.free()
	lamps.refresh()

	var cam3d: Camera3D = main.camera.camera if main.camera.get("camera") != null else main.get_viewport().get_camera_3d()
	var view_1600 := Rect2(0, 0, 1600, 900)
	var live_lamp_rects := lamps.screen_rects(cam3d)
	check(not live_lamp_rects.is_empty(), "visible machine lamps report screen rects at 1600x900")
	var wanted_tags: Array[Rect2] = []
	for lr in live_lamp_rects:
		wanted_tags.append(Rect2(lr.position + Vector2(-20, 2), Vector2(88, 22)))
	var resolved_tags := TagLayout.resolve(wanted_tags, live_lamp_rects, view_1600)
	var any_overlap := false
	for tag_r in resolved_tags:
		for lr in live_lamp_rects:
			if tag_r.intersects(lr):
				any_overlap = true
	check(not any_overlap, "resolved name tags do not overlap status lamps at 1600x900")

	GameSettings.machine_lamps = saved_lamps_setting
	GameSettings.save()

	# #495: compact keycap chips replace verbose sentence pills, and status tags do not duplicate active lamps
	var chip_dual: String = main.hud.compact_use_hint("Space: take 3 iron plate · F: load iron ore")
	check(chip_dual == "[Space] ×3  [F] Load", "compact_use_hint condenses dual smelter hint (%s)" % chip_dual)
	var chip_recipe: String = main.hud.compact_use_hint("F: load iron ore · Space: pick a recipe")
	check(chip_recipe == "[F] Load  [Space] Recipe", "compact_use_hint condenses load/recipe hint (%s)" % chip_recipe)
	var chip_empty: String = main.hud.compact_use_hint("")
	check(chip_empty == "", "compact_use_hint returns empty string for empty input")
	lamps.refresh()
	check(main.hud.should_suppress_status_tag(near_sm), "status text tag is suppressed when a live status lamp covers the machine")

	world.remove_building(near_cell)
	world.remove_building(far_cell)
	world.power.ratio = prev_ratio
	GameClock.set_speed_index(prev_speed)
	main.camera.base_zoom = prev_base_zoom
	main.camera.zoom = prev_zoom
	lamps.refresh()


## The top-centre pill (#160): speed highlight, short power, clicks, and the status toasts.
func _test_top_bar(main: Node) -> void:  # leaves `main` for the caller to free
	var toast := Rect2(830.5, 96.3125, 350.0, 42.0)
	var points := MenuTheme.rounded_points(toast, toast.size.y * 0.5, 4)
	check(not Geometry2D.triangulate_polygon(points).is_empty(), "the rounded toast produces a valid fill polygon")
	var hud = main.hud
	var bar: TopBar = hud.top_bar
	check(bar != null and bar.get_parent() == hud, "the HUD has a top bar pill")
	var grid := PowerGrid.new()
	grid.supply = 26.0
	grid.demand = 8.0
	grid.capacity = 600.0
	var pill_battery: Building = load("res://scripts/buildings/battery.gd").new()  # `stored` is the batteries' charge
	grid._batteries.append(pill_battery)
	grid.stored = 300.0
	var m := TopBar.make_model(1, 515, grid)
	check(not m.has("speed_index") and not m.short and m.made == 26 and m.used == 8, "the pill model omits speed and carries the power made / used")
	check(m.power_shape == "bolt" and not m.battery_low and m.battery_shape == "bar" and not m.unlinked_icon, "healthy power uses the plain bolt and battery bar shapes (#383)")
	check(m.day_text == "Day 1" and m.time_text == "08:35", "the pill model shows day and time (%s %s)" % [m.day_text, m.time_text])
	check(m.has_battery and is_equal_approx(m.battery_k, 0.5), "the battery bar shows the stored share")
	grid.supply = 4.0
	grid.ratio = 0.5
	grid.unlinked = 2
	var short_m := TopBar.make_model(1, 0, grid)
	check(short_m.short and short_m.power_shape == "bolt_slash" and short_m.battery_low and short_m.battery_shape == "warning_bar" and short_m.unlinked_icon,
		"short power, low battery and unlinked counts carry shapes/icons as well as colour (#383)")
	check(AlertStrip.severity_shape("warn") == "triangle" and AlertStrip.severity_shape("info") == "circle"
		and AlertStrip.severity_shape("warn") != AlertStrip.severity_shape("info"),
		"alert severities use distinct shapes (warn=triangle, info=circle) (#383)")
	check(not TopBar.make_model(1, 0, null).has_power, "no grid: the pill hides power")
	grid._batteries.clear()
	pill_battery.free()
	check(not bar.has_method("speed_label") and not bar.get_property_list().any(func(prop: Dictionary) -> bool: return prop.name == "_btns"), "the top bar has no speed buttons or speed label")
	bar._process(0.0)
	var cluster_center := bar.position.x + (bar.size.x + bar.companion_width) * 0.5
	check(bar.position.y == TopBar.TOP and absf(cluster_center - bar.get_viewport_rect().size.x * 0.5) < 1.0, "the unified top bar cluster sits at the top centre")
	var drawer_span: Vector2 = hud.goal_overlay._drawer_span(bar.get_viewport_rect().size.x, 400.0)
	check(absf(drawer_span.x - (bar.position.x + GoalOverlay.DRAWER_INSET)) < 1.0
		and absf(drawer_span.y - maxf(240.0, bar.size.x + bar.companion_width - GoalOverlay.DRAWER_INSET * 2.0)) < 1.0,
		"the attached GoalOverlay drawer aligns flush with the unified TopBar cluster")
	GameClock.set_speed_index(1)
	# Toasts: messages fade away; a machine's status shows once when faced, not as a permanent line.
	hud.show_message("Saved")
	check(hud.message_toast() == "Saved", "a message shows as a toast")
	hud._process(TOAST_WAIT)
	check(hud.message_toast() == "", "the message toast goes away by itself")
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _free_cell_near(main.world, main.world.gen.spawn_cell + Vector2i(4, 4), [])
	var burner: Building = main.world.place_building("burner_gen", cell)
	check(main.world.building_at(cell) == burner, "the test burner stands in its cell")
	if burner != null:
		if hud.players.is_empty():  # an earlier test on this run may have emptied the list
			hud.players.append(p)
		p.target_cell = cell
		hud._process(0.01)
		check("no fuel" in hud.status_toast(0), "facing an empty burner shows a short 'no fuel' toast (%s)" % hud.status_toast(0))
		hud._process(TOAST_WAIT)
		check(hud.status_toast(0) == "", "the status toast fades instead of staying on screen")
		p.target_cell = cell + Vector2i(9, 9)
		hud._process(0.01)
		check(hud.status_toast(0) == "", "looking away clears the status toast")
	check(not FileAccess.get_file_as_string("res://scripts/ui/hud.gd").contains("_status_label"), "no permanent status label is left in the HUD")


## "Always show names": off by default, saved with the settings, the N key, and the capped, overlap-free tags.
const HUD_NAMES_CAP := 24  # keep in step with NAMES_CAP in hud.gd


func _test_fps_counter() -> void:
	var tag := "fps counter: "
	var saved := GameSettings.show_fps
	GameSettings.show_fps = false
	var counter := FpsCounter.new()
	add_child(counter)
	check(not counter.visible, tag + "hidden by default")
	var f3 := InputEventKey.new()
	f3.keycode = KEY_F3
	f3.pressed = true
	counter._unhandled_key_input(f3)
	check(counter.visible and GameSettings.show_fps, tag + "F3 shows it")
	GameSettings.show_fps = false
	GameSettings.load_and_apply()
	check(GameSettings.show_fps, tag + "the choice is saved and loaded back")
	for i in 5:
		counter._process(0.05)
	check(counter.label.text == "20 FPS  50.0 ms", tag + "shows FPS and frame time (%s)" % counter.label.text)
	check(counter.label.mouse_filter == Control.MOUSE_FILTER_IGNORE, tag + "does not block the mouse")
	counter._unhandled_key_input(f3)
	check(not counter.visible and not GameSettings.show_fps, tag + "F3 hides it again")
	GameSettings.show_fps = true  # as load_and_apply does after the counter already exists
	counter._process(0.0)
	check(counter.visible, tag + "a choice loaded after start-up shows it")
	GameSettings.show_fps = saved
	GameSettings.save()
	counter.free()


func _test_always_names() -> void:
	var tag := "always names: "
	var saved := GameSettings.always_names
	check(not saved, tag + "off by default")
	GameSettings.always_names = true
	GameSettings.save()
	GameSettings.always_names = false
	GameSettings.load_and_apply()
	check(GameSettings.always_names, tag + "saved and loaded back")
	GameSettings.always_names = false
	GameSettings.save()
	GameSettings.load_and_apply()
	check(not GameSettings.always_names, tag + "off again after saving off")
	check(InputMap.has_action("toggle_names") and InputMap.action_get_events("toggle_names").any(
		func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == KEY_N), tag + "N is bound")
	var cands: Array[Dictionary] = []
	for i in 40:
		cands.append({"rank": i % 4, "dist": float(i), "i": i})
	var picked := TagLayout.pick(cands, HUD_NAMES_CAP)
	check(picked.size() == HUD_NAMES_CAP, tag + "capped at %d" % HUD_NAMES_CAP)
	check(picked[0].rank == 0 and picked[9].rank == 0 and picked[10].rank == 1, tag + "buildings first, then deposits")
	var wanted: Array[Rect2] = []
	for c in picked:
		wanted.append(Rect2(700, 400, 90, 24))  # all piled on one spot
	var laid := TagLayout.resolve(wanted, [] as Array[Rect2], Rect2(0, 0, 1600, 900))
	var kept: Array[Rect2] = []
	var overlap := false
	for r in laid:
		if TagLayout.blocked(r, kept, [] as Array[Rect2]):
			continue  # the hud drops a tag that finds no free spot
		for k in kept:
			overlap = overlap or r.intersects(k)
		kept.append(r)
	check(kept.size() >= 8 and not overlap, tag + "piled tags that are drawn never overlap")
	var main := await _fresh_run()
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var world: World = main.world
	var near: Array[Dictionary] = hud._scan_near_names(world)
	check(near.size() > 0, tag + "the scan finds names near the player")
	main.camera.snap_to_target()
	await get_tree().process_frame
	GameSettings.always_names = true
	hud._near_age = 1.0e9
	hud._queued_tags.clear()
	hud._queue_near_names(main.camera, world, {})
	check(hud._queued_tags.size() > 0 and hud._queued_tags.size() <= HUD_NAMES_CAP, tag + "queues between 1 and the cap")
	var hover: Dictionary = near[0]
	hud._queued_tags.clear()
	hud._queue_near_names(main.camera, world, {hover.cell: Color.WHITE})
	var dupes := 0
	for t in hud._queued_tags:
		if t.text == hover.text and t.at.distance_to(main.camera.unproject_position(Space.to_3d(hover.pos, world.terrain_view.height_at_px(hover.pos) + hover.h))) < 1.0:
			dupes += 1
	check(dupes == 0, tag + "a hovered thing is not tagged twice")
	hud._queued_tags.clear()
	GameSettings.always_names = false
	main.queue_free()


## #230: waypoint beacons and fast travel.
func _test_beacons() -> void:
	print("Waypoint beacons")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	check(not Buildings.is_unlocked("beacon", {"power_cell": true}) and Buildings.is_unlocked("beacon", {"power_cell": true, "focus_lens": true}), "the beacon unlocks with a power cell and a focus lens")
	for item: String in Items.ITEMS:
		world.note_item(item)
	var block := _open_block(world, POLE_BLOCK, 8)
	check(block.x >= 0, "found open ground for the beacon tests")
	if block.x < 0:
		main.queue_free()
		return
	var near := world.place_building("beacon", block + Vector2i(1, 1)) as Beacon
	var far := world.place_building("beacon", block + Vector2i(15, 1)) as Beacon
	p.global_position = world.center_of(near.cell + Vector2i.DOWN)
	p.inventory = Inventory.new(8)
	p.inventory.add("power_cell", 5)
	check(near.interact(p) == "Beacon 2 has no power link" and not p.travel.is_active() and p.inventory.count("power_cell") == 5, "travel to an unlinked destination is refused with a message")
	world.place_building("power_pole", far.cell + Vector2i.RIGHT)
	world.place_building("solar", far.cell + Vector2i(2, 0))
	GameClock.set_speed_index(1)
	near.interact(p)
	p.travel.tick(p, 0.5)
	GameClock.set_speed_index(0)
	var frozen := p.travel.fade_alpha()
	p.travel.tick(p, 5.0)
	check(frozen > 0.0 and p.travel.fade_alpha() == frozen and p.travel.is_active(), "pause freezes the fade")
	await get_tree().process_frame
	var fade: BeaconFade = main.get_node("BeaconFade")
	check(is_equal_approx(fade.rect.color.a, frozen), "the screen darkens with the fade")
	GameClock.set_speed_index(1)
	p.travel.tick(p, 0.25)
	check(Vector2(world.cell_of(p.global_position) - far.cell).length() <= 1.5, "the player is at the target beacon within 1.5 s")
	check(main.camera.focus_px().distance_to(p.global_position) < World.TILE * 2, "the camera follows the jump")
	p.travel.tick(p, 0.75)
	check(not p.travel.is_active() and p.travel.fade_alpha() == 0.0, "the fade ends after 1.5 s")
	check(p.inventory.count("power_cell") == 4 and p.travel.cooldown_left > 0.0, "a 14 cell trip costs 1 power cell and starts the cooldown")
	GameClock.set_speed_index(0)
	var from := Beacon.new()
	var to := Beacon.new()
	to.cell = Vector2i(40, 0)
	var at_forty := BeaconTravel.cost(from, to)
	to.cell = Vector2i(41, 0)
	check(at_forty == 1 and BeaconTravel.cost(from, to) == 2, "1 power cell per 40 cells: 40 costs 1, 41 costs 2")
	from.free()
	to.free()
	p.travel.cooldown_left = BeaconTravel.COOLDOWN
	GameClock.set_speed_index(1)
	p.travel.tick(p, 19.0)
	var early := p.travel.start(p, far, near)
	p.travel.tick(p, 1.0)
	check(early.begins_with("Beacon recharging") and p.travel.cooldown_left == 0.0, "the cooldown lasts 20 s")
	GameClock.set_speed_index(0)
	far.rename("North mine")
	var data: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(data)
	var names := Beacon.all(world).map(func(b: Beacon) -> String: return b.beacon_name)
	check(names == ["Beacon 1", "North mine"], "beacon names and the list survive save and load")
	for i in 6:
		world.place_building("beacon", block + Vector2i(2 + i, 6))
	check(Beacon.all(world).size() == 8 and world.placement_error("beacon", block + Vector2i(10, 6)) == "Only 8 of these can stand", "no more than 8 beacons")
	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


func _test_hud_names(main: Node) -> void:
	print("HUD names and help")
	for t in Items.DEPOSITS:
		check(Items.DEPOSIT_NAMES.has(t), "deposit %s has a display name" % t)
	check(Items.deposit_name("iron") == "Iron deposit", "deposit name lookup")
	var hud = main.hud
	var tv: TerrainView = main.world.terrain_view
	check(tv.zone_img.get_width() == WorldGen.SIZE and tv.zone_img.get_height() == WorldGen.SIZE, "zone_tex matches the map size")
	var vein_cell := Vector2i(-1, -1)
	for z in main.world.gen.zones:
		if z.type == "vein":
			vein_cell = z.centre
			break
	check(tv.zone_img.get_pixelv(vein_cell).a > 0.0, "a vein cell has a non-empty zone texel")
	check(tv.zone_overlay_target == 0.0, "zone overlay is off by default")
	var zkey := InputEventAction.new()
	zkey.action = "toggle_zones"
	zkey.pressed = true
	tv._unhandled_input(zkey)
	check(tv.zone_overlay_target == 1.0, "Z turns the zone overlay on")
	tv._process(0.3)
	check(tv.zone_overlay == 1.0, "overlay fades in within 0.25 s")
	tv._unhandled_input(zkey)
	check(tv.zone_overlay_target == 0.0, "Z turns the zone overlay off")
	var help: Label = hud._help
	check(not help.visible, "help text is hidden by default")
	var key := InputEventAction.new()
	key.action = "toggle_help"
	key.pressed = true
	hud._unhandled_input(key)
	check(help.visible, "H shows the help text")
	hud._unhandled_input(key)
	check(not help.visible, "H hides the help text again")
	check("Make group" in help.text and "15 Rock" in help.text and "5 Iron ore" in help.text, "help lists the smelter group and its first cost")
	var smelter_def: Dictionary = Buildings.def("smelter").duplicate()
	smelter_def.cost = {"regolith": 21, "iron_ore": 7}
	Buildings.test_defs["smelter"] = smelter_def
	check("21 Rock" in hud.help_text() and "7 Iron ore" in hud.help_text(), "help smelter line follows the building data")
	Buildings.test_defs.clear()
	await _test_top_bar(main)
	print("Status lamps")
	_test_status_lamps(main)


func _bar_click(bar: InventoryBar, local_pos: Vector2, button: MouseButton, ctrl := false, shift := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = local_pos
	ev.global_position = bar.global_position + local_pos
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	bar._gui_input(ev)


## #388: Ctrl-click moves 100%, Shift-click moves 50% (rounded up), right-click moves 1 item, sort button sorts the bag.
func _test_stack_split_clicks(main: Node) -> void:
	print("Stack split clicks")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var bar: InventoryBar = main.hud.bars[0]
	var saved_target := p.target_cell
	var saved_menu := GameSession.menu_open
	GameSession.menu_open = false

	var cell := _free_cell_near(world, world.gen.spawn_cell + Vector2i(5, 5), [])
	var crate: Building = world.place_building("crate", cell)
	p.target_cell = cell
	crate.storage.clear()
	p.inventory.clear()

	# Helper unit checks for odd rounding
	check(InventoryBar.transfer_amount(5, false, true, false) == 3 and InventoryBar.transfer_amount(3, false, true, false) == 2
		and InventoryBar.transfer_amount(1, false, true, false) == 1 and InventoryBar.transfer_amount(10, true, false, false) == 10
		and InventoryBar.transfer_amount(10, false, false, true) == 1,
		"transfer_amount matches 100%, 50% rounded up, and 1 item")

	# Right-click moves 1 item
	p.inventory.slots[0] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
	check(p.inventory.count("regolith") == 4 and crate.storage.count("regolith") == 1,
		"right-click moves 1 item to faced crate")

	# Shift-click moves 50% rounded up (5 -> 3)
	p.inventory.clear()
	crate.storage.clear()
	p.inventory.slots[0] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, false, true)
	check(p.inventory.count("regolith") == 2 and crate.storage.count("regolith") == 3,
		"Shift-click moves half of odd stack (5 -> 3 moved, 2 left)")

	# Ctrl-click moves 100%
	p.inventory.clear()
	crate.storage.clear()
	p.inventory.slots[0] = {"id": "iron_ore", "count": 17}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("iron_ore") == 0 and crate.storage.count("iron_ore") == 17,
		"Ctrl-click moves entire stack (17 -> 17 moved, 0 left)")

	# Full destination loses or duplicates nothing
	p.inventory.clear()
	crate.storage.clear()
	for i in crate.storage.slots.size():
		crate.storage.slots[i] = {"id": "glass", "count": Inventory.STACK_MAX}
	crate.storage.slots[0] = {"id": "regolith", "count": Inventory.STACK_MAX - 2}
	p.inventory.slots[0] = {"id": "regolith", "count": 10}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("regolith") == 8 and crate.storage.count("regolith") == Inventory.STACK_MAX,
		"nearly full destination takes only what fits and keeps overflow in bag")
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
	check(p.inventory.count("regolith") == 8 and crate.storage.count("regolith") == Inventory.STACK_MAX,
		"full destination rejects transfer with zero item loss")

	# No storage targeted leaves items untouched
	p.target_cell = cell + Vector2i(20, 20)
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("regolith") == 8, "Ctrl-click without faced storage keeps all items")

	# Sort button uses Inventory.sort()
	p.target_cell = cell
	p.inventory.clear()
	p.inventory.slots[2] = {"id": "glass", "count": 2}
	p.inventory.slots[4] = {"id": "regolith", "count": 10}
	p.inventory.slots[6] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.sort_rect().get_center(), MOUSE_BUTTON_LEFT)
	check(p.inventory.slots[0] == {"id": "regolith", "count": 15} and p.inventory.slots[1] == {"id": "glass", "count": 2},
		"sort button merges and sorts bag deterministically")

	# Works across UI scales 80% to 150%
	var window := main.get_viewport() as Window
	var saved_scale := window.content_scale_factor if window != null else 1.0
	var scale_ok := true
	for s: float in [0.8, 1.0, 1.25, 1.5]:
		if window != null:
			window.content_scale_factor = s
		main.hud._fit_bars(Vector2(1600, 900) / s)
		crate.storage.clear()
		p.inventory.clear()
		p.inventory.slots[0] = {"id": "iron_ore", "count": 7}
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, false, true)
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
		scale_ok = scale_ok and p.inventory.count("iron_ore") == 0 and crate.storage.count("iron_ore") == 7
	if window != null:
		window.content_scale_factor = saved_scale
	check(scale_ok, "Ctrl, Shift and right-click transfers work at UI scale 80% to 150%")

	world.remove_building(cell)
	p.target_cell = saved_target
	GameSession.menu_open = saved_menu
	p.inventory.clear()


const MAP_SHIFT := 100.0  # px the minimap is moved sideways to see the bars follow it


## #613: the inventory frames and quick hotbar keep clear of the minimap and each other.
func _test_bars_clear_minimap(main: Node) -> void:
	print("Bars clear of the minimap")
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var second := GameSession.character_for(2)
	main.spawn_player(2, second.suit, second.accent)
	var p2: Player = hud.players[1]
	var minimap: Minimap = hud.minimap
	var bad: Array[String] = _bar_layouts(hud, [p, p2])

	var view := Vector2(1600, 900)
	var bar: InventoryBar = hud.bars[0]
	var bar2: InventoryBar = hud.bars[1]
	p.wear("backpack", 2)
	p2.wear("backpack", 2)
	var home := minimap.position
	hud._fit_bars(view)
	var right_by_map: float = bar2.get_rect().end.x
	minimap.position.x -= MAP_SHIFT
	hud._fit_bars(view)
	var right_moved: float = bar2.get_rect().end.x
	minimap.visible = false
	hud._fit_bars(view)
	var right_hidden: float = bar2.get_rect().end.x
	minimap.visible = true
	minimap.position = home
	hud._fit_bars(view)
	check(is_equal_approx(right_moved, right_by_map - MAP_SHIFT) and right_hidden > right_by_map,
		"the bars' room follows the minimap when it moves (%.0f to %.0f) or hides (%.0f)" % [right_by_map, right_moved, right_hidden])

	var last := p.inventory.slots.size() - 1
	p.inventory.clear()
	p.inventory.slots[last] = {"id": "boots_1", "count": 1}
	var hovered := bar.hover_text(bar.slot_rect(last).get_center())
	var saved_menu := GameSession.menu_open
	GameSession.menu_open = false
	_bar_click(bar, bar.slot_rect(last).get_center(), MOUSE_BUTTON_LEFT)
	var equipped: bool = p.gear.boots == 1
	p.inventory.clear()
	p.inventory.slots[last] = {"id": "regolith", "count": 2}
	_bar_click(bar, bar.sort_rect().get_center(), MOUSE_BUTTON_LEFT)
	GameSession.menu_open = saved_menu
	check(bar.rows == InventoryBar.WRAPPED_ROWS and hovered.begins_with(Items.item_name("boots_1")) and equipped
		and p.inventory.slots[0] == {"id": "regolith", "count": 2},
		"on a wrapped bar, second-row equip and sort clicks land on what is drawn")

	hud.remove_player(p2)
	bad.append_array(_bar_layouts(hud, [p]))
	check(bad.is_empty(), "8, 12 and 16 slots at 1280x720 and 1600x900, solo and co-op: frames and hotbar never meet the minimap or each other %s" % [bad])
	p.wear("backpack", 0)
	p.wear("boots", 0)
	p.inventory.clear()


## The overlaps with every backpack tier on `wearers`, at both screen sizes.
func _bar_layouts(hud: CanvasLayer, wearers: Array) -> Array[String]:
	var out: Array[String] = []
	for view: Vector2 in [Vector2(1280, 720), Vector2(1600, 900)]:
		for tier in Gear.max_tier("backpack") + 1:
			for wearer: Player in wearers:
				wearer.wear("backpack", tier)
			hud._fit_bars(view)
			out.append_array(_bar_overlaps(hud, view))
	return out


## One line per pair of HUD rects that meet, and per bar frame that leaves the screen.
func _bar_overlaps(hud: CanvasLayer, view: Vector2) -> Array[String]:
	var rects := {
		"minimap": hud.minimap_rect(view),
		"hotbar": Rect2(Vector2(hud.hotbar.left, hud.hotbar.bottom - QuickHotbar.frame_size(Player.HOTBAR_SIZE).y), QuickHotbar.frame_size(Player.HOTBAR_SIZE)),
	}
	for i in hud.bars.size():
		var bar: InventoryBar = hud.bars[i]
		rects["inventory %d" % (i + 1)] = Rect2(bar.position + bar.inventory_frame().position, bar.inventory_frame().size)
		rects["gear %d" % (i + 1)] = Rect2(bar.position + bar.gear_frame().position, bar.gear_frame().size)
	var out: Array[String] = []
	var names := rects.keys()
	for i in names.size():
		var r: Rect2 = rects[names[i]]
		var at := "%s, %d slots, %d players" % [view, hud.players[0].inventory.slots.size(), hud.players.size()]
		if not Rect2(Vector2.ZERO, view).encloses(r):
			out.append("%s off screen at %s" % [names[i], at])
		for j in range(i + 1, names.size()):
			if r.intersects(rects[names[j]]):
				out.append("%s meets %s at %s" % [names[i], names[j], at])
	return out


## #381: HUD, TopBar, InventoryBar, BuildMenu, and Minimap stay inside 1920x1080 and 1280x720 across 80%-150%.
func _test_ui_scale_bounds(main: Node) -> void:
	print("UI scale bounds")
	var window := main.get_viewport() as Window
	var saved_scale := GameSettings.ui_scale
	var saved_content_scale := window.content_scale_factor if window != null else 1.0
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud = main.hud
	var bar: InventoryBar = hud.bars[0]
	var menu: BuildMenu = hud.menus[0]
	var top_bar: TopBar = hud.top_bar
	var prev_state := p.build_state
	p.build_state = Player.BuildState.MENU
	var clipped := []
	for res: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720)]:
		for pct in [80, 90, 100, 110, 120, 130, 140, 150]:
			var s := float(pct) / 100.0
			GameSettings.ui_scale = s
			GameSettings.apply_ui_scale(window)
			# With stretch/mode="canvas_items" and aspect="expand" on 1600x900 base, both 16:9 sizes map to 1600x900 / s.
			var target_view := Vector2(1600.0, 900.0) / s
			var target_bounds := Rect2(Vector2.ZERO, target_view).grow(1.0)
			top_bar._process(0.0)
			hud._fit_bars(target_view)
			menu._place_dock()
			var vp_bounds := Rect2(Vector2.ZERO, menu.get_viewport_rect().size).grow(1.0)
			var bar_rect := Rect2(bar.position, bar.size)
			var menu_rect := Rect2(menu.position, menu.size)
			var top_rect := Rect2(top_bar.position, top_bar.size)
			if not target_bounds.encloses(bar_rect):
				clipped.append("%dx%d @ %d%% InventoryBar %s outside %s" % [int(res.x), int(res.y), pct, bar_rect, target_view])
			if not vp_bounds.encloses(menu_rect) or menu_rect.size.x > target_view.x - BuildMenu.MARGIN or menu_rect.size.y > target_view.y - BuildMenu.BOTTOM - BuildMenu.MARGIN:
				clipped.append("%dx%d @ %d%% BuildMenu %s exceeds %s (vp %s)" % [int(res.x), int(res.y), pct, menu_rect, target_view, vp_bounds.size])
			if not vp_bounds.encloses(top_rect) or top_rect.size.x > target_view.x:
				clipped.append("%dx%d @ %d%% TopBar %s exceeds %s (vp %s)" % [int(res.x), int(res.y), pct, top_rect, target_view, vp_bounds.size])
	p.build_state = prev_state
	GameSettings.ui_scale = saved_scale
	if window != null:
		window.content_scale_factor = saved_content_scale
	check(clipped.is_empty(), "HUD and BuildMenu fit inside 1920x1080 and 1280x720 at 80%-150% (%s)" % [clipped])


## #525: with the clock stopped the pill is not redrawn and the goal chip only looks for changes on its timer.
func _test_idle_redraws(main: Node) -> void:
	print("Idle HUD redraws")
	var bar: TopBar = main.hud.top_bar
	var overlay: GoalOverlay = main.hud.goal_overlay
	overlay.toasts.clear()
	GameClock.set_speed_index(0)
	await get_tree().create_timer(GoalOverlay.SLIDE_SECONDS * 2.0).timeout
	var draws := {"bar": 0, "goal": 0}
	bar.draw.connect(func() -> void: draws.bar += 1)
	overlay.draw.connect(func() -> void: draws.goal += 1)
	const IDLE_SECONDS := 0.5
	await get_tree().create_timer(IDLE_SECONDS).timeout
	var allowed := int(IDLE_SECONDS / GoalOverlay.REFRESH_SECONDS) + 1
	check(draws.bar == 0 and draws.goal >= 1 and draws.goal <= allowed,
		"an idle HUD leaves the pill alone and checks the goal chip on its timer (%s in %.1f s)" % [draws, IDLE_SECONDS])
	GameClock.elapsed += GameClock.DAY_LENGTH / 24.0  # one game hour
	for i in 3:
		await get_tree().process_frame
	check(draws.bar == 1 and bar._model.time_text == "%02d:%02d" % [GameClock.minutes_of_day() / 60, GameClock.minutes_of_day() % 60],
		"the pill is redrawn once when the clock moves on (%d, %s)" % [draws.bar, bar._model.time_text])
	draws.goal = 0
	overlay.show_toast("Test")
	for i in 5:
		await get_tree().process_frame
	check(draws.goal >= 4, "a toast still animates on every frame (%d)" % draws.goal)
	overlay.toasts.clear()


## #382: HUD goal hint line scales font size and box height for small, normal and large.
func _test_hint_text_size(main: Node) -> void:
	print("Hint text size")
	var overlay: GoalOverlay = main.hud.goal_overlay
	var saved := GameSettings.hint_text_size
	var sample_hint := "Mine rock or iron ore nearby with Space to complete the first goal."
	var fonts: Array[int] = []
	var heights: Array[float] = []
	for key: String in ["small", "normal", "large"]:
		GameSettings.hint_text_size = key
		fonts.append(overlay.hint_font_size())
		heights.append(overlay.hint_box_height(sample_hint, 420.0))
	GameSettings.hint_text_size = saved
	check(fonts == [11, 13, 17] and heights[0] < heights[1] and heights[1] < heights[2],
		"goal hint line scales across small, normal and large (fonts=%s heights=%s)" % [fonts, heights])
