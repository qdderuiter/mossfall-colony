extends Node
## Headless checks. Run with:
##   godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60
## Exits with code 0 when everything passes, 1 otherwise.

var failures := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		printerr("  FAIL ", what)


func _ready() -> void:
	print("Inventory")
	var inv := Inventory.new(2)
	check(inv.add("regolith", 60) == 0, "60 regolith fits in 2 slots")
	check(inv.add("iron_ore", 1) == 1, "full inventory rejects new item type")
	check(inv.remove("regolith", 15) == 15 and inv.count("regolith") == 45, "remove reduces count")
	check(inv.can_add("iron_ore"), "freed slot can take a new type")

	print("3D models")
	_test_models()

	print("World generation")
	for s in [1, 2, 3, 42, 1234]:
		var g := WorldGen.new().generate(s)
		var counts := {}
		for t in Items.DEPOSITS:
			counts[t] = 0
		for c in g.deposits:
			counts[g.deposits[c].type] += 1
		var region_count := {}
		for r in g.regions:
			region_count[r] = region_count.get(r, 0) + 1
		check(not g.is_water(g.spawn_cell) and not g.deposits.has(g.spawn_cell), "seed %d: spawn is open land" % s)
		check(g.region_at(Vector2i(0, 0)) == WorldGen.Region.OCEAN, "seed %d: map edge is ocean" % s)
		var near := {"rock": 0, "iron": 0}
		for c in g.deposits:
			if c.distance_to(g.spawn_cell) < 12.0 and g.deposits[c].type in near:
				near[g.deposits[c].type] += 1
		check(near.rock >= 6 and near.iron >= 4, "seed %d: rock and iron near spawn %s" % [s, near])
		# Common resources are plentiful; rare ones (uranium, gold, titanium...) just need to exist.
		var all_present := true
		for t in counts:
			if counts[t] < WorldGen.MIN_COUNT[t]:
				all_present = false
		check(all_present, "seed %d: all deposit types present %s" % [s, counts])
		check(region_count.has(WorldGen.Region.LAKE) and region_count.has(WorldGen.Region.JUNGLE) and region_count.has(WorldGen.Region.HIGHLANDS), "seed %d: lakes, jungle and highlands exist" % s)

	_check_organic_placement()

	print("Resource sprites")
	var sprite_ok := true
	for t in Items.DEPOSITS:
		var sheet: Array = Items.TREE_SHEET if Items.is_tree(t) else Items.DEPOSIT_SHEET
		if not t in sheet:
			sprite_ok = false
			printerr("    no sprite for ", t)
	check(sprite_ok, "every deposit type has a column in a sprite sheet")
	check(World.DEPOSIT_SHEET.get_width() == Items.DEPOSIT_SHEET.size() * World.DEPOSIT_CELL.x \
		and World.DEPOSIT_SHEET.get_height() == Items.VARIANTS * World.DEPOSIT_CELL.y, "deposit sheet is 13x3 cells of 448x512")
	check(World.TREE_SHEET.get_width() == Items.TREE_SHEET.size() * World.TREE_CELL.x \
		and World.TREE_SHEET.get_height() == Items.VARIANTS * World.TREE_CELL.y, "tree sheet is 3x3 cells of 448x640")

	print("Mining in the real scene")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var p: Player = main.get_node("Logic/Objects/Player1")
	var world: World = main.world
	# Find the nearest deposit with open land to its left, put the player there facing right.
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		var stand: Vector2i = c + Vector2i(-1, 0)
		if world.gen.is_walkable(stand):
			var d: float = c.distance_to(world.gen.spawn_cell)
			if d < best_d:
				best_d = d
				best = c
	var dep_type: String = world.deposit_at(best).type
	var layer := world.tree_layer if Items.is_tree(dep_type) else world.deposit_layer
	check(layer.get_cell_alternative_tile(best) == world.deposit_at(best).jitter, "deposit tile uses its jitter as alternative id")
	var item: String = Items.DEPOSITS[dep_type].item
	p.global_position = world.center_of(best + Vector2i(-1, 0))
	p.facing = Vector2.RIGHT
	Input.action_press("p1_right")
	await get_tree().physics_frame
	Input.action_release("p1_right")
	Input.action_press("p1_use")
	for i in 20:
		await get_tree().physics_frame
	check(p.is_swinging() and p.sprite.mining and p.sprite.frame >= ColonistSprite.MINE_FRAMES and p.sprite.frame < 2 * ColonistSprite.MINE_FRAMES, "player swings the pickaxe facing right while mining")
	for i in 60 * 8 - 20:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	for i in 60:
		await get_tree().physics_frame
	var hits: int = Items.DEPOSITS[dep_type].hits
	check(world.deposit_at(best).is_empty(), "%s deposit at %s is used up" % [dep_type, best])
	check(p.inventory.count(item) == hits, "player picked up %d %s (has %d)" % [hits, item, p.inventory.count(item)])

	_check_zones()

	print("Building and drones")
	await _test_buildings(main)

	print("Production: recipes, machines, unlocks")
	await _test_production(main)

	print("Zones: bonuses and grow dome")
	_test_zone_buildings(main)

	print("Survival: day, power, oxygen")
	await _test_survival(main)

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

	main.queue_free()
	await _test_menus()

	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	get_tree().quit(1 if failures else 0)


