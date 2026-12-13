class_name PlaytestSim
extends Node
## Scripted first-ten-minutes playthrough on seed 42, played like a new player through the real
## Player and World paths (Space to mine, to use machines and to place; the build menu's own card list).
## It prints the game second of each milestone and of every colony log goal, and when each build menu
## card shows up and becomes affordable. Walking is simulated: the colonist waits the walking time
## (distance / SPEED) and is then put next to the target.
##   godot --headless --path . res://tests/playtest_sim.tscn --fixed-fps 60
## Exits 0 when every milestone lands inside its budget (the same checks run in the main test runner).

const SEED := 42
const WALK_DETOUR := 1.3  # real paths bend around water and deposits
const LATE_CARDS: Array[String] = ["silo"]  # mid game cards the scripted player never saves for
const PLATES_WANTED := 8  # plates the bot takes out of a crate at a time
const NEAR_CELLS := 15  # the report counts deposits this close to the crash pod
const SAMPLE_EVERY := 1.0  # game seconds between menu snapshots
const FULL_RUN := 600.0  # the first ten game minutes
const MILESTONE_MAX := {  # game seconds: the budget of each milestone for a player who knows what to do
	"10 regolith": 60.0, "6 iron ore": 120.0, "smelter built": 150.0, "first iron plate": 200.0,
	"drill built": 330.0, "first solar": 420.0, "second solar": 480.0, "drone hub": 560.0,
}
const MENU_AFFORD_MAX := 420.0  # a card the menu lists is affordable within this many game seconds of showing up

@export var autorun := true

var failures := 0
var main: Node
var world: World
var player: Player
var t0 := 0.0
var milestones := {}  # name -> game second
var goal_times := {}  # goal id -> game second
var listed_at := {}  # building id -> game second its card first showed
var affordable_at := {}  # building id -> game second it was first affordable
var run_seconds := FULL_RUN  # a shorter run stops early (the main test runner plays the first two minutes)
var verbose := false
var mined := {}  # item -> hits made by the colonist
var min_power_ratio := 1.0
var _next_sample := 0.0
var _site := Vector2i.ZERO


func _ready() -> void:
	if not autorun:
		return
	await run()
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		printerr("  FAIL ", what)


func now() -> float:
	return GameClock.elapsed - t0


func mark(what: String) -> void:
	if not milestones.has(what):
		milestones[what] = now()
		print("    %5.0f s  %s" % [now(), what])


## Runs the whole playthrough and checks the budgets.
func run(seconds := FULL_RUN) -> void:
	run_seconds = seconds
	print("Playtest: the first ten game minutes (seed %d)" % SEED)
	verbose = OS.get_cmdline_user_args().has("verbose")
	main = load("res://scenes/main.tscn").instantiate()
	main.world_seed = SEED
	add_child(main)
	await get_tree().process_frame
	world = main.world
	player = main.get_node("Logic/Objects/Player1")
	GameClock.set_speed_index(1)
	t0 = GameClock.elapsed
	world.deposit_mined.connect(func(_c: Vector2i, item: String) -> void: mined[item] = mined.get(item, 0) + 1)
	main.goals.goal_done.connect(func(g: Dictionary, _r: Dictionary) -> void: goal_times[g.id] = now())
	_site = _nearest_deposit("iron")
	await _play()
	_report()
	main.queue_free()
	await get_tree().process_frame


func _play() -> void:
	await _gather("regolith", 15)
	if _count("regolith") >= 10:
		mark("10 regolith")
	await _gather("iron_ore", 6)
	mark("6 iron ore")
	var smelter := await _build("smelter", _site)
	if smelter == null:
		return
	mark("smelter built")
	await _gather("iron_ore", 10)  # the smelter ate 5; plates for a drill and a solar panel are next
	await _feed(smelter)
	await _gather("regolith", 24)
	await _collect(smelter, "iron_plate")
	mark("first iron plate")
	while _count("iron_plate") < 4 and now() < run_seconds:
		await _wait(3.0)
		await _collect(smelter, "iron_plate")
	var drill := await _build("drill", _nearest_deposit("iron"))
	if drill != null:
		mark("drill built")
	await _feed(smelter)
	await _wait(12.0)
	await _collect(smelter, "iron_plate")
	await _gather("regolith", 12)
	for n in ["first solar", "second solar"]:
		while _count("iron_plate") < 6 and now() < run_seconds:
			await _feed(smelter)
			await _gather("iron_ore", 6)
			await _feed(smelter)
			await _wait(20.0)
			await _collect(smelter, "iron_plate")
		if await _build("solar", _site) != null:
			mark(n)
	await _gather("regolith", 12)
	while _count("iron_plate") < 8 and now() < run_seconds:
		await _gather("iron_ore", 8)
		await _feed(smelter)
		await _wait(24.0)
		await _collect(smelter, "iron_plate")
	if await _build("drone_hub", _site) != null:
		mark("drone hub")
	await _gather("regolith", 8)
	if await _build("crate", _site) != null:
		mark("crate")
	while _count("iron_plate") < 4 and now() < run_seconds:
		await _gather("iron_ore", 4)
		await _feed(smelter)
		await _wait(14.0)
		await _collect(smelter, "iron_plate")
	await _gather("crystal", 4)
	if _count("crystal") >= 4:
		mark("4 crystal")
	if await _build("battery", _site) != null:
		mark("battery")
	if now() < run_seconds:
		await _wait(run_seconds - now())


