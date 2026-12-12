extends Node
## Saves a screenshot of the game after a few seconds. Needs a display (not --headless):
##   godot --path . res://tests/screenshot.tscn -- out=/tmp/shot.png seed=42 zoom=1.25
## Optional: char=<preset id> to play as that colonist, walk=<left|right|up|down>,
## mine=<left|right|up|down> to swing at the nearest deposit from that side.
## help=1 opens the H help panel.
## region=<plains|jungle|highlands|shore> to start in the busiest spot of that region.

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
	var cam: CameraRig = main.camera
	cam.base_zoom = float(args.get("zoom", "1.25"))
	GameClock.elapsed = float(args.get("elapsed", "0"))
	if args.has("region"):
		_go_to_region(main, args.region)
	if args.get("vein", "0") == "1":  # vein=1: a vein extractor in the nearest iron vein
		_zone_demo(main, "vein_extractor", "vein", "iron")
	elif args.get("dome", "0") == "1":  # dome=1: a grow dome in the nearest fertile zone
		_zone_demo(main, "grow_dome", "fertile", "")
	elif args.get("demo", "0") == "1":
		_demo_base(main)
	elif args.has("mine"):  # mine=right|left|up|down: stand next to the nearest deposit and mine it
		_stand_by_deposit(main, args.mine)
		Input.action_press("p1_use")
	elif args.has("walk"):  # walk=right, walk=down ... holds that direction
		Input.action_press("p1_" + args.walk)
	else:
		Input.action_press("p1_use")
	if args.get("zones", "0") == "1":  # zones=1 shows the zone overlay and names
		main.world.terrain_view.zone_overlay_user = true
	if args.get("help", "0") == "1":  # help=1 opens the H help panel
		main.hud._help.visible = true
	cam.snap_to_target()
	for i in int(args.get("frames", "90")):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/shot.png"))
	get_tree().quit()


## Places `id` on a free cell of the zone of `type` (and `ore`) nearest the crash site and stands beside it.
func _zone_demo(main: Node, id: String, type: String, ore: String) -> void:
	var world: World = main.world
	for item in ["glass", "aluminium", "water"]:
		world.note_item(item)
	var spawn := world.gen.spawn_cell
	var best := 1e9
	var target := Vector2i(-1, -1)
	for z in world.gen.zones:
		if z.type != type or (ore != "" and z.ore != ore):
			continue
		for dy in range(-8, 9):
			for dx in range(-8, 9):
				var c: Vector2i = z.centre + Vector2i(dx, dy)
				if world.gen.zone_at(c).get("id", -2) == z.id and world.placement_error(id, c) == "" \
						and Vector2(z.centre).distance_to(Vector2(spawn)) < best:
					best = Vector2(z.centre).distance_to(Vector2(spawn))
					target = c
	if target == Vector2i(-1, -1):
		return
	world.place_building(id, target)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(target + Vector2i(-2, 2))
	main.hud._help.visible = false
	world.terrain_view.zone_overlay_user = true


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
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(iron + Vector2i(-2, 2))
	p.build_mode = true
	if args.get("machines", "0") == "1":  # machines=1 adds a running refinery and fabricator; panel=1 opens the recipe panel
		_demo_machines(main, iron)
	GameClock.set_speed_index(int(args.get("speed", "4")))


func _demo_machines(main: Node, iron: Vector2i) -> void:
	var world: World = main.world
	for item in ["glass", "copper_wire", "aluminium", "iron_plate", "sulfur", "water", "gold_ore", "salt", "regolith"]:
		world.note_item(item)
	var machines: Array[Machine] = []
	for id in ["refinery", "fabricator"]:
		for r in range(2, 9):
			var done := false
			for dx in range(-r, r + 1):
				var c := iron + Vector2i(dx, r)
				if world.placement_error(id, c) == "":
					machines.append(world.place_building(id, c) as Machine)
					done = true
					break
			if done:
				break
	machines[0].deliver("sulfur", 10)
	machines[0].deliver("water", 10)
	machines[1].set_recipe("frame")
	machines[1].deliver("iron_plate", 10)
	machines[1].deliver("aluminium", 5)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.build_mode = false
	if args.get("panel", "0") == "1":
		p.open_panel(machines[1])


func _stand_by_deposit(main: Node, side: String) -> void:
	var dirs := {"right": Vector2i(1, 0), "left": Vector2i(-1, 0), "up": Vector2i(0, -1), "down": Vector2i(0, 1)}
	var d: Vector2i = dirs.get(side, Vector2i(1, 0))
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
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


## Moves player 1 to the open cell of a region with the most deposits around it.
func _go_to_region(main: Node, region_name: String) -> void:
	var regions := {"plains": WorldGen.Region.RED_PLAINS, "jungle": WorldGen.Region.JUNGLE,
		"highlands": WorldGen.Region.HIGHLANDS, "shore": WorldGen.Region.SHORE}
	var want: int = regions.get(region_name, WorldGen.Region.RED_PLAINS)
	var world: World = main.world
	var best := world.gen.spawn_cell
	var best_score := -1
	for y in range(8, WorldGen.SIZE - 8, 3):
		for x in range(8, WorldGen.SIZE - 8, 3):
			var c := Vector2i(x, y)
			if world.gen.region_at(c) != want or not world.gen.is_walkable(c):
				continue
			var kinds := {}
			var n := 0
			for dy in range(-5, 6):
				for dx in range(-7, 8):
					var d: Dictionary = world.gen.deposits.get(c + Vector2i(dx, dy), {})
					if not d.is_empty():
						n += 1
						kinds[d.type] = true
			var score := n + kinds.size() * 6
			if score > best_score:
				best_score = score
				best = c
	main.get_node("Logic/Objects/Player1").global_position = world.center_of(best)
