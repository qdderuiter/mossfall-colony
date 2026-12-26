extends "res://tests/test_base.gd"
## Settler identity, jobs, needs and festival.


func run() -> bool:
	await _test_settler_identity()
	await _test_settler_jobs()
	await _test_settler_needs_card()
	await _test_rename_colonists()
	await _test_festival()
	return true


## Steps the clock and the settlers together for `seconds` game seconds.
func _work_for(settlers: Array, seconds: float) -> void:
	var dt := 0.5
	for i in int(seconds / dt):
		GameClock.elapsed += dt
		for s: Settler in settlers:
			s.step(dt)


## A mineral deposit (no tree) well inside the eighth of the compass around `direction`, seen from `from`.
func _deposit_toward(world: World, from: Vector2i, direction: Vector2) -> Vector2i:
	for c: Vector2i in world.gen.deposits:
		if not Items.is_tree(world.gen.deposits[c].type) and absf(direction.angle_to(Vector2(c - from))) < TAU / 32.0:
			return c
	return Settler.NO_CELL


func _test_settler_jobs() -> void:
	print("Settler jobs (#178)")
	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	var hud = main.hud
	var panel: WorkPanel = hud.work_panel
	var workday := (Settler.WORK_END - Settler.WORK_START) / 24.0 * GameClock.DAY_LENGTH
	for item: String in Items.ITEMS:  # unlocks the habitat, silo and grow dome
		world.note_item(item)
	_set_day_hour(2, 9.0)
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(4, 3))) as Habitat
	hab.pantry = Habitat.PANTRY_MAX
	check(hab != null and world.gen.in_bounds(hab.cell), "the job tests have a habitat")
	check(Jobs.JOBS.keys() == ["technician", "hauler", "farmer", "prospector"] and Jobs.JOBS.values().all(func(r: Dictionary) -> bool: return r.name != "" and r.work.is_valid() and not r.icon.is_empty()), "JOBS has technician, hauler, farmer and prospector, each with a name, icon and behaviour")

	# Auto assignment.
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(4, -2))) as Machine
	var crew: Array[Settler] = [colony.spawn_settler(hab), colony.spawn_settler(hab), colony.spawn_settler(hab), colony.spawn_settler(hab)]
	for s in crew:
		s.traits.clear()
	colony.rebalance_if_needed()
	var ids := crew.map(func(s: Settler) -> String: return s.job_id)
	check(colony.auto_jobs and ids.count("technician") == 1 and ids.count("hauler") == 1 and ids.count("farmer") == 1 and ids.count("prospector") == 1, "auto is on by default: 4 settlers and 1 machine give 1 technician and one of each other job (%s)" % str(ids))

	# The work day.
	var drill_cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "" and (drill_cell.x < 0 or Vector2(c - hab.cell).length() < Vector2(drill_cell - hab.cell).length()):
			drill_cell = c
	_work_for(crew, 20.0)
	check(crew.all(func(s: Settler) -> bool: return not s.at_home), "by day every settler is out")
	_set_day_hour(2, 20.0)
	_work_for(crew, 90.0)
	check(crew.all(func(s: Settler) -> bool: return s.at_home and s.job == null and s.haul.is_empty() and s.prospect == Settler.NO_CELL) and smelter.tended_by == null, "after WORK_END every job stops and the settlers go home")
	_set_day_hour(3, 6.0)
	_work_for(crew, 5.0)
	check(crew.all(func(s: Settler) -> bool: return s.at_home), "before WORK_START nobody works")

	# Hauler: two chosen storages, no drone hub.
	for s in crew:
		colony.remove_settler(s)
	var from := world.place_building("crate", _spot_near(world, "crate", hab.cell + Vector2i(-4, 1)))
	var to := world.place_building("crate", _spot_near(world, "crate", hab.cell + Vector2i(6, 3)))
	from.storage.add("iron_plate", 40)
	var hauler := colony.spawn_settler(hab)
	hauler.traits.clear()
	colony.set_auto_jobs(false)
	hauler.set_job("hauler")
	panel.open(world)
	panel.set_route_end(hauler, false, from.cell)
	panel.set_route_end(hauler, true, to.cell)
	check(panel.route_boxes.has(hauler) and panel.route_boxes[hauler].size() == 2, "the hauler's row has a From and a To picker")
	_set_day_hour(4, Settler.WORK_START)
	_work_for([hauler], workday - 1.0)
	var moved: int = to.storage.count("iron_plate")
	var held: int = hauler.cargo.get("count", 0)
	check(world.find_building("drone_hub") == null and moved >= 10, "a hauler carries at least 10 items between two chosen storages in a day without a drone hub (%d)" % moved)
	check(moved + held + from.storage.count("iron_plate") == 40, "no item is lost or copied on the way")
	# Drill to silo, on auto.
	hauler.drop_job()
	hauler.return_cargo()
	world.remove_building(from.cell)
	world.remove_building(to.cell)
	world.note_item("iron_plate")
	var silo := world.place_building("silo", _spot_near(world, "silo", hab.cell + Vector2i(-5, 2)))
	var drill := world.place_building("drill", drill_cell) as Drill
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	panel.set_route_end(hauler, false, Settler.NO_CELL)
	panel.set_route_end(hauler, true, Settler.NO_CELL)
	_set_day_hour(5, Settler.WORK_START)
	_work_for([hauler], workday - 1.0)
	check(silo.storage.count(drill.item_id()) >= 10, "on auto a hauler empties a drill into the silo (%d)" % silo.storage.count(drill.item_id()))

	# Farmer.
	hauler.drop_job()
	hauler.return_cargo()
	_set_day_hour(6, 10.0)
	var dome := world.place_building("grow_dome", _spot_near(world, "grow_dome", hab.cell + Vector2i(-2, 5))) as Machine
	var farmer := hauler
	farmer.set_job("farmer")
	var plain := dome.tend_mult()
	_work_for([farmer], 60.0)
	check(farmer.job == dome and farmer.is_tending(dome) and is_equal_approx(dome.tend_mult(), plain * 1.25 * Mood.work_speed(farmer)), "a farmer raises a tended grow dome's output by 25%")
	farmer.set_job("technician")
	check(colony.may_tend(farmer, dome), "without a farmer a technician still tends the dome")
	var second := colony.spawn_settler(hab)
	second.set_job("farmer")
	check(not colony.may_tend(farmer, dome) and colony.may_tend(second, dome) and not colony.may_tend(second, smelter), "with a farmer the technician leaves the dome, and the farmer tends farms only")
	colony.remove_settler(second)
	# A technician only helps a linked machine.
	world.power.legacy_shared_grid = false
	var lone := world.place_building("smelter", _find_block(world, hab.cell + Vector2i(30, 0), 1, 1)) as Machine
	world.power.rebuild(world.buildings.values())
	check(not world.power.is_linked(lone) and not colony.may_tend(farmer, lone), "an unlinked machine is not tended")
	world.remove_building(lone.cell)
	world.power.legacy_shared_grid = true
	world.power.rebuild(world.buildings.values())

	# Work panel: every settler, and a job change within 5 game seconds.
	var other := colony.spawn_settler(hab)
	other.set_job("hauler")
	panel.refresh()
	check(panel.visible and panel.job_buttons.size() == colony.settlers.size() and panel.job_buttons.values().all(func(d: Dictionary) -> bool: return d.size() == Jobs.JOBS.size()), "the Work panel lists every settler with the four job icons")
	check(panel.job_buttons[farmer].technician.button_pressed and panel.activity_labels[farmer].text == farmer.activity_text(), "it lights the current job and says what the settler is doing")
	colony.set_auto_jobs(true)
	colony.rebalance_if_needed()
	panel.refresh()
	panel.job_buttons[farmer].farmer.pressed.emit()
	check(farmer.job_id == "farmer" and not colony.auto_jobs, "picking a job in the panel sets it and stops auto assignment")
	_work_for([farmer], 5.0)
	check(farmer.job == dome, "the new job takes effect within 5 game seconds (%s)" % farmer.activity_text())
	panel.close()
	colony.remove_settler(other)
	main.pause_menu.open()
	var work_buttons: Array = main.pause_menu._card.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b is NeonButton)
	check(work_buttons.size() == 1, "the colony card has a Work button")
	work_buttons[0].pressed.emit()
	check(panel.visible and not main.pause_menu.is_open, "the Work button leaves the menu and opens the panel")
	GameClock.set_speed_index(0)
	panel.close()

	# Prospector: at least one mark a day until none are left in range.
	farmer.set_job("prospector")
	var day := 7
	var every_day := true
	while colony.next_prospect(farmer) != Settler.NO_CELL and day < 60:
		_set_day_hour(day, Settler.WORK_START)
		var before := world.prospected.size()
		_work_for([farmer], workday - 1.0)
		every_day = every_day and world.prospected.size() > before
		day += 1
	check(every_day and world.prospected.size() > 0 and colony.next_prospect(farmer) == Settler.NO_CELL, "a prospector marks at least one deposit a day until none are left within %d cells (%d marks in %d days)" % [Colony.PROSPECT_RANGE, world.prospected.size(), day - 7])
	var list: DepositList = hud.deposit_list
	list.refresh()
	var rows := list.lines()
	check(list.visible and rows.size() == 1 + DepositList.SHOWN and rows[0].ends_with(str(DepositList.marked_cells(world).size())) and rows[1].contains("cells"), "the marks show in the HUD deposit list (%s)" % ", ".join(rows.slice(0, 2)))
	var right_edge := list.position.x + list.size.x
	check(is_equal_approx(right_edge, list.get_viewport_rect().size.x - DepositList.MARGIN) and list.position.y == DepositList.TOP and list.position.x > list.get_viewport_rect().size.x / 2.0, "the deposit list sits at the top right of the HUD")
	var shape := RegEx.create_from_string("^.+, \\d+ cells (%s)$" % "|".join(DepositList.DIRECTIONS))
	check(Array(rows.slice(1)).all(func(row: String) -> bool: return shape.search(row) != null), "every row names a deposit, its distance in cells and a direction (%s)" % rows[1])
	# Two marks in a known order: one due north of the pod, then one due east of it.
	var all_marks := world.prospected.duplicate()
	var pod := world.find_building("crash_pod")
	var north := _deposit_toward(world, pod.cell, Vector2.UP)
	var east := _deposit_toward(world, pod.cell, Vector2.RIGHT)
	check(north != Settler.NO_CELL and east != Settler.NO_CELL, "the map has a mineral deposit due north and due east of the pod")
	world.prospected.clear()
	world.prospected[north] = world.deposit_at(north).type
	world.prospected[east] = world.deposit_at(east).type
	list.refresh()
	rows = list.lines()
	var want_east := "%s, %d cells east" % [Items.deposit_name(world.prospected[east]), roundi(Vector2(east - pod.cell).length())]
	var want_north := "%s, %d cells north" % [Items.deposit_name(world.prospected[north]), roundi(Vector2(north - pod.cell).length())]
	check(rows.size() == 3 and rows[1] == want_east and rows[2] == want_north, "the newest mark is listed first, with distance and direction from the crash pod (%s)" % " / ".join(rows.slice(1)))
	world.prospected.clear()
	world.prospected.merge(all_marks)
	hud.colony_log.visible = true
	list.refresh()
	check(not list.visible, "the deposit list makes way for the colony log")
	hud.colony_log.visible = false
	var kept := world.prospected.duplicate()
	world.prospected.clear()
	list.refresh()
	check(not list.visible and list.lines().is_empty(), "with nothing marked there is no deposit list")
	world.prospected.merge(kept)

	# A job added at run time needs no other file.
	var ran := [false]
	Jobs.JOBS["stub"] = {"name": "Stub", "color": Color.WHITE, "icon": [[Vector2.ZERO, Vector2.ONE]],
		"work": func(_s: Settler, _dt: float) -> bool:
			ran[0] = true
			return true}
	_set_day_hour(day, 10.0)
	panel.open(world)
	panel.choose(farmer, "stub")
	_work_for([farmer], 1.0)
	check(ran[0] and panel.job_buttons[farmer].size() == 5, "adding a stub job is one row: the settler runs it and the panel offers it")
	panel.close()
	Jobs.JOBS.erase("stub")

	# Save and load.
	farmer.set_job("farmer")
	var mate := colony.spawn_settler(hab)
	mate.set_job("hauler")
	mate.haul_to = silo.cell
	var marks := world.prospected.size()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	var back := world.colony.settlers.map(func(s: Settler) -> String: return s.job_id)
	check(back == ["farmer", "hauler"] and world.colony.settlers[1].haul_to == silo.cell and not world.colony.auto_jobs and world.prospected.size() == marks, "job ids, the route, the switch and the marks are saved (%s)" % str(back))
	for sd: Dictionary in snap.colony.settlers:
		for key in ["job", "cargo", "route"]:
			sd.erase(key)
	snap.colony.erase("auto_jobs")
	snap.erase("prospected")
	world.restore(snap)
	world.colony.rebalance_if_needed()
	check(world.colony.settlers.size() == 2 and world.colony.settlers.all(func(s: Settler) -> bool: return s.job_id == "technician"), "an old save keeps its technicians")
	main.queue_free()
	await get_tree().process_frame


