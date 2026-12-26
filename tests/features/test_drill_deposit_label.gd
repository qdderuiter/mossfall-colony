extends "res://tests/test_base.gd"
## Drill placement ghost deposit label and placement confirmation toast (#584).

const DRILL_TIERS: Array[String] = ["drill", "drill_mk2", "drill_mk3"]


func run() -> bool:
	var main := await _fresh_run()
	print("Drill deposit label")
	_test_all_drill_tiers_show_deposit_and_purity(main)
	_test_invalid_deposit_shows_no_deposit_label(main)
	_test_placement_toast_names_deposit(main)
	_test_follows_ghost_same_frame_and_single_cell_rule(main)
	_test_name_and_icon_settings(main)
	_test_icons_are_the_hud_resource_icons(main)
	_test_off_screen_drills_get_no_badge(main)
	_test_faced_or_open_drill_gets_no_badge(main)
	_test_cost_goes_under_the_deposit(main)
	await _test_no_overlap_with_hud_strips(main)
	main.queue_free()
	await get_tree().process_frame
	return true


func _find_deposit_of_type(world: World, dep_type: String) -> Vector2i:
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == dep_type and world.placement_error("drill", c) == "":
			return c
	return Vector2i(-1, -1)


func _find_tree(world: World) -> Vector2i:
	for c: Vector2i in world.gen.deposits:
		if Items.is_tree(world.gen.deposits[c].type):
			return c
	return Vector2i(-1, -1)


