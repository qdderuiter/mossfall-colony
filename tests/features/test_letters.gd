extends "res://tests/test_base.gd"
## Letters from orbit: mailbox, daily postcards, gift claim once, mail flag, and journal tab (#247).


func run() -> bool:
	print("Letters from orbit")
	_check_catalog()
	await _check_delivery_and_save()
	await _check_gift_once()
	await _check_mail_flag()
	await _check_mail_marker()
	await _check_log_and_dialog()
	await _check_one_screen()
	return true


func _check_catalog() -> void:
	check(Letters.LETTERS.size() >= 18 and Letters.LETTERS.size() <= 24,
		"letters: catalog holds about 20 postcards (%d)" % Letters.LETTERS.size())
	var seen_ids := {}
	var prev_day := 0
	var ordered := true
	var valid_gifts := true
	var non_empty_text := true
	for item: Dictionary in Letters.LETTERS:
		var id := str(item.get("id", ""))
		if id.is_empty() or seen_ids.has(id):
			seen_ids[id] = false
		else:
			seen_ids[id] = true
		var day := int(item.get("day", 0))
		if day < prev_day or day < 1:
			ordered = false
		prev_day = day
		if str(item.get("text", "")).strip_edges().is_empty() or str(item.get("sender", "")).strip_edges().is_empty():
			non_empty_text = false
		var gift: Dictionary = item.get("gift", {})
		for gift_item: String in gift:
			if not Items.ITEMS.has(gift_item) or int(gift[gift_item]) <= 0:
				valid_gifts = false
	var unique_ids := seen_ids.size() == Letters.LETTERS.size() and not seen_ids.values().has(false)
	check(unique_ids and ordered and non_empty_text and valid_gifts,
		"letters: catalog entries are deterministic, unique, non-empty, and use valid gift items")


func _pod_total(world: World) -> int:
	var pod := world.find_building("crash_pod")
	var total := 0
	if pod == null:
		return 0
	for item: String in Items.ITEMS:
		total += pod.storage.count(item)
	return total


func _set_day(day: int, hour := 8.0) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


func _check_delivery_and_save() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	_set_day(1)
	world.letters.update()
	var box := world.find_building(Letters.MAILBOX_ID)
	var pod := world.find_building("crash_pod")
	check(box != null and box.cell.distance_to(pod.cell) <= 6.0, "letters: mailbox stands near the crash pod")
	world.get_tree().get_first_node_in_group("players").demolish_at(box.cell)
	check(world.find_building(Letters.MAILBOX_ID) == box, "letters: mailbox cannot be removed")
	check(world.letters.delivered == ["orbit_01_touchdown"], "letters: day 1 delivers only the day 1 postcard")

	_set_day(3)
	world.letters.update()
	check(world.letters.delivered.size() == 3, "letters: day 3 delivers postcards for days 1, 2, and 3")

	world.letters.mark_read("orbit_01_touchdown")
	world.letters.claim_gift("orbit_01_touchdown")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	world.letters.update()
	check(world.letters.delivered.size() == 3 and world.letters.is_read("orbit_01_touchdown")
		and world.letters.is_gift_claimed("orbit_01_touchdown") and not world.letters.is_read("orbit_02_coffee"),
		"letters: delivered, read, and claimed state are saved and restored")

	# Legacy save without letters key or mailbox building
	saved.erase("letters")
	saved["buildings"] = (saved["buildings"] as Array).filter(func(b: Dictionary) -> bool: return str(b["id"]) != Letters.MAILBOX_ID)
	world.restore(saved)
	world.letters.update()
	check(world.find_building(Letters.MAILBOX_ID) != null and world.letters.delivered.size() == 3,
		"letters: legacy save spawns mailbox and delivers due postcards")
	main.queue_free()
	await get_tree().process_frame