## Settler identity (#175): traits, arrivals with Accept and Wait, the card, old saves.
func _test_settler_identity() -> void:
	print("Settler identity")
	var ids: Array = SettlerTraits.TRAITS.keys()
	var table_ok := ids.size() >= 12
	for id: String in ids:
		var d: Dictionary = SettlerTraits.TRAITS[id]
		table_ok = table_ok and d.name != "" and d.text != "" and absf(float(d.value)) <= SettlerTraits.MAX_EFFECT and float(d.value) >= 0.0
	check(table_ok, "TRAITS has %d entries, each with a name, a line of text and an effect between 0 and +25%%" % ids.size())
	var same := true
	var pairs_ok := true
	for seed_value in [1, 42, 1234]:
		for index in range(6):
			var a := SettlerTraits.generate(seed_value, index)
			var b := SettlerTraits.generate(seed_value, index)
			same = same and a == b
			pairs_ok = pairs_ok and a.traits.size() == 2 and a.traits[0] != a.traits[1] and SettlerTraits.LIKES.has(a.like)
	check(same, "the same seed gives the same names, traits and colours (3 seeds)")
	check(pairs_ok, "every settler has 2 distinct traits and 1 liked item")

	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	var hud = main.hud
	for item: String in Items.ITEMS:  # unlocks the habitat and grow dome, else _spot_near finds no spot
		world.note_item(item)
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(4, 3))) as Habitat
	check(hab != null and world.gen.in_bounds(hab.cell), "the identity tests have a habitat")
	hab.pantry = 0
	GameClock.elapsed = GameClock.DAY_LENGTH * (7.0 / 24.0 - GameClock.START_TIME) + GameClock.DAY_LENGTH  # 07:00 of day 2
	check(colony.arrive().is_empty(), "no visitor without food in a pantry")
	hab.pantry = 1
	hab.residents = [null, null]
	check(colony.arrive().is_empty(), "no visitor without a free bed")
	hab.residents.clear()
	GameClock.elapsed = GameClock.DAY_LENGTH * (7.0 / 24.0 - GameClock.START_TIME)
	check(colony.arrive().is_empty(), "no visitor on day 1")
	GameClock.elapsed += GameClock.DAY_LENGTH
	var v := colony.arrive()
	check(v.size() == 1 and colony.visitor == v[0] and colony.settlers.is_empty(), "with a bed, food and day 2 a visitor arrives and waits")
	check(colony.arrive().is_empty(), "only one visitor waits at a time")
	check(v[0].traits.size() == 2 and v[0].like != "" and v[0].visitor, "the visitor already has traits and a liked item")
	var visitor_model: Node3D = main.views._settlers[v[0]].model
	var appearance := visitor_model.scene_file_path
	check(appearance == Characters.settler_model(v[0].settler_name), "visitor appears as the species assigned to their name")
	# Wait: stays up to a day, then asks again, never leaves.
	var asked: Array[String] = []
	colony.visitor_asked.connect(func(s: Settler) -> void: asked.append(s.settler_name))
	colony.wait_visitor()
	GameClock.elapsed += GameClock.DAY_LENGTH * 0.5
	colony.update()
	check(colony.visitor == v[0] and asked.is_empty(), "Wait keeps the visitor in the yard")
	GameClock.elapsed += GameClock.DAY_LENGTH * 0.6
	colony.update()
	check(colony.visitor == v[0] and asked.size() == 1 and is_instance_valid(v[0]), "after a day the visitor asks again and has not left")
	# Cadence: one arrival per 1 to 2 days, never above the bed count.
	check(colony.accept_visitor() and hab.residents.size() == 1 and colony.visitor == null, "Accept assigns the bed")
	hab.pantry = 5
	var day := GameClock.day_number()
	check(colony.arrive().is_empty(), "no second arrival on the same day (day %d)" % day)
	GameClock.elapsed += GameClock.DAY_LENGTH * float(Colony.ARRIVAL_GAP_MAX)
	var arrived2 := colony.arrive()
	hud.show_settler(arrived2[0])
	check(hud.settler_card.visible, "opening the visitor's card shows it (#443)")
	hud._on_card_accepted()
	check(arrived2.size() == 1 and hab.free_beds() == 0 and not hud.settler_card.visible, "accepting a new arrival assigns the last bed and closes the card (#443)")
	GameClock.elapsed += GameClock.DAY_LENGTH * 3.0
	check(colony.arrive().is_empty() and colony.settlers.size() == 2, "never more arrivals than beds")

	# The card and the machine numbers.
	var st: Settler = colony.settlers[0]
	st.traits.assign(["green_thumb", "shy"])
	hud.show_settler(st)
	var lines: PackedStringArray = hud.settler_card.lines()
	check(hud.settler_card.visible and lines[0] == st.settler_name and lines.size() == 6 and lines[1].contains("Green thumb") and lines[2].contains("Shy") and lines[3].begins_with("Now: ") and lines[4] == "Home: Habitat", "the settler card shows name, both traits with text, the activity and the home tier")
	check(hud.settler_card.get_child_count() > 0, "the card has a portrait row")
	var close_btn: Button = hud.settler_card.find_child("CloseButton", true, false)
	check(close_btn != null and close_btn.text == "×", "the settler card has a visible close button (#443)")
	hud.show_settler(st)
	check(not hud.settler_card.visible, "requesting the card for the already-shown settler closes it (#443)")
	hud.show_settler(st)
	check(hud.settler_card.visible, "requesting the card again reopens it (#443)")
	if close_btn != null:
		close_btn.pressed.emit()
		check(not hud.settler_card.visible, "pressing the close button closes the settler card (#443)")
	var dome := world.place_building("grow_dome", _spot_near(world, "grow_dome", hab.cell + Vector2i(-4, 0))) as Machine
	dome.tended_by = st
	st.job = dome
	st.at_home = false
	st.global_position = dome.global_position
	check(is_equal_approx(dome.tend_mult() / Weather.grow_mult_now(), (Building.TEND_BONUS + 0.25) * Mood.work_speed(st)) and dome.info_text().contains("+25% Green thumb"), "Green thumb shows +25%% on a grow dome (%s)" % dome.tended_text())
	st.traits.assign(["night_owl", "shy"])
	GameClock.elapsed = GameClock.DAY_LENGTH * (21.0 / 24.0 - GameClock.START_TIME)
	check(st.is_work_time(), "a Night owl still works at 21:00")
	st.traits.assign(["shy", "social"])
	check(not st.is_work_time(), "others stop at 19:00")

	# Save and load, new and old format.
	var snap := world.snapshot()
	check(snap.colony.settlers[0].traits.size() == 2 and snap.colony.settlers[0].like != "", "the save holds traits and the liked item")
	var traits_before: Array[String] = st.traits.duplicate()
	for sd: Dictionary in snap.colony.settlers:
		sd.erase("traits")
		sd.erase("like")
	world.restore(snap)
	var old_a: Array[String] = []
	for s in world.colony.settlers:
		old_a.append(SettlerTraits.names_text(s.traits))
	world.restore(snap)
	var old_b: Array[String] = []
	for s in world.colony.settlers:
		old_b.append(SettlerTraits.names_text(s.traits))
	var restored_model: Node3D = main.views._settlers[world.colony.settlers[0]].model
	check(restored_model.scene_file_path == appearance, "visitor keeps their species after moving in and loading an old save")
	var from_name := SettlerTraits.from_name(world.colony.settlers[0].settler_name)
	check(world.colony.settlers.size() == 2 and old_a == old_b and world.colony.settlers[0].traits.size() == 2 and world.colony.settlers[0].traits == from_name.traits and (world.find_building("habitat") as Habitat).residents.size() == 2, "an old save loads with traits derived from the name (the same every time) and keeps its beds")
	check(traits_before.size() == 2, "(sanity) traits were set before the save")
	main.queue_free()
	await get_tree().process_frame


