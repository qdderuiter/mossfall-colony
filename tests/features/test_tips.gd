extends "res://tests/test_base.gd"
## Tips: the catalog, the random pause tip, the Tips page and its replay (#253).

const TIP_COUNT := 30
const LENGTH_LIMIT := 120
const PICKS := 200  # enough random picks to meet a locked tip if one could be picked


func run() -> bool:
	await _test_tips()
	return true


func _test_tips() -> void:
	print("Tips")
	var ids := {}
	for tip in Tips.TIPS:
		ids[tip.id] = true
	check(Tips.TIPS.size() == TIP_COUNT and ids.size() == TIP_COUNT and Tips.TIPS.all(
			func(tip: Dictionary) -> bool: return tip.text.length() < LENGTH_LIMIT and Tips.text_of(tip).length() < LENGTH_LIMIT),
		"30 tips are defined and each text is under 120 characters")

	var seen := {"iron_ore": true}
	var locked_picked := false
	for i in PICKS:
		var needs: String = Tips.random(seen).needs
		locked_picked = locked_picked or not (needs == "" or seen.has(needs))
	check(not locked_picked and Tips.unlocked(seen).size() < TIP_COUNT, "the random tip never picks a locked one")

	var main := await _fresh_run()
	var pm: PauseMenu = main.pause_menu
	var world: World = main.world
	GameClock.set_speed_index(1)
	pm.open()
	var uneven: Array[String] = []
	for tip in Tips.TIPS:
		pm._tip = tip
		pm._show_main()
		await get_tree().process_frame
		await get_tree().process_frame
		var card := pm._tip_card.get_global_rect()
		if absf(card.position.x - pm.panel.get_global_rect().position.x) > 1.0 or absf(card.end.x - pm._card.get_global_rect().end.x) > 1.0:
			uneven.append(tip.id)
	check(uneven.is_empty(), "the pause menu's tip card lines up with the two panels above it, whatever the tip (uneven=%s)" % [uneven])
	pm._show_tips()
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := get_viewport().get_visible_rect()  # 1600x900, which a 1280x720 window shows scaled
	var scroll := pm.panel.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var replays := scroll.find_children("*", "Button", true, false)
	check(screen.encloses(pm.panel.get_global_rect()) and replays.size() == Tips.unlocked(world.seen_items).size(),
		"the Tips page fits a 1280x720 window and lists every unlocked tip")

	var before := var_to_str([world.seen_items, GameSettings.buildings_placed, main.get_node("Logic/Objects/Player1").inventory.slots,
		GameClock.minutes_of_day()])
	(replays[0] as Button).pressed.emit()
	var shown: String = main.hud.message_toast()
	var after := var_to_str([world.seen_items, GameSettings.buildings_placed, main.get_node("Logic/Objects/Player1").inventory.slots,
		GameClock.minutes_of_day()])
	check(shown == Tips.text_of(Tips.TIPS[0]) and before == after and not pm.is_open and GameClock.speed_index == 1,
		"replay shows the tip as a toast and changes nothing else")

	var elsewhere := ["res://scripts/ui/pause_menu.gd", "res://scripts/ui/tip_views.gd", "res://scripts/ui/menu/transition.gd"]
	check(elsewhere.all(func(path: String) -> bool:
			var source := FileAccess.get_file_as_string(path)
			return Tips.TIPS.all(func(tip: Dictionary) -> bool: return not tip.text in source) and not "\"%s\"" % Tips.OPEN_BUTTON in source),
		"the tips' strings live in tips.gd only")
	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)