# --- Bot helpers ----------------------------------------------------------------

func _count(item: String) -> int:
	return player.inventory.count(item)


func _wait(seconds: float) -> void:
	var frames := int(seconds * 60.0)
	for i in frames:
		await get_tree().physics_frame
		_observe()


func _observe() -> void:
	min_power_ratio = minf(min_power_ratio, world.power.ratio)
	if now() < _next_sample:
		return
	_next_sample = now() + SAMPLE_EVERY
	for e in player.menu.entries():
		if not listed_at.has(e.id):
			listed_at[e.id] = now()
		if e.affordable and not affordable_at.has(e.id):
			affordable_at[e.id] = now()


## Waits for the walk from where the colonist is to `cell`, then puts the colonist beside it.
func _walk_near(cell: Vector2i, stand: Vector2i) -> void:
	var dist := Vector2(world.cell_of(player.global_position) - cell).length()
	await _wait(dist * World.TILE / Player.SPEED * WALK_DETOUR)
	player.global_position = world.center_of(stand)


func _nearest_deposit(type: String, from := Vector2i(-1, -1), skipped := {}) -> Vector2i:
	var origin := world.cell_of(player.global_position) if from == Vector2i(-1, -1) else from
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		if skipped.has(c) or world.building_at(c) != null:
			continue
		if world.gen.deposits[c].type != type and Items.DEPOSITS[world.gen.deposits[c].type].item != type:
			continue
		if _stand_for(c) == Vector2i(-1, -1):
			continue
		var d := origin.distance_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


## A free walkable cell next to `cell` (the one nearest the colonist), or (-1, -1).
func _stand_for(cell: Vector2i) -> Vector2i:
	var here := world.cell_of(player.global_position)
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var s: Vector2i = cell + dir
		if world.gen.is_walkable(s) and world.building_at(s) == null and here.distance_to(s) < best_d:
			best_d = here.distance_to(s)
			best = s
	return best


func _face(from: Vector2i, to: Vector2i) -> void:
	player.facing = Vector2(to - from)
	await get_tree().physics_frame


func _press_use(frames := 2) -> void:
	Input.action_press("p1_use")
	for i in frames:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	await get_tree().physics_frame


## Mines the nearest deposit of the item until the colonist holds `amount`.
func _gather(item: String, amount: int) -> void:
	var skipped := {}
	while _count(item) < amount and now() < run_seconds:
		var cell := _nearest_deposit(item, Vector2i(-1, -1), skipped)
		if cell == Vector2i(-1, -1):
			print("    no reachable %s deposit left" % item)
			return
		var hit_time: float = Items.DEPOSITS[world.deposit_at(cell).type].hit_time
		var stand := _stand_for(cell)
		if verbose:
			print("      %5.0f s  walking to %s at %s (%.0f cells)" % [now(), item, cell, Vector2(world.cell_of(player.global_position) - cell).length()])
		await _walk_near(cell, stand)
		await _face(stand, cell)
		var stalled_limit := ceili((hit_time + 1.0) * Engine.physics_ticks_per_second)
		var last_hit := int(mined.get(item, 0))
		var stalled := 0
		Input.action_press("p1_use")
		while not world.deposit_at(cell).is_empty() and _count(item) < amount and now() < run_seconds and stalled < stalled_limit:
			await get_tree().physics_frame
			_observe()
			var current_hits := int(mined.get(item, 0))
			stalled = stalled + 1 if current_hits == last_hit else 0
			last_hit = current_hits
		if stalled >= stalled_limit:
			# Try another deposit if this stance never lands a hit.
			skipped[cell] = true
			if verbose:
				print("    skipping %s at %s after a stalled mining attempt" % [item, cell])
		Input.action_release("p1_use")
		await _wait(0.6)  # the last pickup flies to the colonist