## #478: custom colonist name in character select, settler rename on card, validation, hotkeys, save/load.
func _test_rename_colonists() -> void:
	print("Rename colonists and settlers (#478)")
	# 1. Sanitization rules: trim spaces, max 12 chars, empty falls back to previous.
	check(Characters.sanitize_name("  Aria  ", "Nova") == "Aria", "name trims leading/trailing spaces (#478)")
	check(Characters.sanitize_name("   ", "Nova") == "Nova", "empty/whitespace name keeps fallback (#478)")
	check(Characters.sanitize_name("AlexandriaVance", "Nova").length() == Characters.MAX_NAME_LEN,
		"name is capped at 12 characters (#478)")

	# 2. Custom name from GameSession becomes Player.colonist_name and survives save/load (old save safe).
	var prev_names := GameSession.character_names.duplicate()
	GameSession.set_character(1, "nova")
	GameSession.set_character_name(1, "  Astra  ")
	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	check(p.colonist_name == "Astra", "player colonist uses custom name from character select (#478)")
	var p_save: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	p.colonist_name = "Other"
	p.from_save(p_save)
	check(p.colonist_name == "Astra", "player colonist name survives save/load (#478)")
	p_save.erase("name")
	p.from_save(p_save)
	check(p.colonist_name == "Astra", "older player save without name keeps current name (#478)")
	GameSession.character_names = prev_names

	# 3. Settler rename updates card, Residents line, Tended by line, and survives save/load.
	var world: World = main.world
	var hab_spot := _open_block(world, Vector2i(2, 2), 3)
	var hab := world.place_building("habitat", hab_spot) as Habitat
	var st := world.colony.spawn_settler(hab)
	var dome_spot := _open_block(world, Vector2i(2, 2), 8)
	var dome := world.place_building("grow_dome", dome_spot) as Machine
	dome.tended_by = st
	st.job = dome
	st.at_home = false
	st.global_position = world.center_of(dome.cell)
	var hud: Node = main.hud
	hud.show_settler(st)
	hud.settler_card.begin_rename()
	check(GameSession.typing and hud.settler_card.name_input != null, "editing settler name enables typing lock (#478)")
	var before_pos := p.global_position
	var move_ev := InputEventAction.new()
	move_ev.action = "p1_right"
	move_ev.pressed = true
	Input.parse_input_event(move_ev)
	await get_tree().physics_frame
	check(p.global_position.is_equal_approx(before_pos), "hotkeys do nothing while typing a name (#478)")
	move_ev.pressed = false
	Input.parse_input_event(move_ev)
	# Global hotkeys (F9 quick_load, H toggle_help, Z toggle_zones, G toggle_stats, L toggle_log) stay locked while typing.
	var prev_help: bool = hud._help.visible
	var prev_zones: bool = world.terrain_view.zone_overlay_user
	var prev_log: bool = p.log_open
	var prev_restore := world.restore_count
	for act: String in ["quick_load", "toggle_help", "toggle_zones", "toggle_stats", "toggle_log"]:
		var ev := InputEventAction.new()
		ev.action = act
		ev.pressed = true
		main._unhandled_input(ev)
		hud._unhandled_input(ev)
		world.terrain_view._unhandled_input(ev)
		p._unhandled_input(ev)
	check(hud._help.visible == prev_help and world.terrain_view.zone_overlay_user == prev_zones
		and p.log_open == prev_log and world.restore_count == prev_restore,
		"global hotkeys (F9/H/Z/G/L) are locked while typing a name (#478)")
	# Esc cancels rename without closing the card.
	hud.settler_card.cancel_rename()
	check(hud.settler_card.visible and not GameSession.typing, "cancelling rename keeps card open and unlocks hotkeys (#478)")
	# Confirm updates name everywhere.
	hud.settler_card.begin_rename()
	var final_name: String = hud.settler_card.confirm_rename("  Zephyr  ")
	check(final_name == "Zephyr" and st.settler_name == "Zephyr" and not GameSession.typing,
		"confirming rename updates settler_name and clears typing lock (#478)")
	dome.tended_by = st
	st.job = dome
	st.at_home = false
	st.global_position = dome.global_position
	var panel_screen := HabitatScreen.new(p, hab)
	var panel_page := HabitatPage.new(panel_screen)
	var res_text := panel_page.state_text()
	panel_page.free()
	var tend_text := dome.tended_text()
	check(res_text.contains("Zephyr") and tend_text.contains("Zephyr"),
		"rename updates the panel's resident line and the Tended by line (#478: '%s' | '%s' dome=%s st=%s)" % [res_text, tend_text, dome.cell, world.cell_of(st.global_position)])
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	var restored_name := world.colony.settlers[0].settler_name if not world.colony.settlers.is_empty() else ""
	check(world.colony.settlers.size() == 1 and restored_name == "Zephyr",
		"renamed settler survives world snapshot/restore (#478)")
	main.queue_free()
	await get_tree().process_frame


