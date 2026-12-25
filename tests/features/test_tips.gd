extends "res://tests/test_base.gd"
## Tips: the catalog, the random pause tip, the Tips page and its replay (#253).

const TIP_COUNT := 30
const LENGTH_LIMIT := 120
const PICKS := 200  # enough random picks to meet a locked tip if one could be picked


func run() -> bool:
	await _test_tips()
	await _test_all_tips_button()
	return true


func _test_all_tips_button() -> void:
	var main := await _fresh_run()
	var pm: PauseMenu = main.pause_menu
	pm.open()
	await get_tree().process_frame
	await get_tree().process_frame
	var row := pm._tip_card.get_child(0) as HBoxContainer
	var icon := row.get_child(0) as Control
	var text := row.get_child(1) as Label
	var button := row.get_child(2) as NeonButton
	var needed := NeonButton.new(Tips.OPEN_BUTTON)
	needed.fit_width()
	check(button.text == Tips.OPEN_BUTTON and button.size.x <= needed.custom_minimum_size.x,
		"ALL TIPS is no wider than its badge and label need (%s <= %s)" % [button.size.x, needed.custom_minimum_size.x])
	needed.free()

	var card := pm._tip_card.get_global_rect()
	var box := pm._tip_card.get_theme_stylebox("panel")
	var content_end := card.end.x - box.get_margin(SIDE_RIGHT)
	check(absf(button.get_global_rect().end.x - content_end) <= 1.0,
		"ALL TIPS ends at the right end of the tip box's content (%s, %s)" % [button.get_global_rect().end.x, content_end])

	var freed := card.size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT) - icon.size.x - button.size.x \
		- 2.0 * TipViews.ROW_GAP
	check(absf(text.size.x - freed) <= 1.0 and absf(card.position.x - pm.panel.get_global_rect().position.x) <= 1.0
			and absf(card.end.x - pm._card.get_global_rect().end.x) <= 1.0,
		"the tip text takes the freed width (%s of %s) and the box stays as wide as the two columns" % [text.size.x, freed])

	button.mouse_entered.emit()
	var hovered := button.has_focus()
	await get_tree().create_timer(0.4).timeout  # past the focus fade, so the label has slid and the pill is full
	var label_end := button.size.y * 0.5 + MenuTheme.BADGE_RADIUS + NeonButton.LABEL_GAP + NeonButton.LABEL_SLIDE \
		+ MenuTheme.font(3, 0.3).get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, NeonButton.LABEL_SIZE).x
	var covered := button._glow > 0.99 and label_end <= button.size.x  # the pill is drawn across the whole button
	button.pressed.emit()
	check(hovered and covered and pm._page == "tips",
		"hover and focus draw the pill around the whole ALL TIPS label, and clicking opens the Tips page")
	pm.close()
	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)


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
