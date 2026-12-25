extends "res://tests/test_base.gd"
## The bulletin board and its daily tasks (#220).

const DAILY_SEEDS := 20
const DAILY_DAYS := 10  # days checked per seed for locked tasks


func run() -> bool:
	print("Bulletin board")
	_check_daily_picks()
	_check_daily_locks()
	await _check_daily_claims()
	await _check_daily_streak()
	await _check_board_controls()
	await _check_one_screen()
	await _check_reward_marker()
	return true


func _check_daily_picks() -> void:
	var same := true
	var tiers := true
	var variety := {}
	var seen := {"salt": true, "iron_ore": true, "regolith": true}
	var standing: Array[String] = ["crash_pod", "smelter"]
	for seed_value in DAILY_SEEDS:
		var first := DailyTasks.pick(seed_value, 3, seen, standing)
		same = same and first == DailyTasks.pick(seed_value, 3, seen, standing)
		tiers = tiers and first.map(func(t: Dictionary) -> int: return DailyTasks.row(t.id).tier) == [DailyTasks.EASY, DailyTasks.MEDIUM, DailyTasks.STRETCH]
		variety[str(first)] = true
	check(same, "daily tasks: the same day and seed give the same 3 tasks (%d seeds)" % DAILY_SEEDS)
	check(tiers, "daily tasks: each day has 1 easy, 1 medium and 1 stretch task")
	check(variety.size() > 1, "daily tasks: seeds differ (%d different days)" % variety.size())


## Three points of progress: the first morning, a smelter and ores, and a drone hub with every item seen.
func _check_daily_locks() -> void:
	var everything := {}
	for item: String in Items.ITEMS:
		everything[item] = true
	var stages := [
		[{}, ["crash_pod"]],
		[{"regolith": true, "iron_ore": true}, ["crash_pod", "smelter"]],
		[everything, ["crash_pod", "drone_hub"]],
	]
	var unlocked := true
	var offered := {}
	for stage: Array in stages:
		var standing: Array[String] = []
		standing.assign(stage[1])
		for seed_value in DAILY_SEEDS:
			for day in range(1, DAILY_DAYS + 1):
				for t in DailyTasks.pick(seed_value, day, stage[0], standing):
					var c: Dictionary = DailyTasks.row(t.id).check
					offered[t.id] = true
					match c.kind:
						"collect":
							unlocked = unlocked and (c.item in DailyTasks.STARTER_ITEMS or stage[0].has(c.item))
						"make":
							unlocked = unlocked and Recipes.RECIPES[c.item].machine in standing and Recipes.is_unlocked(c.item, stage[0])
						_:
							unlocked = unlocked and DailyTasks.row(t.id).needs in standing
	check(unlocked, "daily tasks: nothing asks for a building or item the colony has not unlocked")
	check(offered.has("smelt_plates") and offered.has("drone_runs"), "daily tasks: unlocking a building adds its tasks")


## Mines and makes whatever the open tasks ask for.
func _finish_tasks(world: World) -> void:
	for t in world.daily.tasks.duplicate():
		var c: Dictionary = DailyTasks.row(t.id).check
		for i in int(t.count):
			match c.kind:
				"collect":
					world.deposit_mined.emit(Vector2i.ZERO, c.item)
				"make":
					world.item_made.emit(c.item, 1)
				_:
					world.goal_event.emit(c.name, 1)


func _pod_total(world: World) -> int:
	var total := 0
	for item: String in Items.ITEMS:
		total += world.find_building("crash_pod").storage.count(item)
	return total


func _check_daily_claims() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	world.daily.update()
	var board := world.find_building(DailyTasks.BOARD_ID)
	var pod := world.find_building("crash_pod")
	check(board != null and board.size == Vector2i(2, 1) and board.cell.distance_to(pod.cell) <= 4.0, "daily tasks: a 1x2 board stands near the pod")
	world.get_tree().get_first_node_in_group("players").demolish_at(board.cell)
	check(world.find_building(DailyTasks.BOARD_ID) == board, "daily tasks: the board cannot be removed")
	check(world.daily.tasks.size() == 3 and world.daily.claim(0) == "", "daily tasks: an unfinished task cannot be claimed")
	_finish_tasks(world)
	var before := _pod_total(world)
	var reward: Dictionary = DailyTasks.row(world.daily.tasks[0].id).reward
	check(world.daily.claim(0).begins_with("Thank you") and _pod_total(world) == before + int(reward.values()[0]), "daily tasks: claiming pays the reward with a thank-you")
	check(world.daily.claim(0) == "" and _pod_total(world) == before + int(reward.values()[0]), "daily tasks: a reward is claimed only once")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	world.daily.update()
	check(world.daily.tasks.size() == 3 and world.daily.tasks[0].claimed and world.daily.claim(0) == "" and world.daily.streak == 1, "daily tasks: claims and streak are saved")
	saved.erase("daily")
	saved.buildings = saved.buildings.filter(func(b: Dictionary) -> bool: return b.id != DailyTasks.BOARD_ID)
	world.restore(saved)
	world.daily.update()
	check(world.daily.tasks.size() == 3 and world.daily.streak == 0 and world.find_building(DailyTasks.BOARD_ID) != null, "daily tasks: an old save loads with a board and today's tasks")
	_set_day_hour(2, 8.0)
	world.daily.update()
	check(world.daily.tasks.size() == 6, "daily tasks: unclaimed tasks stay for a second day")
	_set_day_hour(3, 8.0)
	world.daily.update()
	check(world.daily.tasks.size() == 6 and world.daily.tasks.all(func(t: Dictionary) -> bool: return t.day >= 2), "daily tasks: after 2 days they are gone")
	main.queue_free()
	await get_tree().process_frame


