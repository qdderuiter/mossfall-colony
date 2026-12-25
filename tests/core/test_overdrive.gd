extends "res://tests/test_base.gd"
## Overdrive (#879): faster for more power, off by itself on a short grid, saved, and shown on the machine.

const SPEED_EXPECTED := 1.5
const POWER_EXPECTED := 2.5
const HALF_BATCH_SECONDS := 1.0  # well short of the 3 s plate batch, also at 1.5x


func run() -> bool:
	print("Machine overdrive")
	var main := await _fresh_run()
	var world: World = main.world
	world.power.ratio = 1.0
	var m := world.place_building("smelter", _open_block(world, Vector2i(3, 3), 2)) as Smelter
	var player: Player = main.get_node("Logic/Objects/Player1")
	m.inputs["iron_ore"] = 5

	var base_power := m.power_use()
	m._tick(HALF_BATCH_SECONDS)
	var base_progress := m.progress
	m.progress = 0.0
	player.press_on(m, "prev", true)
	m._tick(HALF_BATCH_SECONDS)
	check(m.overdrive and is_equal_approx(m.progress / base_progress, SPEED_EXPECTED) and is_equal_approx(m.power_use() / base_power, POWER_EXPECTED),
		"Shift+Q overdrives a machine: %.2fx speed for %.2fx power" % [m.progress / base_progress, m.power_use() / base_power])

	var shown := m.info_text().contains("[Overdrive]")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(m.to_save()))
	m.overdrive = false
	m.from_save(saved)
	var kept := m.overdrive
	saved.erase("overdrive")
	m.from_save(saved)
	check(shown and kept and not m.overdrive and not m.info_text().contains("[Overdrive]"),
		"the machine shows its overdrive, a save keeps it, and an older save loads with it off")

	m.overdrive = true
	world.power.ratio = 0.8
	m._tick(HALF_BATCH_SECONDS)
	var stopped := not m.overdrive
	var refusal := player.press_on(m, "prev", true)
	var stayed_off := not m.overdrive
	world.power.ratio = 1.0
	player.press_on(m, "prev", true)
	check(stopped and stayed_off and m.overdrive, "overdrive goes off on a short grid and stays off until there is power (\"%s\")" % refusal)

	main.queue_free()
	await get_tree().process_frame
	return true