## #445: needs and mood bars with the two biggest reasons on a resident's card.
func _test_settler_needs_card() -> void:
	print("Settler needs card")
	var main := await _fresh_run()
	var world: World = main.world
	var card: SettlerCard = main.hud.settler_card
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(4, 3))) as Habitat
	var st := world.colony.spawn_settler(hab)
	st.hungry = true
	main.hud.show_settler(st)
	var bars := card.need_bars
	check(bars.keys() == ["Food", "Rest", "Comfort", "Mood"] and bars.Food.value == 0.0 and bars.Rest.value == 1.0 and bars.Comfort.value == 0.0 and is_equal_approx(bars.Mood.value, 0.4), "a resident's card has food, rest, comfort and mood bars with the simulation's values")
	var shown := card.reason_labels.map(func(l: Label) -> String: return l.text)
	check(shown.slice(0, 2) == ["-2  Hungry", "+1  Slept in a bed"], "the card lists the biggest mood reasons first (%s)" % [shown])
	st.hungry = false
	hab.furniture.append("bed_upgrade")
	await get_tree().process_frame
	await get_tree().process_frame
	check(bars.Food.value == 1.0 and bars.Comfort.value == 1.0 and is_equal_approx(bars.Mood.value, 0.9) and card.reason_labels[0].text == "+2  Comfortable bed", "the bars and reasons update while the card is open")
	main.queue_free()
	await get_tree().process_frame