## Finishes and claims the first task of `day`, and returns the thank-you.
func _claim_on_day(world: World, day: int) -> String:
	_set_day_hour(day, 8.0)
	world.daily.update()
	_finish_tasks(world)
	for i in world.daily.tasks.size():
		if DailyTasks.is_claimable(world.daily.tasks[i]):
			return world.daily.claim(i)
	return ""


func _check_daily_streak() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	_claim_on_day(world, 1)
	_claim_on_day(world, 2)
	check(world.daily.streak == 2, "daily tasks: claiming two days running makes a streak of 2")
	_set_day_hour(4, 8.0)  # day 3 was missed
	check(world.daily.current_streak() == 0, "daily tasks: a missed day resets the streak")
	var crystals := world.find_building("crash_pod").storage.count("crystal")
	check(not "streak" in _claim_on_day(world, 4) and world.daily.streak == 1, "daily tasks: after a missed day the streak starts at 1")
	check(world.find_building("crash_pod").storage.count("crystal") >= crystals, "daily tasks: a missed day loses nothing")
	check(not "streak" in _claim_on_day(world, 5), "daily tasks: no bonus on the second day")
	check("3 day streak" in _claim_on_day(world, 6), "daily tasks: the third day in a row gives the bonus item")
	main.queue_free()
	await get_tree().process_frame


func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await get_tree().physics_frame
	Input.action_release(action)
	for i in 3:
		await get_tree().physics_frame


func _check_board_controls() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.daily.update()
	_finish_tasks(world)
	var board := world.find_building(DailyTasks.BOARD_ID)
	p.global_position = world.center_of(board.cell + Vector2i.DOWN)
	p.facing = Vector2.UP
	GameClock.set_speed_index(1)
	await _tap("p1_use")
	var log_panel: ColonyLog = main.hud.colony_log
	check(p.board_open and log_panel.visible and log_panel.claim_buttons.size() == 3, "daily tasks: using the board lists the tasks")
	check(world.daily.tasks.all(func(t: Dictionary) -> bool: return not t.claimed), "daily tasks: the opening press claims nothing")
	await _tap("p1_down")
	await _tap("p1_use")
	check(world.daily.tasks[1].claimed and not world.daily.tasks[0].claimed, "daily tasks: keyboard picks a task and claims it")
	await get_tree().process_frame
	await get_tree().process_frame
	_click(log_panel.claim_buttons[0].get_global_rect().get_center())
	await get_tree().process_frame
	check(world.daily.tasks[0].claimed, "daily tasks: clicking Claim claims the task")
	await _tap("p1_build")
	await get_tree().process_frame
	check(not p.board_open and not p.log_open and not log_panel.visible and p.build_state == Player.BuildState.NONE, "daily tasks: the board closes from the keyboard")
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


func _check_one_screen() -> void:
	var main := await _fresh_run()
	GameClock.set_speed_index(1)  # players only walk while game time runs
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.daily.update()
	_finish_tasks(world)
	var claimed := func() -> int: return world.daily.tasks.filter(func(t: Dictionary) -> bool: return t.claimed).size()
	var board := world.find_building(DailyTasks.BOARD_ID)
	p.global_position = world.center_of(board.cell + Vector2i.DOWN)
	p.facing = Vector2.UP
	await _press(p, "use")
	var opened: bool = p.board_open and claimed.call() == 0
	var stood := await _walked(p, Vector2.DOWN) == 0.0
	await _press(p, "use")
	var claims: bool = claimed.call() == 1
	await _press(p, "cancel")
	var closed := not p.board_open and not p.log_open
	var walks_again := await _walked(p, Vector2.DOWN) > 0.0
	check(opened and stood and claims and closed and walks_again,
		"daily tasks: one cancel press closes the board, a held direction moves nobody while it is open, and the opening press claims no task but the next one does (%s)"
		% [[opened, stood, claims, closed, walks_again]])

	var reads := {}  # what is shown -> [log_open, board_open]
	p.log_open = true
	reads["log"] = [p.log_open, p.board_open]
	LogScreen.open_board(p)
	reads["board"] = [p.log_open, p.board_open]
	p.log_open = false
	reads["neither"] = [p.log_open, p.board_open]
	check(reads == {"log": [true, false], "board": [true, true], "neither": [false, false]},
		"daily tasks: log_open and board_open tell the log, the board and neither apart (%s)" % reads)

	var source: String = (load("res://scripts/player/player.gd") as GDScript).source_code
	var named: Array[String] = []
	for function: String in ["_physics_process", "_process_in_place"]:
		var from := source.find("\nfunc %s(" % function)
		var body := source.substr(from, source.find("\nfunc ", from + 1) - from)
		if from < 0 or body.containsn("board") or body.contains("log_open") or body.contains("LogScreen"):
			named.append(function)
	check(named.is_empty(), "daily tasks: no branch of the player's frame loop names the board or the open log %s" % [named])
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


