extends "res://tests/test_base.gd"
## One icon per id, shared by every place that draws it, and crate/silo icon labels (#611).

const RIM_FRAMES := 300  # far more frames than a worker thread needs to paint one rim


func run() -> bool:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	print("Shared icons and crate labels")
	_test_shared_icons(main)
	_test_material_icons(main)
	_test_mineral_icon_sheet()
	await _test_rim_off_thread()
	main.queue_free()
	await get_tree().process_frame
	return true


func _test_shared_icons(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var hud: CanvasLayer = main.hud
	var icons: ModelIcons = hud.icons
	var p: Player = main.get_node("Logic/Objects/Player1")
	var near := world.cell_of(main.camera.focus_px())
	var crate := world.place_building("crate", _free_cell_near(world, near + Vector2i(-3, 0), []))
	var silo := world.place_building("silo", _spot_near(world, "silo", near + Vector2i(3, 0)))
	crate.storage.add("iron_ore", 5)
	silo.storage.add("copper_ore", 5)

	# Label save/load: an explicit pick (crate) and the first filter item (silo), through JSON like a save file.
	crate.call("cycle_label")
	silo.call("alt_interact", p)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(crate.to_save()))
	var reloaded := world.place_building("crate", _free_cell_near(world, near + Vector2i(0, 4), []))
	reloaded.from_save(saved)
	lamps.refresh()
	check(reloaded.call("shown_label") == "iron_ore" and silo.call("shown_label") == "copper_ore"
		and lamps.icon_tile_for(reloaded) == StatusLamps.icon_tile("iron_ore") and lamps.icon_tile_for(silo) == StatusLamps.icon_tile("copper_ore"),
		"a crate's picked label survives save/load and a silo's filter labels it, both drawn in the world")

	# Old save: no "label" key, nothing else about the crate changes.
	var old := saved.duplicate(true)
	old.erase("label")
	old.cell = [float(reloaded.cell.x), float(reloaded.cell.y)]  # as JSON reads numbers
	reloaded.from_save(old)
	var again := reloaded.to_save()
	again.erase("label")
	lamps.refresh()
	check(JSON.stringify(JSON.parse_string(JSON.stringify(again))) == JSON.stringify(old)
		and reloaded.get("label") == "" and lamps.icon_tile_for(reloaded) == -1,
		"a save from before labels loads unchanged and shows no icon")

	# One source: the five places that draw an icon end at the same texture.
	var smelter := world.place_building("smelter", _free_cell_near(world, near + Vector2i(0, -4), [])) as Machine
	world.power.ratio = 1.0
	smelter.set_recipe("iron_plate")
	smelter.deliver("iron_ore", 1)
	lamps.refresh()
	var atlas: Texture2D = (lamps.icon_batch_node().material_override as ShaderMaterial).get_shader_parameter("atlas_tex")
	var plate := icons.icon_for("iron_plate") as AtlasTexture  # what the inventory bar draws for a plate
	var ore := icons.icon_for("iron_ore") as AtlasTexture
	p.recent_buildings.assign(["crate"])
	hud.hotbar.player = p
	var slot_look: Array = hud.hotbar.call("_look")
	check(plate == icons.icon_for("iron_plate") and plate.atlas == atlas and ore.atlas == atlas
		and plate.region == _tile_region(lamps.icon_tile_for(smelter)) and ore.region == _tile_region(lamps.icon_tile_for(crate))
		and hud.menus.all(func(m: BuildMenu) -> bool: return m.icons == icons) and hud.hotbar.icons == icons,
		"inventory bar, hotbar, build menu, crate label and machine output draw from one icon source")
	check(slot_look[2] == "crate" and slot_look[3] == icons.icon_for("crate"),
		"the hotbar slot shows the shared building icon")

	# Clearing: step a filtered crate to "no icon", and an unfiltered one back to no pick.
	var steps := 0
	while silo.get("label") != "none" and steps < Items.ITEMS.size():
		silo.call("cycle_label")
		steps += 1
	while crate.get("label") != "" and steps < Items.ITEMS.size():
		crate.call("cycle_label")
		steps += 1
	lamps.refresh()
	check(lamps.icon_tile_for(silo) == -1 and lamps.icon_tile_for(crate) == -1
		and lamps.icon_position_for(silo) == Vector3.INF,
		"clearing the label removes the icon")


