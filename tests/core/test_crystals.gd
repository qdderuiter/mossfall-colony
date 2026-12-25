extends "res://tests/test_base.gd"
## Tuning crystals (#243): each crystal changes exactly its stat, one per machine, saved and loaded, and the violet bonus rate.


const TRIALS := 1000
const BONUS_TOLERANCE := 0.03  # the spec's window around the 20% bonus chance
const ROLL_SEED := 42  # fixed, so the same 1000 rolls come up on every run
const AMBER_SPEED_EXPECTED := 1.25  # +25%
const AZURE_POWER_EXPECTED := 0.7  # -30% draw
const IRON_PLATE_BATCH_SECONDS := 1.0  # one tick, short of the 3 s batch so no output lands mid-check


func run() -> bool:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	world.power.ratio = 1.0
	var spot := _open_block(world, Vector2i(3, 3), 2)
	var m := world.place_building("smelter", spot) as Smelter
	print("Tuning crystals: stats")
	_test_each_crystal_changes_its_stat(m)
	print("Tuning crystals: one per machine")
	_test_one_crystal_per_machine(m)
	print("Tuning crystals: save and load")
	_test_save_round_trip(m)
	print("Tuning crystals: violet bonus rate")
	_test_violet_bonus_rate(m)
	print("Tuning crystals: goal, UI text and drop source")
	_test_goal_and_source(world, main.goals, m)
	main.queue_free()
	await get_tree().process_frame
	return true


## Each crystal moves its own stat and leaves the other two where they were.
func _test_each_crystal_changes_its_stat(m: Smelter) -> void:
	var base_power := m.power_use()
	var inv := Inventory.new(4)
	m.storage.clear()
	m.inputs["iron_ore"] = 5
	m._tick(IRON_PLATE_BATCH_SECONDS)
	var base_progress := m.progress
	m.progress = 0.0

	inv.add(Items.CRYSTAL_AMBER, 1)
	check(m.slot_crystal(Items.CRYSTAL_AMBER, inv), "amber crystal slots into an empty machine")
	m._tick(IRON_PLATE_BATCH_SECONDS)
	check(is_equal_approx(m.progress / base_progress, AMBER_SPEED_EXPECTED)
		and is_equal_approx(m.power_use(), base_power) and m.bonus_chance() == 0.0,
		"amber crystal: +25%% speed (%.3f x), power and bonus unchanged" % (m.progress / base_progress))
	m.remove_crystal(inv)
	m.progress = 0.0

	inv.add(Items.CRYSTAL_AZURE, 1)
	check(m.slot_crystal(Items.CRYSTAL_AZURE, inv) and is_equal_approx(m.power_use(), base_power * AZURE_POWER_EXPECTED)
		and is_equal_approx(m.crystal_speed_mult(), 1.0) and m.bonus_chance() == 0.0,
		"azure crystal: -30%% power draw (%.2f), speed and bonus unchanged" % m.power_use())
	m.remove_crystal(inv)

	inv.add(Items.CRYSTAL_VIOLET, 1)
	check(m.slot_crystal(Items.CRYSTAL_VIOLET, inv) and is_equal_approx(m.bonus_chance(), Items.CRYSTAL_BONUS_CHANCE)
		and is_equal_approx(m.power_use(), base_power) and is_equal_approx(m.crystal_speed_mult(), 1.0),
		"violet crystal: 20% bonus chance, speed and power unchanged")
	m.remove_crystal(inv)
	m.storage.clear()
	m.inputs.clear()