## The rewards that float above the board (#968).
func _check_reward_marker() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var cam: CameraRig = main.camera
	world.daily.update()
	var board := world.find_building(DailyTasks.BOARD_ID) as BulletinBoard
	var marker := board.get_node("RewardMarker") as RewardMarker
	var task := func(id: String, done: bool) -> Dictionary:
		return {"day": 1, "id": id, "count": 3, "progress": 3 if done else 0, "claimed": false}
	world.daily.tasks.assign([task.call("bring_regolith", true), task.call("bring_regolith", true), task.call("mine_iron", false)])
	await _frames(2)
	var over := cam.unproject_position(Space.to_3d(board.global_position, world.terrain_view.height_at_px(board.global_position)))
	check(marker.card.visible and _marker_row(marker) == [["iron_ore", "6"]] and marker.card.get_global_rect().end.y < over.y,
		"reward marker: two claimable rewards of 3 iron ore float above the board as one icon with 6, and the unfinished task is left out (%s)" % [_marker_row(marker)])

	var rows := []
	for kinds: int in [4, 5, 6]:
		var waiting := {}
		for item: String in ["iron_ore", "regolith", "iron_plate", "glass", "crystal", "wood"].slice(0, kinds):
			waiting[item] = 1
		marker.items = func() -> Dictionary: return waiting
		await _frames(2)
		rows.append(_marker_row(marker).map(func(slot: Array) -> String: return slot[0]))
	check(rows == [["iron_ore", "regolith", "iron_plate", "glass"], ["iron_ore", "regolith", "iron_plate", "+2"],
		["iron_ore", "regolith", "iron_plate", "+3"]], "reward marker: one row, 4 kinds show 4 icons, 5 and 6 kinds show 3 and +N %s" % [rows])
	marker.items = board.claimable_rewards

	var sizes := []
	var inside := true
	for zoom: float in [CameraRig.ZOOM_MIN, CameraRig.ZOOM_MAX]:
		cam.base_zoom = zoom
		cam.snap_to_target()
		await _frames(3)
		sizes.append(marker.card.size)
		inside = inside and marker.card.visible and get_viewport().get_visible_rect().encloses(marker.card.get_global_rect())
	var p: Player = main.get_node("Logic/Objects/Player1")
	var home := p.global_position
	p.global_position = home + Vector2(60, 0) * World.TILE
	cam.snap_to_target()
	await _frames(3)
	var away := marker.card.visible
	p.global_position = home
	cam.snap_to_target()
	await _frames(3)
	var back := marker.card.visible
	world.daily.claim(0)
	world.daily.claim(1)
	await _frames(2)
	check(inside and sizes[0] == sizes[1] and not away and back and not marker.card.visible,
		"reward marker: same size and on screen at both zoom limits, hidden with the board off screen and once all is claimed (%s)"
		% [[inside, sizes, away, back, marker.card.visible]])
	main.queue_free()
	await get_tree().process_frame


## The marker's row as [item id, count] per slot; the overflow slot is just its text.
func _marker_row(marker: RewardMarker) -> Array:
	var out := []
	for slot in marker.row.get_children():
		if slot is Label:
			out.append([(slot as Label).text])
			continue
		var picture := (slot.get_child(0) as TextureRect).texture
		var item: Array = Items.ITEMS.keys().filter(func(id: String) -> bool: return StatusLamps.item_icon(id) == picture)
		out.append([item[0], (slot.get_child(1) as Label).text])
	return out


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## One frame with `key` pressed for `p`, as the keyboard gives it.
func _press(p: Player, key: String) -> void:
	var frame := PlayerInput.new()
	frame.pressed.append(key)
	frame.held.append(key)
	p.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame


## How far a frame with `direction` held moves `p`.
func _walked(p: Player, direction: Vector2) -> float:
	var from := p.global_position
	var frame := PlayerInput.new()
	frame.direction = direction
	p.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return from.distance_to(p.global_position)


## Sets the clock to `hour` o'clock on day `day` (paused: tests step it by hand).
func _set_day_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()