func _find_empty_ground(world: World) -> Vector2i:
	var spawn := world.gen.spawn_cell
	for r in range(3, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := spawn + Vector2i(dx, dy)
				if world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null \
						and not world.forestry.saplings.has(c):
					return c
	return Vector2i(-1, -1)


func _test_all_drill_tiers_show_deposit_and_purity(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	var dep_types: Array[String] = ["iron", "copper", "rock"]
	for tier: String in DRILL_TIERS:
		for dep_type: String in dep_types:
			var cell := _find_deposit_of_type(world, dep_type)
			check(cell != Vector2i(-1, -1), "found %s deposit for %s" % [dep_type, tier])
			var expected_item: String = Items.item_name(Items.DEPOSITS[dep_type].item)
			for purity: String in WorldGen.PURITY:
				world.gen.purity[cell] = purity
				p.start_placing(tier)
				p.cursor_cell = cell
				var parts := ghost.cost_parts()
				check(not parts.is_empty(), "%s ghost has cost_parts over %s (%s)" % [tier, dep_type, purity])
				var dep_part: Dictionary = parts[0]
				var expected := "%s (%s)" % [expected_item, purity]
				check(dep_part.lead == "On:" and dep_part.text == expected, "%s over %s (%s) shows 'On: %s' (got '%s')" % [tier, dep_type, purity, expected, dep_part.text])
				check(not dep_part.missing and dep_part.color == BuildGhost.COST_OK,
					"%s valid deposit part uses COST_OK and missing=false" % tier)
	p.start_placing("smelter")
	p.cursor_cell = _find_empty_ground(world)
	check(ghost.deposit_part().is_empty(), "non-deposit building ghost has no deposit_part")
	p.close_build()
	ghost.free()


func _test_invalid_deposit_shows_no_deposit_label(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	var empty := _find_empty_ground(world)
	var tree := _find_tree(world)
	check(empty != Vector2i(-1, -1) and tree != Vector2i(-1, -1), "found empty ground and a tree")
	for tier: String in DRILL_TIERS:
		p.start_placing(tier)
		p.cursor_cell = empty
		var dep_part: Dictionary = ghost.cost_parts()[0]
		check(dep_part.text == BuildGhost.NO_DEPOSIT_TEXT and dep_part.missing and dep_part.color == BuildGhost.COST_MISSING,
			"%s on empty ground shows '%s' in COST_MISSING" % [tier, BuildGhost.NO_DEPOSIT_TEXT])
		check(p.ghost_error() == "Place it on a deposit" and not p.ghost_valid(),
			"%s invalid placement error on empty ground unchanged (%s)" % [tier, p.ghost_error()])
		p.cursor_cell = tree
		var tree_part: Dictionary = ghost.cost_parts()[0]
		check(tree_part.text == BuildGhost.NO_DEPOSIT_TEXT and tree_part.missing and tree_part.color == BuildGhost.COST_MISSING,
			"%s on tree shows '%s' in COST_MISSING" % [tier, BuildGhost.NO_DEPOSIT_TEXT])
		check(p.ghost_error() == "Chop the tree instead" and not p.ghost_valid(),
			"%s invalid placement error on tree unchanged (%s)" % [tier, p.ghost_error()])
	p.close_build()
	ghost.free()


func _test_placement_toast_names_deposit(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var toasts: Array[String] = []
	var on_msg := func(text: String) -> void: toasts.append(text)
	p.message.connect(on_msg)
	world.note_item("iron_plate")

	var iron := _find_deposit_of_type(world, "iron")
	var copper := _find_deposit_of_type(world, "copper")
	world.gen.purity[iron] = "rich"
	world.gen.purity[copper] = "poor"
	p.global_position = world.center_of(iron + Vector2i(-2, 0))
	p.inventory.clear()
	for item: String in Buildings.def("drill").cost:
		p.inventory.add(item, int(Buildings.def("drill").cost[item]) * 2)
	p.start_placing("drill")
	p.cursor_cell = iron
	p.place_here()
	var iron_toast: String = toasts.back() if not toasts.is_empty() else ""
	check(iron_toast.begins_with("Built Drill on %s (rich)" % Items.item_name(Items.DEPOSITS["iron"].item)),
		"drill placement toast names Iron ore (rich) (got '%s')" % iron_toast)
	var placed_iron := world.building_at(iron) as Drill
	check(placed_iron != null and placed_iron.info_text().contains("Iron ore") and placed_iron.info_text().contains("rich"),
		"placed drill info_text also names Iron ore (rich)")

	p.global_position = world.center_of(copper + Vector2i(-2, 0))
	p.cursor_cell = copper
	p.place_here()
	var copper_toast: String = toasts.back() if not toasts.is_empty() else ""
	check(copper_toast.begins_with("Built Drill on %s (poor)" % Items.item_name(Items.DEPOSITS["copper"].item)),
		"drill placement toast names Copper ore (poor) (got '%s')" % copper_toast)

	# Non-drill building toast stays unchanged.
	var empty := _find_empty_ground(world)
	p.inventory.add("regolith", int(Buildings.def("crate").cost["regolith"]))
	p.global_position = world.center_of(empty + Vector2i(-2, 0))
	p.start_placing("crate")
	p.cursor_cell = empty
	p.place_here()
	var crate_toast: String = toasts.back() if not toasts.is_empty() else ""
	check(crate_toast.begins_with("Built Storage crate") and not crate_toast.contains(" on "),
		"non-drill placement toast has no deposit suffix (got '%s')" % crate_toast)
	p.close_build()
	p.message.disconnect(on_msg)
	world.remove_building(iron)
	world.remove_building(copper)
	world.remove_building(empty)


func _test_follows_ghost_same_frame_and_single_cell_rule(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# Rule: every drill tier has a 1x1 footprint, so a drill can never straddle two deposits.
	for tier: String in DRILL_TIERS:
		check(Buildings.size_of(tier, 0) == Vector2i.ONE, "%s footprint is 1x1 (cannot straddle two deposits)" % tier)
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	var iron := _find_deposit_of_type(world, "iron")
	var copper := _find_deposit_of_type(world, "copper")
	var empty := _find_empty_ground(world)
	world.gen.purity[iron] = "rich"
	world.gen.purity[copper] = "normal"
	p.start_placing("drill")

	# Move cursor across iron -> copper -> empty with zero awaits (same frame).
	p.cursor_cell = iron
	var t1: String = ghost.cost_parts()[0].text
	p.cursor_cell = copper
	var t2: String = ghost.cost_parts()[0].text
	p.cursor_cell = empty
	var t3: String = ghost.cost_parts()[0].text
	check(t1 == "Iron ore (rich)" and t2 == "Copper ore (normal)" and t3 == BuildGhost.NO_DEPOSIT_TEXT,
		"deposit label updates immediately on the same frame (%s -> %s -> %s)" % [t1, t2, t3])
	p.close_build()
	ghost.free()


func _test_name_and_icon_settings(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud: CanvasLayer = main.hud
	var cam: CameraRig = main.camera
	var prev_name := GameSettings.drill_deposit_name
	var prev_icon := GameSettings.drill_deposit_icon

	check(GameSettings.drill_deposit_name and GameSettings.drill_deposit_icon,
		"drill deposit name and icon settings both default to true")

	var iron := _find_deposit_of_type(world, "iron")
	world.gen.purity[iron] = "rich"
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	p.start_placing("drill")
	p.cursor_cell = iron

	# Both on: text + icon.
	GameSettings.drill_deposit_name = true
	GameSettings.drill_deposit_icon = true
	var both_part: Dictionary = ghost.deposit_part()
	check(both_part.lead == "On:" and both_part.text == "Iron ore (rich)" and both_part.get("icon", "") == "iron_ore",
		"both toggles on shows name and Iron ore icon")

	# Name hidden, icon on.
	GameSettings.drill_deposit_name = false
	GameSettings.drill_deposit_icon = true
	var icon_only: Dictionary = ghost.deposit_part()
	check(icon_only.text == "" and icon_only.get("icon", "") == "iron_ore" and icon_only.get("lead", "") == "On:",
		"name off / icon on hides name and keeps 'On:' with the Iron ore icon")

	# Name on, icon hidden.
	GameSettings.drill_deposit_name = true
	GameSettings.drill_deposit_icon = false
	var name_only: Dictionary = ghost.deposit_part()
	check(name_only.lead == "On:" and name_only.text == "Iron ore (rich)" and not name_only.has("icon"),
		"name on / icon off shows name without icon")

	# Both off: deposit part hidden completely.
	GameSettings.drill_deposit_name = false
	GameSettings.drill_deposit_icon = false
	check(ghost.deposit_part().is_empty(), "both toggles off hides ghost deposit part")
	p.close_build()
	ghost.free()

	# Placed drill badges obey both toggles.
	var drill_cell := _find_deposit_of_type(world, "copper")
	world.gen.purity[drill_cell] = "normal"
	var placed := world.place_building("drill", drill_cell) as Drill
	p.global_position = world.center_of(drill_cell + Vector2i(0, 1))
	cam.snap_to_target()
	var queued: Array = hud.get("_queued_tags")

	GameSettings.drill_deposit_name = true
	GameSettings.drill_deposit_icon = true
	queued.clear()
	hud.call("_draw_drill_deposit_badges", cam, world)
	check(queued.size() == 1 and str(queued[0].cost_parts[0].text) == "Copper ore (normal)" and queued[0].cost_parts[0].get("icon", "") == "copper_ore",
		"placed drill queues name and Copper ore icon when both settings are on")

	GameSettings.drill_deposit_name = false
	GameSettings.drill_deposit_icon = true
	queued.clear()
	hud.call("_draw_drill_deposit_badges", cam, world)
	check(queued.size() == 1 and str(queued[0].cost_parts[0].text) == "" and queued[0].cost_parts[0].get("icon", "") == "copper_ore",
		"placed drill queues Copper ore icon only when name setting is off")

	GameSettings.drill_deposit_name = true
	GameSettings.drill_deposit_icon = false
	queued.clear()
	hud.call("_draw_drill_deposit_badges", cam, world)
	check(queued.size() == 1 and str(queued[0].text) == "Copper ore (normal)" and (queued[0].cost_parts as Array).is_empty(),
		"placed drill queues name only when icon setting is off")

	GameSettings.drill_deposit_name = false
	GameSettings.drill_deposit_icon = false
	queued.clear()
	hud.call("_draw_drill_deposit_badges", cam, world)
	check(queued.is_empty(), "placed drill queues no badge when both settings are off")

	world.remove_building(placed.cell)

	# Persistence round-trip via GameSettings (uses test runner settings path).
	GameSettings.drill_deposit_name = false
	GameSettings.drill_deposit_icon = true
	GameSettings.save()
	GameSettings.drill_deposit_name = true
	GameSettings.drill_deposit_icon = false
	GameSettings.load_and_apply()
	check(not GameSettings.drill_deposit_name and GameSettings.drill_deposit_icon,
		"drill deposit settings persist across save/load")

	GameSettings.drill_deposit_name = prev_name
	GameSettings.drill_deposit_icon = prev_icon
	GameSettings.save()


## Icon-only mode must tell deposits apart, so each one needs its own crop of the deposit sheet (rock and
## bauxite have nearly the same item colour).
func _test_icons_are_the_hud_resource_icons(main: Node) -> void:
	var hud: CanvasLayer = main.hud
	var regions := {}
	for dep_type: String in Items.DEPOSITS:
		if Items.is_tree(dep_type):
			continue
		var part := BuildGhost.format_deposit_part(dep_type, "normal", false, true)
		var icon := (hud.get("icons") as ModelIcons).icon_for(str(part.get("icon", ""))) as AtlasTexture
		check(icon != null and icon.atlas == StatusLamps.atlas_texture(), "%s icon is its item's shared icon" % dep_type)
		if icon != null:
			regions[icon.region] = dep_type
	var drillable := Items.DEPOSITS.keys().filter(func(type: String) -> bool: return not Items.is_tree(type))
	check(regions.size() == drillable.size(), "all %d drillable deposits have a different icon" % drillable.size())

	var font := ThemeDB.fallback_font
	var icon_only: Array[Dictionary] = [BuildGhost.format_deposit_part("rock", "normal", false, true)]
	var name_only: Array[Dictionary] = [BuildGhost.format_deposit_part("rock", "normal", true, false)]
	var icon_size: Vector2 = hud.get("DEPOSIT_ICON_SIZE")
	var font_size: int = hud.get("TAG_FONT")
	var icon_box: Vector2 = hud.call("_tag_content_size", font, "", font_size, icon_only, "")
	var name_box: Vector2 = hud.call("_tag_content_size", font, "", font_size, name_only, "")
	var lead_w := font.get_string_size("On:", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 1).x + float(hud.get("DEPOSIT_ICON_GAP"))
	check(icon_box == Vector2(lead_w + icon_size.x, icon_size.y), "name hidden: the tag is just 'On:' and the icon (%s)" % icon_box)
	check(name_box.x == lead_w + font.get_string_size("Rock (normal)", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 1).x,
		"icon hidden: the tag leaves no room for an icon (%s)" % name_box)


func _test_faced_or_open_drill_gets_no_badge(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud: CanvasLayer = main.hud
	var cam: CameraRig = main.camera
	var cell := _find_deposit_of_type(world, "iron")
	var drill := world.place_building("drill", cell) as Drill
	p.close_build()
	p.global_position = world.center_of(cell + Vector2i(0, 1))
	cam.snap_to_target()
	var queued: Array = hud.get("_queued_tags")
	var badges := func() -> int:
		queued.clear()
		hud.call("_draw_drill_deposit_badges", cam, world)
		return queued.size()

	p.target_cell = cell + Vector2i(0, 2)
	check(badges.call() == 1, "a drill nobody faces shows its deposit badge")
	p.target_cell = cell
	check(badges.call() == 0, "a drill a player faces shows no deposit badge")
	p.target_cell = cell + Vector2i(0, 2)
	DrillScreen.open(p, drill)
	check(p.panel_building == drill and badges.call() == 0, "a drill whose panel is open shows no deposit badge")
	p.screen = null
	check(badges.call() == 1, "the deposit badge is back once the panel is closed")
	queued.clear()
	world.remove_building(cell)


## A badge whose drill is off screen is not queued at all, so TagLayout can't clamp it to the screen edge.
func _test_off_screen_drills_get_no_badge(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud: CanvasLayer = main.hud
	var cam: CameraRig = main.camera
	var cell := _find_deposit_of_type(world, "iron")
	var placed := world.place_building("drill", cell) as Drill
	var queued: Array = hud.get("_queued_tags")
	var view := main.get_viewport().get_visible_rect()
	var badge_h := world.terrain_view.height_at_px(placed.global_position) + float(hud.get("DRILL_BADGE_M"))
	var badge_pos := Space.to_3d(placed.global_position, badge_h)
	var range_sq: float = hud.get("DRILL_BADGE_RANGE_SQ")
	var seen_off_screen := false
	const STEP_CELLS := 17  # inside the 18-cell badge range, past the edge of the default view
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		p.global_position = world.center_of(cell + dir * STEP_CELLS)
		cam.snap_to_target()
		var in_range := placed.global_position.distance_squared_to(p.global_position) <= range_sq
		if not in_range or view.has_point(cam.unproject_position(badge_pos)):
			continue
		seen_off_screen = true
		queued.clear()
		hud.call("_draw_drill_deposit_badges", cam, world)
		check(queued.is_empty(), "off-screen drill %s of the player queues no badge" % (-dir))
	check(seen_off_screen, "a drill in badge range but off screen was tested")
	p.global_position = world.center_of(cell + Vector2i.DOWN)
	cam.snap_to_target()
	queued.clear()
	hud.call("_draw_drill_deposit_badges", cam, world)
	check(queued.size() == 1 and view.has_point(queued[0].at), "the same drill on screen queues its badge")
	queued.clear()
	world.remove_building(cell)


## The deposit has its own row with the cost under it, and a long cost wraps, so ghost tags stay narrow.
func _test_cost_goes_under_the_deposit(main: Node) -> void:
	var hud: CanvasLayer = main.hud
	var stocked := func(_item: String) -> int: return 99
	for dep_type: String in ["iron", ""]:  # on a deposit, and "No deposit here"
		var parts: Array[Dictionary] = [BuildGhost.format_deposit_part(dep_type, "normal")]
		parts.append_array(BuildGhost.format_cost_parts(Buildings.def("drill").cost, stocked))
		var rows: Array = hud.call("_part_rows", parts)
		check(rows.size() == 2 and rows[0] == [parts[0]] and rows[1] == parts.slice(1),
			"'%s' has its own row with the drill cost under it" % parts[0].text)
	var four_items := {"wood": 12, "regolith": 12, "glass": 4, "frame": 2}
	var cost_rows: Array = hud.call("_part_rows", BuildGhost.format_cost_parts(four_items, stocked))
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost: BuildGhost = get_tree().get_nodes_in_group("build_ghosts")[0]
	var iron := _find_deposit_of_type(main.world, "iron")
	p.global_position = main.world.center_of(iron + Vector2i(-2, 0))
	for item: String in Buildings.def("drill").cost:
		p.inventory.add(item, int(Buildings.def("drill").cost[item]))
	p.start_placing("drill")
	p.cursor_cell = iron
	check(p.ghost_error() == "", "the drill can be placed (%s)" % p.ghost_error())
	ghost.visible = true
	ghost._link_hint = PowerGrid.NO_POWER_HINT
	var queued: Array = hud.get("_queued_tags")
	queued.clear()
	hud.call("_draw_ghost_tags", main.camera)
	check(queued.size() == 1 and queued[0].text == "Drill" and queued[0].cost_parts[0].text == ghost.link_hint() \
			and queued[0].cost_parts[0].own_row, "a missing pole is named on its own row under the building name")
	queued.clear()
	p.close_build()
	check(cost_rows.map(func(row: Array) -> int: return row.size()) == [2, 2], "a four-item cost wraps to two rows of two")


func _test_no_overlap_with_hud_strips(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud: CanvasLayer = main.hud
	var cam: CameraRig = main.camera
	var iron := _find_deposit_of_type(world, "iron")
	world.gen.purity[iron] = "rich"
	p.global_position = world.center_of(iron + Vector2i(0, -1))
	p.facing = Vector2.DOWN
	p.start_placing("drill")
	p.cursor_cell = iron
	cam.snap_to_target()
	await get_tree().process_frame
	var canvas := main.get_viewport().get_visible_rect().size  # square when headless, unlike the views below
	for view_size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		var view := Vector2(view_size)
		var g: BuildGhost = get_tree().get_nodes_in_group("build_ghosts")[0]
		var font := ThemeDB.fallback_font
		var size: Vector2 = hud.call("_tag_content_size", font, "Drill", int(hud.get("TAG_FONT")), g.cost_parts(), g.placement_hint())
		# The camera keeps the same height in metres, so distances from the centre scale with the view height.
		var from_centre := cam.unproject_position(g.tag_position()) - canvas * 0.5
		var at := view * 0.5 + from_centre * (view.y / canvas.y)
		var alert_strip: Control = hud.get("alert_strip")
		var alert_rect := Rect2(alert_strip.position, alert_strip.size)
		var hud_script: Script = hud.get_script()
		var constants := hud_script.get_script_constant_map()
		var dock_rect := TagLayout.dock_rect(view, constants.TOAST_ROOM, constants.MIN_BAR_CLEARANCE)
		var wanted: Array[Rect2] = [hud.call("_tag_box", size, at)]
		var tag_box := TagLayout.resolve(wanted, [dock_rect], Rect2(Vector2.ZERO, view))[0]  # as _flush_tags draws it
		check(tag_box.size.x < view.x * 0.5, "ghost tag fits comfortably at %dx%d (w=%.1f)" % [view_size.x, view_size.y, tag_box.size.x])
		check(not alert_rect.intersects(tag_box), "ghost tag does not overlap alert strip at %dx%d" % [view_size.x, view_size.y])
		check(not dock_rect.intersects(tag_box), "ghost tag does not overlap build dock at %dx%d" % [view_size.x, view_size.y])
	p.close_build()