func _check_gift_once() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	_set_day(1)
	world.letters.update()
	var id := "orbit_01_touchdown"
	var gift: Dictionary = Letters.entry(id)["gift"]
	var expected := 0
	for k: String in gift:
		expected += int(gift[k])
	var before := _pod_total(world)
	var first := world.letters.claim_gift(id)
	var after_first := _pod_total(world)
	var second := world.letters.claim_gift(id)
	var after_second := _pod_total(world)
	check(not first.is_empty() and after_first == before + expected and second.is_empty() and after_second == after_first,
		"letters: enclosed gift is given once")
	main.queue_free()
	await get_tree().process_frame


func _check_mail_flag() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	_set_day(1)
	world.letters.update()
	var box := world.find_building(Letters.MAILBOX_ID) as Mailbox
	var model := box.stopgap_model()
	main.add_child(model)
	var flag := model.find_child(Mailbox.FLAG_NODE_NAME, true, false) as Node3D
	check(box.has_mail_flag() and flag != null and flag.visible, "letters: mail flag shows while unread mail waits")

	world.letters.mark_read("orbit_01_touchdown")
	box.sync_flag(model)
	check(not box.has_mail_flag() and not flag.visible, "letters: mail flag hides once all mail is read")

	_set_day(2)
	world.letters.update()
	box.sync_flag(model)
	check(box.has_mail_flag() and flag.visible, "letters: mail flag rises again when a new day delivers mail")

	model.queue_free()
	main.queue_free()
	await get_tree().process_frame


## What floats above the mailbox (#969).
func _check_mail_marker() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	_set_day(21)
	world.letters.update()
	var box := world.find_building(Letters.MAILBOX_ID) as Mailbox
	var marker := box.get_node("RewardMarker") as RewardMarker

	# 3 + 5 iron ore and plates come from separate letters; a read letter keeps its gift, a claimed one drops out.
	world.letters.delivered.assign(["orbit_01_touchdown", "orbit_04_smelter_glow", "orbit_16_cloud_deck"])
	world.letters.mark_read("orbit_04_smelter_glow")
	await _frames(2)
	var summed := _marker_row(marker)
	world.letters.claim_gift("orbit_01_touchdown")
	await _frames(2)
	var left := _marker_row(marker)
	world.letters.delivered.assign(["orbit_01_touchdown", "orbit_02_coffee", "orbit_03_hydroponics",
		"orbit_04_smelter_glow", "orbit_05_window_sketch", "orbit_07_copper_spool"])
	world.letters.claimed.clear()
	await _frames(2)
	var many := _marker_row(marker)
	check(marker.card.visible and summed == [["iron_ore", "4"], ["iron_plate", "7"]] and left == [["iron_plate", "7"]]
		and many == [["iron_ore", "4"], ["regolith", "6"], ["moss_berry_seed", "3"], ["+3"]],
		"mail marker: unclaimed gifts of read and unread letters float as item icons, summed per item, in one row of 4 slots with +N (%s)"
		% [[summed, left, many]])

	world.letters.delivered.assign(["orbit_01_touchdown", "orbit_06_aurora", "orbit_11_old_song"])
	world.letters.read.clear()
	world.letters.claimed = {"orbit_01_touchdown": true}
	await _frames(2)
	var envelope := _marker_row(marker)
	check(marker.card.visible and envelope == [["envelope", ""]],
		"mail marker: unread letters with no unclaimed gift float one envelope icon (%s)" % [envelope])

	var model := box.stopgap_model()
	main.add_child(model)
	var flag := model.find_child(Mailbox.FLAG_NODE_NAME, true, false) as Node3D
	var states := []  # [card visible, flag visible] per step
	var look := func() -> void:
		await _frames(2)
		box.sync_flag(model)
		states.append([marker.card.visible, flag.visible])
	for id: String in world.letters.delivered:
		world.letters.mark_read(id)
	await look.call()
	world.letters.claimed.clear()  # read, with a gift to claim
	await look.call()
	world.letters.claim_gift("orbit_01_touchdown")
	await look.call()
	check(states == [[false, false], [true, false], [false, false]],
		"mail marker: nothing floats with nothing to read or claim, and the red flag still follows unread mail only (%s)" % [states])
	model.queue_free()
	main.queue_free()
	await get_tree().process_frame


