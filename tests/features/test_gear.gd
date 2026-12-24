extends "res://tests/test_base.gd"
## Gear.


func run() -> bool:
	_test_icons()
	await _test_stories()
	await _test_gear()
	return true


## Issue #187: player gear (pick, backpack, boots): numbers, crafting, equipping, saving, goals and the bar.
func _test_gear() -> void:
	print("Player gear")
	var values := {}
	for slot: String in Gear.GEAR:
		values[slot] = Gear.GEAR[slot].tiers.map(func(t: Dictionary) -> float: return float(t.value))
	check(values == {"tool": [1.0, 1.4, 2.0], "backpack": [0.0, 4.0, 8.0], "boots": [1.0, 1.1, 1.2]},
		"GEAR has a base and two upgrades for the pick, backpack and boots (%s)" % values)

	GameSession.set_character(1, "kael")  # no perk on walking or mining
	var main := await _fresh_run()
	var world: World = main.world
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")

	# Walk speed (walked for real, from spawn)
	GameClock.set_speed_index(1)  # a paused colonist neither walks nor mines
	for tier in [0, 1, 2]:
		p.wear("boots", tier)
		check(is_equal_approx(p.walk_speed(), Player.SPEED * [1.0, 1.1, 1.2][tier]), "boots tier %d walks %.0f px/s" % [tier, p.walk_speed()])
	Input.action_press("p1_down")
	for i in 20:
		await get_tree().physics_frame
	check(absf(p.velocity.length() - Player.SPEED * 1.2) < 0.5, "the colonist really walks 20%% faster (%.1f px/s)" % p.velocity.length())
	Input.action_release("p1_down")
	p.wear("boots", 0)
	for i in 20:
		await get_tree().physics_frame

	# Mining time: one call of the mining step per tier, on the same deposit
	var iron := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron":
			iron = c
			break
	p.target_cell = iron
	var step := 0.1
	var progress: Array[float] = []
	for tier in [0, 1, 2]:
		p.wear("tool", tier)
		p.mine_progress = 0.0
		Input.action_press("p1_use")
		p._process_use(step)
		Input.action_release("p1_use")
		progress.append(p.mine_progress)
	check(progress[0] > 0.0 and is_equal_approx(progress[1] / progress[0], 1.4) and is_equal_approx(progress[2] / progress[0], 2.0),
		"a Mk2 pick mines 1.4x and a Mk3 pick 2x as fast %s" % [progress])
	p.wear("tool", 1)
	check(is_equal_approx(p.hit_time("iron"), Items.DEPOSITS.iron.hit_time / 1.4), "the hit time shrinks by the same factor")
	p.wear("tool", 0)
	p.mine_progress = 0.0
	GameClock.set_speed_index(0)

	# Slot count
	for tier in [0, 1, 2]:
		p.wear("backpack", tier)
		check(p.inventory.slots.size() == 8 + [0, 4, 8][tier], "backpack tier %d carries %d slots" % [tier, p.inventory.slots.size()])
	p.wear("backpack", 0)

	# Crafting at the fabricator
	var makes := Recipes.for_machine("fabricator")
	var craftable := true
	for slot: String in Gear.GEAR:
		for tier in range(1, Gear.max_tier(slot) + 1):
			var item: String = Gear.row(slot, tier).item
			craftable = craftable and makes.has(item) and Items.ITEMS.has(item) and Recipes.RECIPES[item].out == {item: 1}
	check(craftable, "every upgrade has a fabricator recipe")
	p.inventory.clear()
	var fab := world.place_building("fabricator", _spot_near(world, "fabricator", world.gen.spawn_cell + Vector2i(4, 4))) as Machine
	for item: String in Recipes.RECIPES.tool_mk2["in"]:
		world.note_item(item)  # a recipe unlocks once the colony has seen its inputs
	fab.set_recipe("tool_mk2")
	for item: String in Recipes.RECIPES.tool_mk2["in"]:
		fab.deliver(item, Recipes.RECIPES.tool_mk2["in"][item])
	_run_machine(fab, Recipes.RECIPES.tool_mk2.time + 1.0)
	fab.interact(p)
	check(p.inventory.count("tool_mk2") == 1, "the fabricator makes a Mk2 pick")

	# Equipping by clicking the inventory bar
	var bar: InventoryBar = hud.bars[0]
	check(fab.available_recipes().has("tool_mk2"), "the fabricator's recipe panel offers the pick")
	await get_tree().process_frame
	_click(bar.global_position + bar.slot_rect(0).get_center())
	await get_tree().process_frame
	check(p.gear.tool == 1 and p.inventory.count("tool_mk2") == 0, "clicking the pick in the inventory bar equips it")
	check(hud.message_toast() == "Equipped Pick Mk2: mines 1.4x as fast", "a toast says what changed (%s)" % hud.message_toast())
	p.inventory.add("tool_mk3")
	check(p.equip(0) and p.gear.tool == 2 and p.inventory.count("tool_mk2") == 1 and p.inventory.count("tool_mk3") == 0,
		"one pick is worn: the Mk3 replaces the Mk2, which comes back")
	check(not p.equip(0) and p.gear.tool == 2 and p.inventory.count("tool_mk2") == 1, "a worse pick is not put on")
	p.inventory.clear()
	p.wear("tool", 1)
	p.inventory.add("tool_mk3", 2)
	for i in range(1, p.inventory.slots.size()):
		p.inventory.slots[i] = {"id": "regolith", "count": Inventory.STACK_MAX}
	check(not p.equip(0) and p.gear.tool == 1 and p.inventory.count("tool_mk3") == 2, "with no room for the old pick nothing changes")
	p.inventory.slots[0] = {"id": "backpack_1", "count": 1}
	check(p.equip(0) and p.inventory.slots.size() == 12 and p.inventory.count("regolith") == 7 * Inventory.STACK_MAX,
		"wearing a backpack adds slots and keeps what was carried")

	# Colony log goals: optional, so they never hold a chapter back
	var tracker: GoalTracker = main.goals
	check(int(tracker.progress.get("gear_tool", 0)) > 0 and int(tracker.progress.get("gear_backpack", 0)) > 0 and not tracker.is_done("gear_tool"),
		"an early upgrade is remembered until its chapter opens")
	for g in Goals.GOALS:
		if g.chapter <= 4 and not Goals.is_optional(g):
			tracker.done[g.id] = 1.0
	hud.goal_overlay.toasts.clear()
	tracker.refresh()
	check(tracker.is_done("gear_tool") and tracker.is_done("gear_backpack") and hud.goal_overlay.toast_text() == "Goal done: Upgrade your pick",
		"the first upgrade of a slot ticks a log goal with a toast (%s)" % hud.goal_overlay.toast_text())
	check(tracker.current_chapter() == 5 and tracker.chapter_day(4) > 0 and not tracker.is_done("gear_boots")
		and tracker.left_over_goals().map(func(g: Dictionary) -> String: return g.id) == ["first_harvest", "gear_boots"],
		"missing boots do not hold chapter 4 back and stay open in the log")
	p.inventory.slots[0] = {"id": "boots_1", "count": 1}
	p.equip(0)
	check(tracker.is_done("gear_boots"), "the boots goal still ticks after its chapter")

	# Saving
	p.inventory.add("iron_plate", 3)
	p.inventory.slots[11] = {"id": "glass", "count": 5}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	p.wear("tool", 0)
	p.wear("boots", 0)
	p.wear("backpack", 0)
	p.from_save(saved)
	check(p.gear == {"tool": 1, "backpack": 1, "boots": 1} and p.inventory.slots.size() == 12 and p.inventory.count("glass") == 5,
		"gear and the backpack's contents come back from a save %s" % [p.gear])
	saved.erase("gear")
	p.from_save(saved)
	check(p.gear == Gear.base() and p.inventory.slots.size() == 8, "an old save starts with the base gear")

	# The bar at 1600x900
	var view := Vector2(1600, 900)
	var screen := Rect2(Vector2.ZERO, view)
	p.wear("backpack", 2)
	p.remember_building("crate")
	hud._fit_bars(view)
	var inside := screen.encloses(bar.get_rect())
	for i in p.inventory.slots.size():
		inside = inside and Rect2(Vector2.ZERO, bar.size).encloses(bar.slot_rect(i))
	var hotbar_right: float = hud.hotbar.left + QuickHotbar.frame_size(Player.HOTBAR_SIZE).x
	check(inside and bar.slot_size >= InventoryBar.MIN_SLOT and hotbar_right <= hud.minimap_rect(view).position.x,
		"16 slots, the gear slots and a full hotbar fit at 1600x900 (%s, hotbar to %.0f)" % [bar.get_rect(), hotbar_right])
	var second := GameSession.character_for(2)
	main.spawn_player(2, second.suit, second.accent)
	var p2: Player = hud.players[1]
	p2.wear("backpack", 2)
	hud._fit_bars(view)
	check(screen.encloses(hud.bars[1].get_rect()) and not bar.get_rect().intersects(hud.bars[1].get_rect()),
		"two big backpacks do not overlap %s %s" % [bar.get_rect(), hud.bars[1].get_rect()])
	main.queue_free()
	await get_tree().process_frame