## Sets the clock to `hour` o'clock on day `day` (paused: tests step it by hand).
func _set_day_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## Runs the festival and the settlers for `seconds` game seconds.
func _run_festival(world: World, seconds: float) -> void:
	var dt := 0.1
	for i in int(seconds / dt):
		GameClock.elapsed += dt
		world.colony.festivals.update()
		for s in world.colony.settlers:
			s.step(dt)


func _test_festival() -> void:
	print("Festival")
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var colony := world.colony
	var fest := colony.festivals
	var spawn := world.gen.spawn_cell
	for item: String in ["frame", "iron_plate"]:  # unlock the habitat and the bonfire
		world.note_item(item)
	var habitats: Array[Habitat] = []
	for offset: Vector2i in [Vector2i(-6, 1), Vector2i(5, -2)]:  # open ground: deposits wall in some spots
		habitats.append(world.place_building("habitat", _spot_near(world, "habitat", spawn + offset)) as Habitat)
	colony.spawn_settler(habitats[0])
	colony.spawn_settler(habitats[0])
	_set_day_hour(10, 18.0)
	fest.update()
	check(not fest.active, "no festival without a bonfire")
	var fire := world.place_building("bonfire", _spot_near(world, "bonfire", spawn + Vector2i(0, 3))) as Bonfire
	fest.update()
	check(not fest.active, "no festival with only 2 settlers")
	colony.spawn_settler(habitats[1])
	for day_hour: Array in [[9, 18.0], [10, 17.9], [11, 18.0], [10, 21.1]]:
		_set_day_hour(day_hour[0], day_hour[1])
		fest.update()
		check(not fest.active, "no festival on day %d at %.1f" % [day_hour[0], day_hour[1]])
	_set_day_hour(20, 18.0)
	fest.update()
	check(fest.active, "a festival starts on day 20 at 18:00")
	fest.dismiss()
	_set_day_hour(10, 18.0)
	fest.update()
	check(fest.active, "a festival starts on day 10 at 18:00")
	_run_festival(world, GameClock.DAY_LENGTH / 24.0)
	var seats := {}
	for s in colony.settlers:
		seats[world.cell_of(s.global_position)] = true
	check(colony.settlers.all(func(s: Settler) -> bool: return s.festival_attended and Vector2(world.cell_of(s.global_position) - fire.cell).length() <= Festivals.SEAT_RINGS * 1.5),
		"every attending settler reaches the bonfire within the first hour")
	check(seats.size() == colony.settlers.size(), "each settler sits on its own cell")

	# Save mid-festival and restore.
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	colony = world.colony
	fest = colony.festivals
	check(fest.active and colony.settlers.size() == 3 and colony.settlers.all(func(s: Settler) -> bool: return s.festival_attended),
		"a save made mid-festival restores it and who has arrived")
	_run_festival(world, GameClock.DAY_LENGTH / 24.0)
	check(colony.settlers.all(func(s: Settler) -> bool: return not s.at_home and s.activity_text() == "at the festival"), "restored settlers walk back to the fire")

	var pod := world.find_building("crash_pod")
	var before := pod.storage.count("crystal")
	var ends: Array[int] = []
	fest.ended.connect(func(a: Array[Settler]) -> void: ends.append(a.size()))
	_set_day_hour(10, 21.0)
	fest.update()
	fest.update()
	check(not fest.active and ends == [3], "the festival ends once, after 3 hours")
	check(pod.storage.count("crystal") == before + 3, "one rare item per attendee, given once")
	check(colony.settlers.all(func(s: Settler) -> bool: return s.festival_thought().get("value", 0) == 3), "each attendee has the +3 mood thought")
	check(int(main.goals.progress.get("hold_festival", 0)) == 1 or main.goals.is_done("hold_festival"), "holding a festival counts for the goal")
	GameClock.elapsed += 2.0 * GameClock.DAY_LENGTH
	check(colony.settlers.all(func(s: Settler) -> bool: return s.festival_thought().is_empty()), "the mood thought wears off after 2 days")

	# Dismiss: back to the day plan.
	_set_day_hour(20, 18.0)
	fest.update()
	_run_festival(world, 5.0)
	var bonfire := world.find_building("bonfire")
	for s in colony.settlers:
		s.hungry = false
	bonfire.interact(null)
	check(not fest.active and colony.settlers.all(func(s: Settler) -> bool: return not s.festival_attended and s.festival_thought().is_empty()),
		"using the bonfire dismisses the festival with no reward")
	_run_festival(world, 1.0)
	check(colony.settlers.all(func(s: Settler) -> bool: return s.activity_text() != "at the festival"), "dismissed settlers are back on the day plan")
	_set_day_hour(20, 22.0)
	_run_festival(world, 60.0)
	check(colony.settlers.all(func(s: Settler) -> bool: return s.at_home), "dismissed settlers go home to sleep as usual")
	check(pod.storage.count("crystal") == before + 3, "a dismissed festival gives no items")
	main.queue_free()
	await get_tree().process_frame