## Only one crystal fits; removing gives the crystal back and empties the slot.
func _test_one_crystal_per_machine(m: Smelter) -> void:
	var inv := Inventory.new(4)
	inv.add(Items.CRYSTAL_AMBER, 2)
	inv.add(Items.CRYSTAL_AZURE, 1)
	check(m.slot_crystal(Items.CRYSTAL_AMBER, inv) and m.crystal == Items.CRYSTAL_AMBER and inv.count(Items.CRYSTAL_AMBER) == 1,
		"first crystal slots and leaves the rest in the inventory")
	check(not m.slot_crystal(Items.CRYSTAL_AZURE, inv) and m.crystal == Items.CRYSTAL_AMBER and inv.count(Items.CRYSTAL_AZURE) == 1,
		"a second crystal is refused while one is slotted")
	check(not m.slot_crystal("iron_plate", inv) and m.crystal == Items.CRYSTAL_AMBER,
		"a non-crystal item is refused")
	check(m.remove_crystal(inv) == Items.CRYSTAL_AMBER and m.crystal == "" and inv.count(Items.CRYSTAL_AMBER) == 2,
		"removing returns the crystal to the inventory and empties the slot")
	check(m.remove_crystal(inv) == "", "removing from an empty slot gives nothing back")

	var full := Inventory.new(1)
	full.add("iron_plate", 1)
	m.crystal = Items.CRYSTAL_AZURE
	check(m.remove_crystal(full) == "" and m.crystal == Items.CRYSTAL_AZURE,
		"a crystal stays slotted when the inventory has no room")
	m.remove_crystal(inv)


## The slot is saved, and a save from before #243 (no "crystal" key) loads with an empty slot.
func _test_save_round_trip(m: Smelter) -> void:
	m.crystal = Items.CRYSTAL_VIOLET
	var saved := m.to_save()
	m.crystal = ""
	m.from_save(saved)
	var old_save := saved.duplicate()
	old_save.erase("crystal")
	m.crystal = Items.CRYSTAL_AMBER
	m.from_save(old_save)
	check(saved.get("crystal", "") == Items.CRYSTAL_VIOLET and m.crystal == "",
		"slotted crystal is saved; a save without it loads with an empty slot")
	m.from_save(saved)
	check(m.crystal == Items.CRYSTAL_VIOLET, "slotted crystal comes back on load")
	m.crystal = ""


## 1000 batch rolls with a violet crystal land within 3 points of 20% (fixed seed, so repeatable).
func _test_violet_bonus_rate(m: Smelter) -> void:
	var inv := Inventory.new(1)
	inv.add(Items.CRYSTAL_VIOLET, 1)
	m.slot_crystal(Items.CRYSTAL_VIOLET, inv)
	m.seed_rng(ROLL_SEED)
	var hits := 0
	for _i in TRIALS:
		if m.roll_bonus():
			hits += 1
	var rate := float(hits) / TRIALS
	check(absf(rate - Items.CRYSTAL_BONUS_CHANCE) <= BONUS_TOLERANCE,
		"violet bonus fires on %.3f of %d batches (want 0.200 within 0.030)" % [rate, TRIALS])
	m.remove_crystal(inv)


## Tuning a machine fires the goal event, effect lines exist, _tick adds violet bonus, and drops are valid.
func _test_goal_and_source(world: World, tracker: GoalTracker, m: Smelter) -> void:
	check(not Goals.row("tune_machine").is_empty(), "tune_machine goal exists in Goals")
	for c: String in Items.CRYSTALS:
		check(Items.crystal_effect(c) != "", "crystal %s has an effect line" % c)
	var before := int(tracker.progress.get("tune_machine", 0))
	var inv := Inventory.new(1)
	inv.add(Items.CRYSTAL_VIOLET, 1)
	check(m.slot_crystal(Items.CRYSTAL_VIOLET, inv), "violet crystal slots for goal and tick check")
	check(int(tracker.progress.get("tune_machine", 0)) == before + 1, "slotting a crystal increments the tune_machine goal")
	var saw_bonus := false
	m.recipe = "iron_plate"
	m.seed_rng(ROLL_SEED)
	for _i in 30:
		m.storage.clear()
		m.inputs["iron_ore"] = 1
		m.progress = 0.0
		_run_machine(m, 4.0)
		if m.storage.count("iron_plate") == 2:
			saw_bonus = true
			break
	check(saw_bonus, "violet crystal _tick outputs an extra iron plate on a bonus roll")
	m.remove_crystal(inv)
	m.storage.clear()
	m.inputs.clear()
	check(world.roll_tuning_crystal(false, false) == "", "ordinary deposits never drop tuning crystals")
	seed(ROLL_SEED)
	var valid_drops := true
	var saw_drop := false
	for _i in 40:
		var d := world.roll_tuning_crystal(true, false)
		if d != "":
			if d in Items.CRYSTALS:
				saw_drop = true
			else:
				valid_drops = false
	check(valid_drops and saw_drop, "meteor tuning crystal rolls return valid crystal ids and drop at least one")
