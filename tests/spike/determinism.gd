extends Node
## THROWAWAY (#522): runs the colony and writes a per-game-second digest of every kind of state, so two runs can be compared.
##   godot --headless --fixed-fps 60 --path . res://tests/spike/determinism.tscn -- out=a.json seconds=300 size=typical [seeded=1]

var args := {"seconds": "300", "size": "typical", "seeded": "0"}


func _ready() -> void:
	SaveSystem.dir = "user://spike_saves"
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	if args.seeded == "1":
		seed(1)
	var main := SpikeColony.new_main(self)
	await get_tree().process_frame
	var world: World = main.world
	var placed := SpikeColony.build(main, args.size)
	var n := 0
	for b: Building in world.buildings.values():
		if b is Machine:
			if args.seeded == "1":
				(b as Machine).seed_rng(n)
			if n == 0:
				(b as Machine).crystal = Items.CRYSTAL_VIOLET  # its bonus roll is the only machine RNG
			n += 1
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(SpikeColony.mining_spot(world) + Vector2i(2, 0))
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	GameClock.set_speed_index(1)
	var t0 := GameClock.elapsed
	var rows: Array[Dictionary] = []
	var next := 1.0
	var pickups := [0]
	world.item_picked_up.connect(func(_p: Player, _i: String, c: int) -> void: pickups[0] += c)
	Input.action_press("p1_left")
	while GameClock.elapsed - t0 < float(args.seconds):
		await get_tree().process_frame
		var t := GameClock.elapsed - t0
		if t > 2.0 and not Input.is_action_pressed("p1_use"):
			Input.action_press("p1_use")
		if t >= next:
			next += 1.0
			rows.append(_digest(world, p, t))
	var made := {}
	for b: Building in world.buildings.values():
		for item: String in b.output_counts():
			made[item] = int(made.get(item, 0)) + int(b.output_counts()[item])
	var f := FileAccess.open(args.out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"args": args, "placed": placed, "rows": rows, "stock": made, "picked_up": pickups[0], "frames": Engine.get_process_frames()}))
	f.close()
	print("determinism run done: ", placed, " rows ", rows.size(), " stock ", made, " picked up ", pickups[0])
	get_tree().quit()


func _digest(world: World, p: Player, t: float) -> Dictionary:
	var drones: Array = SpikeColony.drones(world).map(func(d: Drone) -> Array: return [d.global_position.x, d.global_position.y, d.cargo_id, d.cargo])
	var settlers: Array = world.colony.settlers.map(func(s: Settler) -> Array: return [s.global_position.x, s.global_position.y, s.job_id, s.at_home])
	var fauna: Array = world.fauna.animals.map(func(a: Fauna.Animal) -> Array: return [a.cell.x, a.cell.y, a.progress, a.state])
	var stores: Array = []
	var timers: Array = []
	for b: Building in world.buildings.values():
		var d := b.to_save()
		var clock := {}
		for k: String in ["timer", "progress", "starve_timer", "charge", "left"]:
			if d.has(k):
				clock[k] = d[k]
				d.erase(k)
		stores.append(d)
		timers.append(clock)
	return {"t": t, "clock": str(GameClock.elapsed).md5_text(), "drones": var_to_str(drones).md5_text(), "settlers": var_to_str(settlers).md5_text(),
		"fauna": var_to_str(fauna).md5_text(), "stores": var_to_str(stores).md5_text(), "timers": var_to_str(timers).md5_text(),
		"player": var_to_str([p.global_position, p.inventory.to_save()]).md5_text(), "deposits": var_to_str(world._deposit_changes()).md5_text(),
		"pos": {"drones": drones, "settlers": settlers, "fauna": fauna}}