## The marker's row as [item id, count] per slot ("" for an icon alone); the overflow slot is just its text.
func _marker_row(marker: RewardMarker) -> Array:
	var out := []
	for slot in marker.row.get_children():
		if slot is Label:
			out.append([(slot as Label).text])
			continue
		var picture := (slot.get_child(0) as TextureRect).texture
		var item: Array = StatusLamps.icon_items().filter(func(id: String) -> bool: return StatusLamps.item_icon(id) == picture)
		out.append([item[0], (slot.get_child(1) as Label).text if slot.get_child_count() > 1 else ""])
	return out


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check_log_and_dialog() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	_set_day(2)
	world.letters.update()
	var log_panel: ColonyLog = main.hud.colony_log
	var dialog: MailboxDialog = main.hud.mailbox_dialog
	p.log_open = true
	log_panel.set_journal_tab("letters")
	for _i in 3:
		await get_tree().process_frame
	check(log_panel.visible and log_panel.journal_tab == "letters" and log_panel.letter_buttons.size() == 2,
		"letters: delivered postcards appear in the colony log Letters tab")

	MailboxScreen.open(p, 0)
	for _i in 3:
		await get_tree().process_frame
	check(p.mailbox_open and dialog.visible and world.letters.is_read("orbit_01_touchdown"),
		"letters: opening a letter shows the paper UI and marks it read")

	p.screen.close()
	for _i in 2:
		await get_tree().process_frame
	check(not p.mailbox_open and not dialog.visible, "letters: closing hides the paper UI")
	main.queue_free()
	await get_tree().process_frame


func _check_one_screen() -> void:
	var main := await _fresh_run()
	GameClock.set_speed_index(1)  # players only walk while game time runs
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	_set_day(1)
	world.letters.update()
	var id: String = world.letters.delivered[0]
	var box := world.find_building(Letters.MAILBOX_ID)
	var sides: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var side := sides[sides.find_custom(func(s: Vector2i) -> bool: return world.colony.is_open(box.cell + s))]
	p.global_position = world.center_of(box.cell + side)
	p.facing = Vector2(-side)

	TradeScreen.open(p)
	var traded := p.trade_open and not p.mailbox_open
	box.interact(p)
	check(traded and p.mailbox_open and not p.trade_open and not p.log_open and not p.board_open and p.panel_building == null,
		"letters: opening the mailbox over the trade offers leaves only the mailbox open")
	p.screen.close()

	var states: Array[bool] = [p.mailbox_open]
	await _press(p, "use")
	states.append(p.mailbox_open)
	var kept := world.letters.has_unclaimed_gift(id)
	var stood := await _walked(p, Vector2(side)) == 0.0
	await _press(p, "use")
	var claimed := world.letters.is_gift_claimed(id)
	await _press(p, "cancel")
	states.append(p.mailbox_open)
	var walks_again := await _walked(p, Vector2(side)) > 0.0
	check(states == ([false, true, false] as Array[bool]) and kept and stood and claimed and walks_again,
		"letters: one cancel press closes the mailbox, a held direction moves nobody while it is open, and the opening press claims no gift but the next one does (%s)"
		% [[states, kept, stood, claimed, walks_again]])

	MailboxScreen.open(p, 0)
	var reading := p.mailbox_open
	LogScreen.open_board(p)
	check(reading and p.board_open and not p.mailbox_open and not p.trade_open,
		"letters: a bulletin board that opens over the mailbox leaves only the board open")
	p.screen.close()

	var source: String = (load("res://scripts/player/player.gd") as GDScript).source_code
	var named: Array[String] = []
	for function: String in ["_physics_process", "_process_in_place"]:
		var from := source.find("\nfunc %s(" % function)
		var body := source.substr(from, source.find("\nfunc ", from + 1) - from)
		if from < 0 or body.containsn("mailbox"):
			named.append(function)
	check(named.is_empty(), "letters: no branch of the player's frame loop names the mailbox %s" % [named])
	main.queue_free()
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