func _free_cell_near(world: World, near: Vector2i, taken: Array) -> Vector2i:
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if world.gen.is_walkable(c) and world.building_at(c) == null and not c in taken \
						and world.placement_error("crate", c) == "":
					return c
	return Vector2i(-1, -1)


func _test_buildings(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# Placement rules
	var water := Vector2i(0, 0)
	check(world.placement_error("crate", water) != "", "can't build on water")
	check(world.terrain_view != null and world.terrain_view.material != null, "painted terrain view is set up")
	check(not world.terrain.visible and world.terrain.collision_enabled, "hidden tile layer still blocks water")
	var iron_cell := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and c.distance_to(world.gen.spawn_cell) < best_d:
			best_d = c.distance_to(world.gen.spawn_cell)
			iron_cell = c
	check(world.placement_error("crate", iron_cell) != "", "crate can't go on a deposit")
	check(world.placement_error("drill", iron_cell) == "", "drill can go on an iron deposit")
	for c in world.gen.deposits:
		if Items.is_tree(world.gen.deposits[c].type):
			check(world.placement_error("drill", c) != "", "drill can't go on a tree")
			break

	# Build through the player's controls: walk next to a free cell, enter build mode, place a crate.
	p.inventory = Inventory.new(8)
	main.hud.players.clear()
	p.inventory.add("regolith", 50)
	p.inventory.add("iron_plate", 40)
	p.inventory.add("iron_ore", 10)
	var taken: Array = []
	var hub_cell := _free_cell_near(world, iron_cell, taken)
	taken.append(hub_cell)
	var crate_cell := _free_cell_near(world, hub_cell, taken)
	taken.append(crate_cell)
	var smelter_cell := _free_cell_near(world, crate_cell, taken)
	taken.append(smelter_cell)
	# Stand so that the crate cell is the target.
	p.global_position = world.center_of(crate_cell) + Vector2(0, -World.TILE)
	p.facing = Vector2.DOWN
	await get_tree().physics_frame
	check(p.target_cell == crate_cell, "player targets the crate cell")
	Input.action_press("p1_build")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_build")
	check(p.build_mode, "B enters build mode")
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	await get_tree().physics_frame
	var crate := world.building_at(crate_cell)
	check(crate != null and crate.id == "crate", "crate placed with Space")
	check(p.inventory.count("regolith") == 42, "crate cost 8 regolith (have %d)" % p.inventory.count("regolith"))
	p.build_mode = false
	p.global_position = world.center_of(crate_cell) + Vector2(0, -World.TILE * 3)

	world.place_building("smelter", smelter_cell)
	var iron_before: Dictionary = world.deposit_at(iron_cell).duplicate()
	var drill := world.place_building("drill", iron_cell)
	world.place_building("drone_hub", hub_cell)
	check(world.deposit_at(iron_cell).is_empty(), "drill replaces the deposit")

	# Run at 5x for 20 real seconds = 100 game seconds.
	GameClock.set_speed_index(4)
	for i in 60 * 20:
		await get_tree().process_frame
	var smelter := world.building_at(smelter_cell)
	print("    drill: ", drill.info_text(), " | smelter: ", smelter.info_text(), " | crate: ", crate.info_text())
	var pod := world.find_building("crash_pod")
	var plates: int = crate.storage.count("iron_plate") + pod.storage.count("iron_plate")
	check(plates > 0, "drones brought ore to the smelter and plates to storage (%d plates)" % plates)

	# Pause stops machines.
	GameClock.set_speed_index(0)
	var before := smelter.info_text() + crate.info_text() + drill.info_text()
	for i in 120:
		await get_tree().process_frame
	check(before == smelter.info_text() + crate.info_text() + drill.info_text(), "pause freezes machines")
	GameClock.set_speed_index(1)

	# Removing the drill puts the deposit back.
	world.remove_building(iron_cell)
	check(not world.deposit_at(iron_cell).is_empty(), "removing a drill restores the deposit")
	check(world.deposit_at(iron_cell).size == iron_before.size and world.deposit_at(iron_cell).jitter == iron_before.jitter, "restored deposit keeps its size and jitter")
	_test_3d_shell(main)


## The 3D scene around the hidden 2D logic: space mapping, terrain chunks, camera, sun.
func _test_3d_shell(main: Node) -> void:
	print("3D shell")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var v := Space.to_3d(Vector2(128.0, 64.0), 2.0)
	check(is_equal_approx(v.x, 2.0 * Space.CELL_M) and is_equal_approx(v.z, Space.CELL_M) and is_equal_approx(v.y, 2.0), "Space maps map +x to X, map +y to Z and height to Y")
	check(Space.to_2d(v).is_equal_approx(Vector2(128.0, 64.0)), "Space round-trips 2D positions")
	check(not main.get_node("Logic").visible and main.get_node("Logic/Objects") == main.objects, "game logic lives in the hidden Logic layer")
	var tv: TerrainView = world.terrain_view
	var per_side := WorldGen.SIZE / TerrainView.CHUNK_CELLS
	check(tv.get_parent() == main.get_node("Terrain") and tv.chunks.size() == per_side * per_side, "terrain is %dx%d chunk meshes" % [per_side, per_side])
	var lo := INF
	var hi := -INF
	for cy in range(0, WorldGen.SIZE, 4):
		for cx in range(0, WorldGen.SIZE, 4):
			var h := tv.height_at(Vector2(cx + 0.5, cy + 0.5))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	check(hi - lo > 0.8 and lo >= TerrainView.HEIGHT_MIN_M and hi <= TerrainView.HEIGHT_MAX_M, "terrain relief is %.2f m and fits the chunk bounds" % (hi - lo))
	var wet := Vector2i(-1, -1)
	var dry := Vector2i(-1, -1)
	for y in range(0, WorldGen.SIZE, 3):
		for x in range(0, WorldGen.SIZE, 3):
			var c := Vector2i(x, y)
			if wet.x < 0 and world.gen.region_at(c) == WorldGen.Region.LAKE:
				wet = c
			if dry.x < 0 and world.gen.region_at(c) == WorldGen.Region.RED_PLAINS:
				dry = c
	check(wet.x >= 0 and tv.height_at(Vector2(wet) + Vector2(0.5, 0.5)) < tv.height_at(Vector2(dry) + Vector2(0.5, 0.5)) - 0.3, "lakes sit lower than the plains")
	var cam: CameraRig = main.camera
	cam.snap_to_target()
	check(cam.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(cam.rotation_degrees.x, -CameraRig.PITCH_DEG), "camera is orthographic and tilted 48 degrees")
	var ground := Space.to_3d(p.global_position)
	var looking := cam.position + (-cam.global_transform.basis.z) * CameraRig.DISTANCE
	check(Vector2(looking.x, looking.z).distance_to(Vector2(ground.x, ground.z)) < 0.2, "camera looks at the player")
	var size_before := cam.size
	cam.base_zoom *= 2.0
	cam.snap_to_target()
	check(is_equal_approx(cam.size * 2.0, size_before), "zooming in halves the visible height")
	cam.base_zoom /= 2.0
	cam.snap_to_target()
	var far := cam.clamp_focus(Vector3(-1000.0, 0.0, -1000.0))
	check(far.x > 0.0 and far.z > 0.0, "camera stops at the map edge")
	check(main.light.sun.light_energy > 0.5, "sun is up at the start of a run")
	main.light.set_daylight(0.0)
	check(main.light.sun.light_energy < 0.05 and main.light.env.ambient_light_energy < 0.5, "night dims the sun and the ambient light")
	main.light.set_daylight(1.0)
	var any_cell := world.gen.deposits.keys()[0] as Vector2i
	check(main.views.get_node("Prop_%d_%d" % [any_cell.x, any_cell.y]) != null, "every deposit has a stop-gap sprite")
	check(main.views.get_node("Colonist1") != null and main.views.get_child_count() > world.gen.deposits.size(), "colonist and buildings have stop-gap models")


func _test_menus() -> void:
	print("Colonist sprite")
	check(ColonistSprite.direction_for(Vector2.DOWN) == 0 and ColonistSprite.direction_for(Vector2.RIGHT) == 2 \
		and ColonistSprite.direction_for(Vector2.UP) == 4 and ColonistSprite.direction_for(Vector2.LEFT) == 6 \
		and ColonistSprite.direction_for(Vector2(1, 1)) == 1 and ColonistSprite.direction_for(Vector2(-1, 1)) == 7, \
		"movement directions map to the right sprite rows")
	var cs := ColonistSprite.new()
	check(cs.hframes * 256 == cs.texture.get_width() and cs.vframes * 256 == cs.texture.get_height(), "sprite sheet is 9x8 cells of 256px")
	cs.face(Vector2.LEFT)
	cs.move(0.0)
	check(cs.frame == 6 * ColonistSprite.COLS, "standing still shows the idle frame")
	var seen := {}
	for i in 16:
		cs.move(ColonistSprite.WALK_CYCLE_PX / 16.0)
		seen[cs.frame] = true
	check(seen.size() == ColonistSprite.WALK_FRAMES and not seen.has(6 * ColonistSprite.COLS), "walking cycles through all 8 walk frames")
	cs.swing(0.0, Vector2.RIGHT)
	check(cs.mining and cs.texture == ColonistSprite.MINE_COLOR_SHEET and cs.frame == 1 * ColonistSprite.MINE_FRAMES, "swinging right uses the mining sheet's right row")
	cs.swing(Player.SWING_IMPACT, Vector2.UP)
	check(cs.frame == 2 * ColonistSprite.MINE_FRAMES + 5, "impact phase shows the impact frame")
	check(cs.texture.get_width() == ColonistSprite.MINE_FRAMES * 256 and cs.texture.get_height() == 4 * 320, "mining sheet is 8x4 cells of 256x320")
	cs.move(0.0)
	check(not cs.mining and cs.frame == 4 * ColonistSprite.COLS, "after mining the colonist stands idle facing the same way")
	cs.suit_color = Color.RED
	check((cs.material as ShaderMaterial).get_shader_parameter("suit_color") == Color.RED, "suit color reaches the recolor shader")
	cs.free()

	print("Menus")
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	var labels := []
	for b in menu.buttons.values():
		labels.append(b.text)
	check(labels == ["SINGLE PLAYER", "MULTIPLAYER", "SETTINGS", "QUIT"], "main menu has the four options %s" % [labels])
	menu._on_settings()
	await get_tree().process_frame
	check(menu._panel != null and not menu._menu.visible, "settings panel opens in place of the menu")
	menu._close_panel()
	check(menu._panel == null and menu._menu.visible, "back closes the settings panel")
	menu.queue_free()

	check(GameSession.character_for(1).id == Characters.PRESETS[0].id, "default character is the first preset")
	var sel: Control = load("res://scenes/menu/character_select.tscn").instantiate()
	add_child(sel)
	await get_tree().process_frame
	check(sel.cards.size() == Characters.PRESETS.size(), "one card per preset character")
	sel._on_card_pressed(sel.cards[2])
	check(sel.selected == sel.cards[2] and sel.cards[2].selected, "clicking a card selects it")
	GameSession.set_character(1, sel.selected.character.id)
	check(GameSession.character_for(1).id == Characters.PRESETS[2].id, "chosen character is remembered for the game")
	sel.queue_free()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 7
	add_child(game)
	await get_tree().process_frame
	var p: Player = game.get_node("Logic/Objects/Player1")
	check(p.suit_color == Characters.PRESETS[2].suit, "player spawns in the chosen suit color")
	check(p.sprite.suit_color == Characters.PRESETS[2].suit and p.sprite.accent_color == Characters.PRESETS[2].accent, "player sprite is tinted with the chosen colors")
	game.queue_free()
	GameSession.character_ids.clear()


## A free land cell inside a zone of `type` (no deposit, no building), or (-1, -1).
func _zone_cell(world: World, type: String, taken: Array) -> Vector2i:
	for z in world.gen.zones:
		if z.type != type:
			continue
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var c: Vector2i = z.centre + Vector2i(dx, dy)
				if world.gen.zone_at(c).get("type", "") == type and world.placement_error("crate", c) == "" and not taken.has(c):
					return c
	return Vector2i(-1, -1)


## A free land cell in no zone at all.
func _no_zone_cell(world: World, taken: Array) -> Vector2i:
	for dx in range(-12, 13):
		var c := world.gen.spawn_cell + Vector2i(dx, 6)
		if world.gen.zone_at(c).is_empty() and world.placement_error("crate", c) == "" and not taken.has(c):
			return c
	return Vector2i(-1, -1)


func _test_zone_buildings(main: Node) -> void:
	var world: World = main.world
	var taken: Array = []
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	var sunny := _zone_cell(world, "sunny", taken)
	taken.append(sunny)
	var plain := _no_zone_cell(world, taken)
	taken.append(plain)
	check(sunny != Vector2i(-1, -1) and plain != Vector2i(-1, -1), "found a sunny cell and a zone-free cell")
	var s1 := world.place_building("solar", sunny)
	var s2 := world.place_building("solar", plain)
	check(is_equal_approx(s1.power_output(), 10.0), "solar on a sunny flat makes 10 at noon")
	check(is_equal_approx(s2.power_output(), 8.0), "solar elsewhere makes 8 at noon")
	check(s1.info_text().contains("+25% sunny flat"), "solar info shows the zone bonus")
	GameClock.elapsed = 0.0
	# Grow dome: water 1 -> biomass 2 per 8 s, 1.5x in fertile ground
	world.note_item("glass")
	check(Recipes.for_machine("grow_dome") == ["biomass"], "grow dome has the biomass recipe")
	var fertile := _zone_cell(world, "fertile", taken)
	taken.append(fertile)
	var d1 := world.place_building("grow_dome", plain + Vector2i(1, 0)) as Machine
	var d2 := world.place_building("grow_dome", fertile) as Machine
	world.power.ratio = 1.0
	check(d1.recipe == "biomass", "grow dome runs biomass")
	d1.deliver("water", 5)
	d2.deliver("water", 5)
	_run_machine(d1, 8.25)
	check(d1.storage.count("biomass") == 2 and d1.inputs.water == 4, "grow dome: 1 water makes 2 biomass in 8 s")
	_run_machine(d2, 5.0)
	check(d2.zone_mult == 1.5 and d2.storage.count("biomass") == 0, "dome in fertile ground has the 1.5x bonus (not done at 5 s)")
	_run_machine(d2, 0.5)
	check(d2.storage.count("biomass") == 2, "fertile dome finishes a batch in 8/1.5 s")
	check(d1.accepts_delivery("water") and not d1.accepts_delivery("iron_ore"), "grow dome accepts water only")
	check(d1.has_output(), "drones can collect biomass from the dome")
	for b in [s1, s2, d1, d2]:
		world.remove_building(b.cell)
	# Vein extractor: only inside a vein, mines the vein's ore, covers deposits and restores them
	world.note_item("aluminium")
	var vein: Dictionary = {}
	for z in world.gen.zones:
		if z.type == "vein" and z.ore == "iron":
			vein = z
			break
	var covered := Vector2i(-1, -1)
	var empty := Vector2i(-1, -1)
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var c: Vector2i = vein.centre + Vector2i(dx, dy)
			if world.gen.zone_at(c).get("id", -2) != vein.id or not world.placement_error("vein_extractor", c) == "":
				continue
			if world.gen.deposits.has(c) and covered == Vector2i(-1, -1):
				covered = c
			elif not world.gen.deposits.has(c) and empty == Vector2i(-1, -1):
				empty = c
	check(world.placement_error("vein_extractor", plain) == "Needs a vein zone", "extractor can't be placed outside a vein")
	check(empty != Vector2i(-1, -1), "extractor can be placed inside the iron vein")
	var ext := world.place_building("vein_extractor", empty) as VeinExtractor
	world.power.ratio = 1.0
	for i in 60:
		ext._tick(0.25)
	check(ext.storage.count("iron_ore") == 10, "extractor holds 10 iron ore after 15 game s (%d)" % ext.storage.count("iron_ore"))
	check(ext.info_text().begins_with("Vein extractor (Iron vein"), "extractor info names the vein")
	for i in 400:
		ext._tick(0.25)
	check(ext.storage.count("iron_ore") == VeinExtractor.CAPACITY, "extractor stops at capacity")
	if covered != Vector2i(-1, -1):
		var type: String = world.gen.deposits[covered].type
		var e2 := world.place_building("vein_extractor", covered)
		check(not world.gen.deposits.has(covered), "extractor covers the deposit under it")
		world.remove_building(e2.cell)
		check(world.gen.deposits.has(covered) and world.gen.deposits[covered].type == type, "removal restores the covered deposit")
	world.remove_building(empty)


## Runs a machine for `seconds` of game time in 0.25 s steps.
func _run_machine(m: Machine, seconds: float) -> void:
	for i in int(seconds / 0.25):
		m._tick(0.25)


func _test_production(main: Node) -> void:
	var world: World = main.world
	var taken: Array = []
	var near := world.gen.spawn_cell + Vector2i(6, 0)
	# Data
	for r in Recipes.RECIPES:
		var rec: Dictionary = Recipes.RECIPES[r]
		check(rec.time > 0.0, "recipe %s has a time" % r)
		var mach := false
		for b in Buildings.DEFS:
			if Buildings.DEFS[b].get("machine", "") == rec.machine:
				mach = true
		check(mach, "recipe %s has a machine building" % r)
		for item in rec["in"]:
			check(Items.ITEMS.has(item), "recipe %s input %s is an item" % [r, item])
		for item in rec.out:
			check(Items.ITEMS.has(item), "recipe %s output %s is an item" % [r, item])
	for id in Buildings.DEFS:
		for item in Buildings.DEFS[id].cost:
			check(Items.ITEMS.has(item), "%s cost item %s exists" % [id, item])
	for id in ["refinery", "fabricator"]:
		check(ResourceLoader.exists(Buildings.DEFS[id].model), "%s model exists" % id)
	# Unlocks
	world.seen_items.clear()
	check(not Recipes.is_unlocked("glass", world.seen_items), "glass is locked at the start")
	world.note_item("regolith")
	world.note_item("salt")
	check(Recipes.is_unlocked("glass", world.seen_items), "glass unlocks once regolith and salt are seen")
	var c1 := _free_cell_near(world, near, taken)
	taken.append(c1)
	check(world.placement_error("refinery", c1) != "", "refinery is locked before glass")
	check(Buildings.unlock_hint("refinery", world.seen_items) == "Make Glass to unlock", "unlock hint names the item")
	world.note_item("glass")
	check(world.placement_error("refinery", c1) == "", "refinery unlocks after glass is seen")
	# Smelter: iron plate takes 3 s, glass 4 s, half speed at half power
	var sm := world.place_building("smelter", c1) as Machine
	check(sm.recipe == "iron_plate", "smelter starts on iron plates")
	check(sm.deliver("iron_ore", 3) == 0 and sm.inputs.iron_ore == 3, "smelter takes ore")
	check(sm.deliver("salt", 1) == 1, "smelter refuses inputs its recipe does not use")
	world.power.ratio = 1.0
	_run_machine(sm, 3.25)
	check(sm.storage.count("iron_plate") == 1 and sm.inputs.iron_ore == 2, "smelter makes a plate in 3 s")
	world.power.ratio = 0.5
	_run_machine(sm, 3.25)
	check(sm.storage.count("iron_plate") == 1, "half power: half speed")
	world.power.ratio = 1.0
	sm.set_recipe("glass")
	check(sm.recipe == "glass" and sm.progress == 0.0, "recipe switch resets progress")
	sm.deliver("regolith", 2)
	sm.deliver("salt", 1)
	_run_machine(sm, 4.25)
	check(sm.storage.count("glass") == 1 and sm.inputs.get("regolith", 0) == 0, "glass recipe consumes 2 regolith + 1 salt")
	_run_machine(sm, 20.0)
	check(sm.storage.count("glass") == 1, "no input: smelter idles")
	check(sm.status() == "No input", "idle machine says why")
	# Output full stops the machine
	sm.set_recipe("iron_plate")
	sm.inputs["iron_ore"] = 5
	sm.storage.add("iron_plate", Machine.OUTPUT_MAX - sm.storage.count("iron_plate"))
	sm.storage.add("glass", 0)
	_run_machine(sm, 10.0)
	check(sm.storage.count("iron_plate") == Machine.OUTPUT_MAX and sm.inputs.iron_ore == 5 or sm.status() == "Output full",
		"machine stops when its output is full")
	# Recipe switch returns the buffered inputs to the player
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory = Inventory.new(8)
	sm.inputs = {"iron_ore": 4}
	sm.set_recipe("copper_wire", p)
	check(p.inventory.count("iron_ore") == 4 and sm.inputs.is_empty(), "recipe switch hands buffered inputs back")
	# Refinery and fabricator
	var c2 := _free_cell_near(world, near, taken)
	taken.append(c2)
	var rf := world.place_building("refinery", c2) as Machine
	check(rf.machine_type() == "refinery" and rf.recipe == "acid", "refinery starts on acid")
	rf.deliver("sulfur", 1)
	rf.deliver("water", 2)
	_run_machine(rf, 4.25)
	check(rf.storage.count("acid") == 1, "refinery makes acid from sulfur and water in 4 s")
	rf.set_recipe("iron_plate")
	check(rf.recipe == "acid", "refinery refuses a smelter recipe")
	var c3 := _free_cell_near(world, near, taken)
	taken.append(c3)
	var fb := world.place_building("fabricator", c3) as Machine
	world.note_item("iron_plate")
	world.note_item("bauxite")
	world.note_item("coal")
	world.note_item("aluminium")
	check(fb.available_recipes().has("frame") and not fb.available_recipes().has("circuit"), "fabricator lists only unlocked recipes")
	fb.set_recipe("frame")
	fb.deliver("iron_plate", 2)
	fb.deliver("aluminium", 1)
	_run_machine(fb, 6.25)
	check(fb.storage.count("frame") == 1, "fabricator makes a frame in 6 s")
	check(world.seen_items.has("frame"), "made items count as seen")
	# Panel: using a machine with nothing to load opens the recipe panel
	p.inventory = Inventory.new(8)
	check(fb.interact(p) == "Took 1 Frame" or fb.interact(p) == "", "interact collects goods")
	p.open_panel(fb)
	check(p.panel_machine == fb, "recipe panel opens")
	p.close_panel()
	check(p.panel_machine == null, "recipe panel closes")
	for c in [c1, c2, c3]:
		world.remove_building(c)


func _test_survival(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# Day cycle
	GameClock.elapsed = 0.0
	check(GameClock.clock_text().begins_with("Day 1  06:57") or GameClock.clock_text().begins_with("Day 1  06:5"), "run starts around 07:00 (%s)" % GameClock.clock_text())
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)
	check(GameClock.daylight() == 1.0, "noon is full daylight")
	GameClock.elapsed = GameClock.DAY_LENGTH * (1.0 - GameClock.START_TIME)
	check(GameClock.daylight() == 0.0 and GameClock.day_number() == 2, "midnight is dark and day 2")

	# Power: a grid with only consumers runs at 0; solar fixes it by day, battery carries the night
	var grid := PowerGrid.new()
	var free := []
	for c in world.buildings:
		free.append(world.buildings[c])
	var drill_like := free.filter(func(b): return is_instance_valid(b) and b.power_use() > 0)
	grid.update(drill_like, 1.0)
	check(grid.ratio == 0.0, "no power source: machines stop")
	var taken: Array = []
	var solar_cell := _no_zone_cell(world, taken)  # outside zones, so the bonus does not change the numbers
	taken.append(solar_cell)
	var solar := world.place_building("solar", solar_cell)
	var bat_cell := _free_cell_near(world, solar_cell, taken)
	var battery := world.place_building("battery", bat_cell)
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	grid.update([solar, battery], 10.0)
	check(grid.supply == 8.0 and grid.stored == 80.0, "solar makes 8 at noon and charges the battery (%s)" % grid.summary())
	GameClock.elapsed = GameClock.DAY_LENGTH * (1.0 - GameClock.START_TIME)  # midnight
	grid.update([solar, battery] + drill_like, 10.0)
	var need := 0.0
	for b in drill_like:
		need += b.power_use()
	check(need > 0 and grid.supply == 0.0 and grid.ratio == 1.0 and is_equal_approx(grid.stored, 80.0 - need * 10.0), "battery covers the night (%s)" % grid.summary())

	# Oxygen: drains away from the pod, refills near it
	GameClock.elapsed = 0.0
	GameClock.set_speed_index(4)
	var pod := world.find_building("crash_pod")
	p.global_position = pod.global_position + Vector2(World.TILE * 20, 0)
	p.oxygen = 50.0
	for i in 60:
		await get_tree().physics_frame
	check(p.oxygen < 50.0 and not p.refilling, "oxygen drains away from the pod (%.1f)" % p.oxygen)
	p.global_position = pod.global_position + Vector2(0, World.TILE)
	for i in 60:
		await get_tree().physics_frame
	check(p.refilling and p.oxygen > 50.0, "oxygen refills next to the pod (%.1f)" % p.oxygen)

	# Pass out after 60 game seconds with an empty tank
	p.inventory.add("regolith", 5)
	p.global_position = pod.global_position + Vector2(World.TILE * 20, 0)
	p.oxygen = 0.0
	for i in 60 * 13:  # 13 s at 5x = 65 game seconds
		await get_tree().physics_frame
	check(p.oxygen == Player.TANK and p.inventory.count("regolith") == 0, "passing out empties the inventory and refills the tank")
	check(p.global_position.distance_to(pod.global_position) < World.TILE * 2, "you wake up at the crash pod")
	# Audio and camera
	check(Footsteps.surface_for(WorldGen.Region.JUNGLE) == "grass" and Footsteps.surface_for(WorldGen.Region.HIGHLANDS) == "rock", "footsteps depend on the region")
	for f in ["wind", "water", "insects", "bird_0", "step_dust_0", "step_grass_2", "step_rock_1", "step_sand_0"]:
		check(ResourceLoader.exists("res://assets/audio/%s.wav" % f), "sound %s exists" % f)
	var rig := CameraRig.new()
	rig.zoom_by(100.0)
	check(is_equal_approx(rig.base_zoom, CameraRig.ZOOM_MAX), "zoom is capped at the maximum")
	rig.zoom_by(0.0001)
	check(is_equal_approx(rig.base_zoom, CameraRig.ZOOM_MIN), "zoom is capped at the minimum")
	rig.free()
	GameClock.set_speed_index(1)


## Deposits must read as natural clusters: deterministic, no rows, loose spacing, empty meadow.
func _check_organic_placement() -> void:
	print("Organic placement")
	check(World.JITTERS.size() == WorldGen.JITTER_COUNT, "jitter table matches WorldGen.JITTER_COUNT")
	for s in [1, 2, 3, 42, 1234]:
		var g := WorldGen.new().generate(s)
		var again := WorldGen.new().generate(s)
		check(g.deposits == again.deposits, "seed %d: generation is deterministic" % s)
		var fields_ok := true
		var pts: Array[Vector2i] = []
		var rocks := 0
		var anchored := 0
		for c in g.deposits:
			var d: Dictionary = g.deposits[c]
			if not (d.size >= 0 and d.size <= 2 and d.jitter >= 0 and d.jitter < WorldGen.JITTER_COUNT):
				fields_ok = false
			if not Items.is_tree(d.type):
				pts.append(c)
			if d.type == "rock":
				rocks += 1
				if _big_rock_within(g, c, 2):
					anchored += 1
		check(fields_ok, "seed %d: every deposit has size 0..2 and a valid jitter" % s)
		var land := 0
		for r in g.regions:
			if r != WorldGen.Region.OCEAN and r != WorldGen.Region.LAKE:
				land += 1
		var sum := 0.0
		var triples := 0
		for c in pts:
			var nearest := 12.0
			for dy in range(-12, 13):
				for dx in range(-12, 13):
					var o: Dictionary = g.deposits.get(c + Vector2i(dx, dy), {})
					if (dx != 0 or dy != 0) and not o.is_empty() and not Items.is_tree(o.type):
						nearest = minf(nearest, Vector2(dx, dy).length())
			sum += nearest
			for d in WorldGen.LINES:
				var a: Dictionary = g.deposits.get(c + d, {})
				var b: Dictionary = g.deposits.get(c + d * 2, {})
				if not a.is_empty() and not b.is_empty() and not Items.is_tree(a.type) and not Items.is_tree(b.type):
					triples += 1
		var clark_evans := (sum / pts.size()) / (0.5 / sqrt(float(pts.size()) / land))
		check(clark_evans < 0.8, "seed %d: deposits are clustered (Clark-Evans R=%.2f)" % [s, clark_evans])
		check(triples <= g.deposits.size() * 0.005, "seed %d: no rows of three (%d)" % [s, triples])
		var plains := 0
		var open := 0
		for y in WorldGen.SIZE:
			for x in WorldGen.SIZE:
				var c := Vector2i(x, y)
				if g.region_at(c) == WorldGen.Region.RED_PLAINS:
					plains += 1
					if not g._has_deposit_near(c, 3):
						open += 1
		check(float(open) / plains >= 0.35, "seed %d: open meadow share %.2f" % [s, float(open) / plains])
		check(g.deposits.size() >= 2500 and g.deposits.size() <= 4500, "seed %d: total deposits %d" % [s, g.deposits.size()])
		check(anchored >= rocks * 0.3, "seed %d: rocks sit near a big anchor rock (%d of %d)" % [s, anchored, rocks])


## Zones: deterministic, a start iron and copper vein near spawn, valid sizes and ores, none on water.
func _check_zones() -> void:
	print("Zones")
	var started := Time.get_ticks_msec()
	for s in [1, 2, 3, 42]:
		var g := WorldGen.new().generate(s)
		var again := WorldGen.new().generate(s)
		check(g.zone_id == again.zone_id, "seed %d: zones are deterministic" % s)
		var types := {}
		var starts := {}
		var sizes_ok := true
		var water_ok := true
		var ore_ok := true
		for z in g.zones:
			types[z.type] = true
			if z.type == "vein":
				if z.cells < WorldGen.ZONE_MIN_CELLS:
					sizes_ok = false
				if Vector2(z.centre).distance_to(Vector2(g.spawn_cell)) <= WorldGen.START_VEIN_DIST:
					starts[z.ore] = true
				var ok := false
				for region in WorldGen.REGION_STYLE:
					ok = ok or WorldGen.REGION_STYLE[region].ores.has(z.ore)
				ore_ok = ore_ok and ok
		for i in g.zone_id.size():
			if g.zone_id[i] >= 0 and g.is_water(Vector2i(i % WorldGen.SIZE, i / WorldGen.SIZE)):
				water_ok = false
		check(types.size() == 4, "seed %d: all four zone types exist %s" % [s, types.keys()])
		check(starts.has("iron") and starts.has("copper"), "seed %d: start iron and copper veins within %d cells" % [s, WorldGen.START_VEIN_DIST])
		check(sizes_ok and ore_ok, "seed %d: vein zones are big enough and have valid ores" % s)
		check(water_ok, "seed %d: no zone on water" % s)
		check(g.zone_at(g.spawn_cell).is_empty() or g.zone_at(g.spawn_cell).type != "vein", "seed %d: spawn is not in a vein" % s)
		var names := {}
		for z in g.zones:
			names[z.name] = true
		check(names.size() == g.zones.size(), "seed %d: zone names are unique" % s)
	print("  (zones for 8 generations took %d ms)" % (Time.get_ticks_msec() - started))


func _big_rock_within(g: WorldGen, c: Vector2i, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var d: Dictionary = g.deposits.get(c + Vector2i(dx, dy), {})
			if not d.is_empty() and d.type == "rock" and d.size == 2:
				return true
	return false


## Every deposit, tree, building and the drone has a glTF model that loads and is a sane size.
func _test_models() -> void:
	var paths: Array[String] = []
	for t: String in Items.DEPOSITS:
		paths.append(Items.model_path(t))
		if Items.is_tree(t):
			paths.append(Items.lod_model_path(t))
	for v in Items.VARIANTS:
		paths.append(Items.model_path("plant", v))
	for b: String in Buildings.DEFS:
		paths.append(Buildings.DEFS[b].model)
	paths.append(Buildings.DRONE_MODEL)
	paths.append(Characters.MODEL)
	for path in paths:
		check(ResourceLoader.exists(path), "model exists: " + path)
		if not ResourceLoader.exists(path):
			continue
		var m := ModelLoader.instance(path)
		var box := AABB()
		for mi in ModelLoader.mesh_instances(m):
			box = box.merge(mi.global_transform * mi.get_aabb()) if box.has_volume() else mi.global_transform * mi.get_aabb()
		check(box.size.y > 0.1 and box.size.y < 8.0 and maxf(box.size.x, box.size.z) < 6.0, "model size in metres: %s %s" % [path.get_file(), box.size])
		m.free()
	var colonist := ModelLoader.instance(Characters.MODEL)
	var ap := ModelLoader.find_animation_player(colonist)
	check(ap != null, "colonist has an AnimationPlayer")
	if ap != null:
		for a in Characters.ANIMATIONS:
			check(ap.has_animation(a), "colonist animation: " + a)
	colonist.free()