## Issue #742: every item and gear piece has a short story of its own, shown when hovered.
func _test_stories() -> void:
	const MAX_SENTENCES := 2
	var ids: Array = Items.ITEMS.keys()
	for slot: String in Gear.GEAR:
		for tier in Gear.max_tier(slot) + 1:
			if not ids.has(Gear.icon(slot, tier)):
				ids.append(Gear.icon(slot, tier))
	var sentence_end := RegEx.create_from_string("[.!?](?=\\s|$)")  # "1.4x" is not an end, "arrived. It" is
	var bad: Array[String] = []
	var seen := {}
	for id: String in ids:
		var story := Stories.of(id)
		var sentences := sentence_end.search_all(story).size()
		if sentences < 1 or sentences > MAX_SENTENCES or seen.has(story):
			bad.append(id)
		seen[story] = true
	check(bad.is_empty() and Stories.STORIES.size() == ids.size(),
		"all %d item and gear ids have their own story of at most %d sentences %s" % [ids.size(), MAX_SENTENCES, bad])

	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var bar: InventoryBar = main.hud.bars[0]
	main.hud._fit_bars(Vector2(1600, 900))
	var wrong: Array[String] = []
	for id: String in Items.ITEMS:
		p.inventory.slots[0] = {"id": id, "count": 1}
		if bar.hover_story(bar.slot_rect(0).get_center()) != Stories.of(id):
			wrong.append(id)
	var index := 0
	for slot: String in Gear.GEAR:
		for tier in Gear.max_tier(slot) + 1:
			p.wear(slot, tier)
			if bar.hover_story(bar.gear_rect(index).get_center()) != Stories.of(Gear.icon(slot, tier)):
				wrong.append(Gear.icon(slot, tier))
		index += 1
	check(wrong.is_empty(), "hovering an inventory slot or a gear slot shows that piece's story %s" % [wrong])
	main.queue_free()
	GameSession.character_ids.clear()
	await get_tree().process_frame


## Issue #747: an icon of its own for every gear slot tier and upgrade item. Readability is checked by capture.
func _test_icons() -> void:
	var ids: Array[String] = []
	var looks := {}  # glyph layers as text -> true; two tiers with the same picture would share a key
	var own := true
	var bare := ModelIcons.new()
	for slot: String in Gear.GEAR:
		for tier in Gear.max_tier(slot) + 1:
			var id := Gear.icon(slot, tier)
			var item: String = Gear.row(slot, tier).item
			ids.append(id)
			looks[str(StatusLamps._glyph_layers(id))] = true
			own = own and (tier == 0 or id == item) and StatusLamps.has_icon_glyph(id) \
				and bare.icon_for(id) == StatusLamps.item_icon(id)
	bare.free()
	check(own and looks.size() == ids.size() and ids == ["tool_mk1", "tool_mk2", "tool_mk3", "backpack_0",
		"backpack_1", "backpack_2", "boots_0", "boots_1", "boots_2"],
		"every gear slot tier, empty or worn, and every upgrade item has its own glyph icon %s" % [ids])
