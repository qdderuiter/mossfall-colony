extends "res://tests/test_base.gd"
## The alerts board.


func run() -> bool:
	await _test_alerts()
	return true


const BATTERY_CAPACITY := 600.0  # keep in step with CAPACITY in battery.gd


## Colony alerts (#184): the table, each alert firing and clearing, grouping, the strip, camera click, mute.
func _test_alerts() -> void:
	var tag := "alerts: "
	for id: String in Alerts.ALERTS:
		var row: Dictionary = Alerts.ALERTS[id]
		var ok: bool = row.has_all(["short", "text", "text_one", "severity", "check", "cooldown", "glyph"]) \
			and row.severity in ["info", "warn"] and float(row.cooldown) >= 0.0 and float(row.cooldown) <= 1.0
		check(ok and Alerts.text_of(id, 3).contains("3"), tag + "table row %s is valid" % id)
	GameSettings.muted_alerts.clear()
	GameSettings.alert_chime = false
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var near := world.cell_of(p.global_position)
	var board := Alerts.new()
	var now := 100.0
	board.update(world, now)
	var base_hits := board.hits.size()
	# Drills full: fires with the drill, clears when emptied; three group into one row.
	var spots: Array[Vector2i] = []
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			spots.append(c)
			if spots.size() == 3:
				break
	check(spots.size() == 3, tag + "three iron deposits to drill")
	var drills: Array[Drill] = []
	for c in spots:
		drills.append(world.place_building("drill", c) as Drill)
	board.update(world, now)
	check(_alert_count(board, "drill_full") == 0, tag + "no drill alert while the drills are empty")
	for d in drills:
		for i in Drill.CAPACITY:
			d.storage.add(d.item_id())
	board.update(world, now + 0.1)
	check(_alert_count(board, "drill_full") == 3, tag + "three full drills fire, within 2 s of the condition")
	var rows := board.groups()
	var drill_row: Dictionary = rows.filter(func(g: Dictionary) -> bool: return g.id == "drill_full")[0]
	check(drill_row.text == "3 drills full" and drill_row.targets.size() == 3, tag + "same-type alerts group as '3 drills full'")
	drills[0].take_item(drills[0].item_id(), 5)
	board.update(world, now + 1.0)
	check(_alert_count(board, "drill_full") == 2, tag + "a drill alert clears when that drill is emptied")
	# Machine without input: needs its cooldown to hold first.
	var sm_cell := _spot_near(world, "smelter", near + Vector2i(6, 0))
	var sm := world.place_building("smelter", sm_cell) as Machine
	sm.set_recipe("iron_plate")
	board.update(world, now + 2.0)
	check(_alert_count(board, "machine_idle") == 0, tag + "a machine with no input waits out its cooldown first")
	board.update(world, now + 2.0 + float(Alerts.ALERTS.machine_idle.cooldown))
	check(_alert_count(board, "machine_idle") == 1, tag + "machine with no input fires within 2 s")
	for item: String in sm._recipe()["in"]:
		sm.inputs[item] = sm._recipe()["in"][item]
	board.update(world, now + 4.0)
	check(_alert_count(board, "machine_idle") == 0, tag + "machine alert clears when fed")
	# Crate full.
	var crate := world.place_building("crate", _spot_near(world, "crate", near + Vector2i(-6, 0)))
	board.update(world, now + 5.0)
	check(_alert_count(board, "storage_full") == 0, tag + "an empty crate is quiet")
	for slot in crate.storage.slots.size():
		crate.storage.add("iron_ore", Inventory.STACK_MAX)
	board.update(world, now + 5.1)
	check(_alert_count(board, "storage_full") == 1, tag + "a full crate fires")
	crate.storage.clear()
	board.update(world, now + 5.2)
	check(_alert_count(board, "storage_full") == 0, tag + "and clears when emptied")
	# Pantry: only a house with someone living in it.
	var hab := world.place_building("habitat", _spot_near(world, "habitat", near + Vector2i(0, 6))) as Habitat
	board.update(world, now + 6.0)
	check(_alert_count(board, "pantry_empty") == 0, tag + "an empty house with nobody in it is quiet")
	var s := world.colony.spawn_settler(hab)
	hab.pantry = 0
	board.update(world, now + 6.1)
	check(_alert_count(board, "pantry_empty") == 1, tag + "empty pantry with a resident fires")
	hab.pantry = Habitat.PANTRY_MAX
	board.update(world, now + 6.2)
	check(_alert_count(board, "pantry_empty") == 0, tag + "and clears when stocked")
	world.colony.remove_settler(s)
	# Battery empty at dusk.
	var bat := world.place_building("battery", _spot_near(world, "battery", near + Vector2i(6, 6)))
	world.power.stored = 0.0
	GameClock.elapsed = (GameClock.DAY_LENGTH * 0.5 - GameClock.START_TIME * GameClock.DAY_LENGTH)  # noon
	board.update(world, now + 7.0)
	check(_alert_count(board, "battery_empty") == 0, tag + "an empty battery by day is quiet")
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.9 - GameClock.START_TIME)  # about 21:36
	board.update(world, now + 7.1)
	board.update(world, now + 7.1 + float(Alerts.ALERTS.battery_empty.cooldown))
	check(_alert_count(board, "battery_empty") == 1, tag + "an empty battery at night fires")
	world.power.stored = BATTERY_CAPACITY
	board.update(world, now + 9.0)
	check(_alert_count(board, "battery_empty") == 0, tag + "and clears when charged")
	# The scan asks each building only the checks that fit it, so every check in the table needs a building that gets it.
	var depot := world.place_building("depot", _spot_near(world, "depot", near + Vector2i(-6, 6)))
	var asked := {"storm_warning": true}  # the sky's, not a building's
	for b: Building in [drills[0], sm, crate, hab, bat, depot]:
		for kind: String in Alerts._checks_of(b):
			asked[kind] = true
	for id: String in Alerts.ALERTS:
		check(asked.has(Alerts.ALERTS[id].check), tag + "some building is asked about %s" % id)
	check(Alerts._checks_of(depot) == (["storage_full", "route_blocked"] as Array[String]), tag + "a depot is asked about its storage and its route")
	# Storm warning: find a day where dust_storm is on and stand 6 hours before it.
	var storm_hour := -1.0
	for day in range(1, 40):
		if Weather.is_on_day(Weather.world_seed, "dust_storm", day):
			storm_hour = Weather.start_hour("dust_storm", day)
			break
	check(storm_hour > 0.0, tag + "the seed has a dust storm to warn about")
	var hour_of_day := fposmod(storm_hour - 6.0, 24.0)
	var day_index := floorf((storm_hour - 6.0) / 24.0)
	GameClock.elapsed = (day_index + hour_of_day / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	board.update(world, now + 10.0)
	check(_alert_count(board, "storm_warning") == 1, tag + "a dust storm warning fires ahead of the storm")
	GameClock.elapsed = (day_index + (hour_of_day - 30.0 + 24.0) / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	board.update(world, now + 11.0)
	check(_alert_count(board, "storm_warning") == 0 or Weather.warning(Weather.world_seed, GameClock.absolute_hours()).get("id", "") == "dust_storm",
		tag + "the warning clears with the weather")
	# Collapse: more than MAX_SHOWN types leaves +N.
	var many := Alerts.new()
	for id: String in Alerts.ALERTS:
		many.hits.append({"id": id, "key": id, "px": Vector2.ZERO})
	var fake_ids := Alerts.ALERTS.keys()
	check(many.shown().rows.size() == mini(fake_ids.size(), Alerts.MAX_SHOWN) and Alerts.MAX_SHOWN == 6, tag + "at most 6 icons show")
	check(many.shown(4).rows.size() == 4 and many.shown(4).more == fake_ids.size() - 4, tag + "extra alert types collapse into a +N chip")
	# The strip: shows rows, click centres the camera on the nearest target within 0.5 s.
	var strip: AlertStrip = main.hud.alert_strip
	strip.world = world
	GameClock.elapsed = 0.0
	world.power.stored = BATTERY_CAPACITY
	strip.refresh()
	var strip_rows: Array = strip.shown.rows
	var drill_i := -1
	for i in strip_rows.size():
		if strip_rows[i].id == "drill_full":
			drill_i = i
	check(drill_i >= 0 and strip.size.y > 0.0, tag + "the strip shows the drill alert")
	var cam: CameraRig = main.camera
	cam.snap_to_target()
	var near_px := Vector2(1.0e9, 1.0e9)
	for t: Vector2 in strip_rows[drill_i].targets:
		if t.distance_to(p.global_position) < near_px.distance_to(p.global_position):
			near_px = t
	strip.click_row(drill_i)
	for i in 30:  # 0.5 s at 60 fps
		await get_tree().process_frame
	check(cam.focus_px().distance_to(near_px) < World.TILE * 0.5, tag + "click centres the camera on the nearest target within 0.5 s")
	var strip_rect := Rect2(AlertStrip.POS, Vector2(AlertStrip.ICON, strip.size.y))
	var menu: BuildMenu = main.hud.menus[0]
	var top_bar: TopBar = main.hud.top_bar
	p.build_state = Player.BuildState.MENU
	await get_tree().process_frame
	for view in [Vector2(1600, 900), Vector2(1280, 720)]:
		main.hud._fit_bars(view)
		menu._place_dock(view)
		var dock_top: float = menu.dock_rect().position.y
		var bar_rect := Rect2(Vector2((view.x - top_bar.size.x) * 0.5, TopBar.TOP), top_bar.size)
		var chip_rect := Rect2(Vector2((view.x - GoalOverlay.LINE_MAX_W) * 0.5, GoalOverlay.TOAST_Y), Vector2(GoalOverlay.LINE_MAX_W, 120.0))
		var tall_rect := Rect2(AlertStrip.POS, Vector2(AlertStrip.ICON + 260.0, (Alerts.MAX_SHOWN + 1) * (AlertStrip.ICON + AlertStrip.GAP)))
		check(strip_rect.end.y < dock_top and tall_rect.end.y < dock_top and not strip_rect.intersects(bar_rect) and not tall_rect.intersects(bar_rect)
			and not tall_rect.intersects(chip_rect) and strip_rect.position.y > 30.0,
			tag + "strip clear of the top bar, goal chip and build dock at %dx%d" % [view.x, view.y])
	await get_tree().process_frame
	await get_tree().process_frame
	check(menu.visible and not Rect2(strip.position, strip.size).intersects(menu.dock_rect()), tag + "the strip does not overlap an open build bar")
	p.build_state = Player.BuildState.NONE
	# Mute persists in settings.cfg; the chime is off by default.
	strip.mute("drill_full")
	GameSettings.muted_alerts.clear()
	GameSettings.load_and_apply()
	check("drill_full" in GameSettings.muted_alerts, tag + "the mute list is saved and loaded back")
	board.update(world, now + 20.0)
	check(_alert_count(board, "drill_full") == 0, tag + "a muted alert type is not shown")
	GameSettings.muted_alerts.clear()
	GameSettings.save()
	GameSettings.load_and_apply()
	check(not GameSettings.muted_alerts.has("drill_full") and not GameSettings.alert_chime, tag + "unmuted again, chime off by default")
	GameClock.elapsed = 0.0
	main.queue_free()


func _alert_count(board: Alerts, id: String) -> int:
	var n := 0
	for h in board.hits:
		if h.id == id:
			n += 1
	return n