## Builds `id` on the free cell nearest `near` (the deposit itself for a drill) through the build menu and Space.
func _build(id: String, near: Vector2i) -> Building:
	if not Buildings.can_afford(id, player.inventory):
		print("    cannot afford %s yet: %s" % [id, Buildings.missing_text(id, player.inventory)])
		return null
	var cell := near if Buildings.place_rule(id) == "deposit" else _free_cell(id, near)
	if cell == Vector2i(-1, -1):
		return null
	var stand := _stand_for(cell)
	if stand == Vector2i(-1, -1):
		return null
	await _walk_near(cell, stand)
	await _face(stand, cell)
	player.open_menu()
	await get_tree().physics_frame
	if not id in player.menu.card_ids():
		print("    the build menu does not list %s" % id)
		player.close_build()
		return null
	player.start_placing(id)
	await get_tree().physics_frame
	# A synthetic Space edge can be missed when the render and physics frames split.
	# Retry the same valid ghost only until the expected tile becomes occupied.
	for attempt in range(3):
		if player.ghost_anchor() != cell or player.ghost_error() != "":
			print("    cannot place %s at %s: ghost at %s (%s)" % [id, cell, player.ghost_anchor(), player.ghost_error()])
			break
		await _press_use()
		if world.building_at(cell) != null:
			break
	player.close_build()
	return world.building_at(cell)


func _free_cell(id: String, near: Vector2i) -> Vector2i:
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if (absi(dx) == r or absi(dy) == r) and world.placement_error(id, c) == "" and _stand_for(c) != Vector2i(-1, -1):
					return c
	return Vector2i(-1, -1)


## Loads what the colonist carries into the machine (Space on it).
func _feed(machine: Building) -> void:
	await _use_machine(machine)


## Takes finished goods from the machine and, once drones run, from the crate and the crash pod (empty hands take it all out).
func _collect(machine: Building, item: String) -> void:
	await _use_machine(machine)
	for b: Building in world.buildings.values():
		if b.is_storage() and b.storage.count(item) > 0 and _count(item) < PLATES_WANTED:
			var stand := _stand_for(b.cell)
			await _walk_near(b.cell, stand)
			b.storage.transfer_to(player.inventory, item, PLATES_WANTED)  # Space with full hands would store them instead


func _use_machine(machine: Building) -> void:
	var cell: Vector2i = machine.cell
	var stand := _stand_for(cell)
	await _walk_near(cell, stand)
	await _face(stand, cell)
	await _press_use()
	if player.panel_machine != null:
		player.close_panel()


# --- Report ---------------------------------------------------------------------

func _report() -> void:
	var near := {}
	var count := {}
	var ring := {}
	for c in world.gen.deposits:
		var t: String = world.gen.deposits[c].type
		var d := Vector2(c).distance_to(Vector2(world.gen.spawn_cell))
		near[t] = minf(near.get(t, 1e9), d)
		if d < NEAR_CELLS:
			count[t] = count.get(t, 0) + 1
		for r in [25, 40]:
			if d < r and t in ["rock", "iron"]:
				ring["%s<%d" % [t, r]] = ring.get("%s<%d" % [t, r], 0) + 1
	print("  nearest deposit of each type (cells from the crash pod): ", near)
	print("  rocks and iron by radius: ", ring)
	print("  deposits within %d cells: %s" % [NEAR_CELLS, count])
	print("  Milestones (game seconds): ", milestones)
	print("  Goals done: ", goal_times)
	print("  Items mined by hand: ", mined)
	print("  Menu: card listed / first affordable (s)")
	for id: String in listed_at:
		print("    %-15s %5.0f / %s" % [id, listed_at[id], ("%5.0f" % affordable_at[id]) if affordable_at.has(id) else "never"])
	print("  lowest power ratio %.2f, power %s" % [min_power_ratio, world.power.summary()])
	for m: String in MILESTONE_MAX:
		if MILESTONE_MAX[m] > run_seconds:
			continue
		check(milestones.has(m) and milestones[m] <= MILESTONE_MAX[m], "playtest: %s within %.0f game s (%s)" % [m, MILESTONE_MAX[m], "%.0f" % milestones[m] if milestones.has(m) else "not reached"])
	for id: String in listed_at if run_seconds >= FULL_RUN else []:
		if id in LATE_CARDS:
			continue
		var wait: float = affordable_at.get(id, run_seconds) - listed_at[id]
		check(wait <= MENU_AFFORD_MAX, "playtest: the %s card is affordable within %.0f s of showing up (%.0f)" % [id, MENU_AFFORD_MAX, wait])