## #635: material icons beside amounts in the placement tag, the "Cost:" line, shortages and pickups.
func _test_material_icons(main: Node) -> void:
	var hud: CanvasLayer = main.hud
	var cost := Buildings.cost_lines("drill", Inventory.new())
	var ghost_parts := BuildGhost.format_cost_parts(Buildings.def("drill").cost, func(_item: String) -> int: return 0)
	var line: Array = hud.toast_rows("Placing Drill\nCost: " + Buildings.cost_text("drill", null), cost)[1]
	var amounts_ok: bool = line.size() == cost.size() and ghost_parts.size() == cost.size() and line[0].lead == "Cost:"
	for i in cost.size():
		var text := "%s 0/%d" % [cost[i].name, cost[i].need]
		amounts_ok = amounts_ok and line[i].icon == cost[i].item and line[i].text == text \
			and ghost_parts[i].icon == cost[i].item and ghost_parts[i].text == text
	check(amounts_ok, "every amount in the placement tag and the Cost: line has its icon, then name and amount")

	var shortage: Dictionary = hud.toast_rows("Need 2 more Iron plate")[0][0]
	var pickup := Juice.label_parts("iron_plate", 4)
	check(shortage.lead == "Need 2 more" and shortage.icon == "iron_plate" and shortage.text == "Iron plate"
		and pickup.lead == "+4" and pickup.icon == "iron_plate" and pickup.text == "Iron plate",
		"Need N more and pickup toasts show the icon next to the material name")

	var sentences: Array[String] = ["Make 10 Iron plate", "Press R to smelt Iron plate", "Need more Iron plate for the spire"]
	check(sentences.all(func(s: String) -> bool:
		var row: Array = hud.toast_rows(s)[0]
		return row.size() == 1 and row[0].text == s and not row[0].has("icon")),
		"sentences stay text only")


## #830: mineral items are drawn from the sheet rendered from the deposit models.
func _test_mineral_icon_sheet() -> void:
	var sheet: Texture2D = load(StatusLamps.DEPOSIT_ICON_SHEET_PATH)
	var missing: Array[String] = []
	for type: String in Items.DEPOSITS:
		if Items.is_tree(type) or type == "plant":  # wood and biomass are not minerals
			continue
		var column := Items.DEPOSIT_SHEET.find(type)
		if StatusLamps.has_icon_glyph(Items.DEPOSITS[type].item) or (column + 1) * StatusLamps.ATLAS_TILE_PX > sheet.get_width():
			missing.append(type)
	check(missing.is_empty() and sheet.get_height() == StatusLamps.ATLAS_TILE_PX,
		"every mineral has a tile in the deposit icon sheet (missing: %s)" % ", ".join(missing))


## A building's rendered picture gets its dark rim on a worker thread, so painting it does not hold up a frame.
func _test_rim_off_thread() -> void:
	var icons := ModelIcons.new()
	add_child(icons)
	var picture := Image.create(ModelIcons.SIZE, ModelIcons.SIZE, false, Image.FORMAT_RGBA8)
	picture.fill_rect(Rect2i(40, 40, 48, 48), Color.ORANGE)  # stands in for the render of a model
	var at_once := picture.duplicate() as Image
	ModelIcons.add_rim(at_once, StatusLamps.ICON_OUTLINE * ModelIcons.SIZE * 0.5)
	icons.call("_take_picture", "crate", picture)
	var frames := 0
	while not icons.is_ready("crate") and frames < RIM_FRAMES:
		await get_tree().process_frame
		frames += 1
	check(icons.is_ready("crate") and icons.icon_for("crate").get_image().get_data() == at_once.get_data(),
		"a building picture gets the same rim from a worker thread as painted at once (ready after %d frames)" % frames)
	icons.free()


func _tile_region(tile: int) -> Rect2:
	var cell := Vector2(tile % StatusLamps.ICON_COLUMNS, tile / StatusLamps.ICON_COLUMNS)
	return Rect2(cell * StatusLamps.ATLAS_TILE_PX, Vector2.ONE * StatusLamps.ATLAS_TILE_PX)
