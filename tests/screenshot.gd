extends Node
## Saves a screenshot of the game after a few seconds. Needs a display (not --headless):
##   godot --path . res://tests/screenshot.tscn -- out=/tmp/shot.png seed=42 zoom=1.25
## Optional: char=<preset id> to play as that colonist, walk=<left|right|up|down>,
## mine=<left|right|up|down> to swing at the nearest deposit from that side,
## at=shore to stand on the beach nearest the crash site.

var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	if args.has("char"):  # preset id, e.g. char=juno
		GameSession.set_character(1, args.char)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = int(args.get("seed", "42"))
	add_child(main)
	await get_tree().process_frame
	var cam: Camera2D = main.get_node("Objects/Player1").get_child(-1)
	var z := float(args.get("zoom", "1.25"))
	cam.zoom = Vector2(z, z)
	cam.position_smoothing_enabled = false
	GameClock.elapsed = float(args.get("elapsed", "0"))
	if args.get("at", "") == "shore":
		_stand_on_shore(main)
	if args.get("demo", "0") == "1":
		_demo_base(main)
	elif args.has("mine"):  # mine=right|left|up|down: stand next to the nearest deposit and mine it
		_stand_by_deposit(main, args.mine)
		Input.action_press("p1_use")
	elif args.has("walk"):  # walk=right, walk=down ... holds that direction
		Input.action_press("p1_" + args.walk)
	else:
		Input.action_press("p1_use")
	for i in int(args.get("frames", "90")):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/shot.png"))
	get_tree().quit()


## Places a small working base next to the nearest iron deposit, for screenshots.
func _demo_base(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	var iron := Vector2i(-1, -1)
	var best := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and c.distance_to(spawn) < best:
			best = c.distance_to(spawn)
			iron = c
	world.place_building("drill", iron)
	var placed := 0
	for id in ["drone_hub", "smelter", "crate", "solar", "solar", "battery", "oxygen_gen"]:
		for r in range(1, 6):
			var done := false
			for dx in range(-r, r + 1):
				var c := iron + Vector2i(dx, r)
				if world.placement_error(id, c) == "":
					world.place_building(id, c)
					done = true
					break
			if done:
				break
	var p: Player = main.get_node("Objects/Player1")
	p.global_position = world.center_of(iron + Vector2i(-2, 2))
	p.build_mode = true
	GameClock.set_speed_index(int(args.get("speed", "4")))


func _stand_by_deposit(main: Node, side: String) -> void:
	var dirs := {"right": Vector2i(1, 0), "left": Vector2i(-1, 0), "up": Vector2i(0, -1), "down": Vector2i(0, 1)}
	var d: Vector2i = dirs.get(side, Vector2i(1, 0))
	var world: World = main.world
	var p: Player = main.get_node("Objects/Player1")
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		var stand: Vector2i = c - d
		var dist := Vector2(c).distance_to(Vector2(world.gen.spawn_cell))
		if world.gen.is_walkable(stand) and not world.gen.deposits.has(stand) and dist < best_d:
			best_d = dist
			best = c
	p.global_position = world.center_of(best - d)
	p.facing = Vector2(d)


func _stand_on_shore(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	var best := spawn
	var best_d := 1e9
	for y in WorldGen.SIZE:
		for x in WorldGen.SIZE:
			var c := Vector2i(x, y)
			if world.gen.region_at(c) == WorldGen.Region.SHORE and world.gen.is_walkable(c):
				var d := Vector2(c).distance_to(Vector2(spawn))
				if d < best_d:
					best_d = d
					best = c
	main.get_node("Objects/Player1").global_position = world.center_of(best)
