extends "res://tests/test_base.gd"
## The recipe book, world map, trade ship and naming dialogs share one panel style (#1114).


func run() -> bool:
	var main := await _fresh_run()
	var hud: Node = main.hud
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	_open_all(hud, world, player)
	await get_tree().process_frame
	await get_tree().process_frame
	_test_dialog_glass(hud)
	_test_dialog_colours(hud)
	await _test_dialog_fit(hud, player)
	main.queue_free()
	await get_tree().process_frame
	return true


func _open_all(hud: Node, world: World, player: Player) -> void:
	hud.recipe_book.open({"iron_ore": true})
	hud.world_map.open(world, player)
	for i in WorldMap.MAX_PINS:  # the fullest the sidebar gets
		hud.world_map.add_pin(Vector2i(i, i), "Pin %d" % i)
	hud.trade_dialog._rebuild(player, world.trade.offers())
	hud.trade_dialog.visible = true
	var post: Building = world.place_building("sign_post", _spot_near(world, "sign_post", world.cell_of(player.global_position)))
	hud.name_dialog.open(player, post)


func _dialogs(hud: Node) -> Array[Control]:
	return [hud.recipe_book, hud.world_map, hud.trade_dialog, hud.name_dialog]


func _test_dialog_glass(hud: Node) -> void:
	var wrong: Array[String] = []
	for dialog in _dialogs(hud):
		var glass: Control = dialog if dialog is GlassPanel else dialog.get_node_or_null("Glass")
		if not (glass is GlassPanel and glass.size.is_equal_approx(dialog.size) and not glass.get_theme_stylebox("panel") is StyleBoxFlat):
			wrong.append(str(dialog.name))
	check(wrong.is_empty(), "GlassPanel draws the outer panel of all four dialogs, with no StyleBoxFlat (%s)" % [wrong])


func _test_dialog_colours(hud: Node) -> void:
	var wrong: Array[String] = []
	var titles := {"Recipe book": false, "World map": false, "Trade ship": false, "Name this sign post": false}
	for dialog in _dialogs(hud):
		for label: Label in dialog.find_children("*", "Label", true, false):
			var colour := label.get_theme_color("font_color")
			if titles.has(label.text):
				titles[label.text] = colour.is_equal_approx(MenuTheme.SUN)
			elif not [MenuTheme.TEXT, MenuTheme.DIM, MenuTheme.TEAL, MenuTheme.GOLD, WorldMap.WARN_COLOR].has(colour):
				wrong.append("%s: %s %s" % [dialog.name, label.text, colour])
	for script: String in ["res://scripts/ui/recipe_book.gd", "res://scripts/ui/world_map.gd"]:
		var code := FileAccess.get_file_as_string(script)
		for constant: String in ["BG_COLOR", "BORDER_COLOR", "TEXT_COLOR", "MUTED_COLOR"]:
			if code.contains("const %s " % constant):
				wrong.append("%s keeps %s" % [script.get_file(), constant])
	check(wrong.is_empty() and titles.values().all(func(ok: bool) -> bool: return ok),
		"titles are SUN, text is TEXT or DIM, and the local colour constants are gone (%s %s)" % [titles, wrong])


## The canvas is 1600x900 at 1280x720 too (`canvas_items` stretch), so one layout answers for both.
func _test_dialog_fit(hud: Node, player: Player) -> void:
	var screen: Rect2 = get_viewport().get_visible_rect()
	var out: Array[String] = []
	for dialog in _dialogs(hud):
		var smallest := Vector2(1600, 900)  # the canvas of the project's window
		if not screen.encloses(dialog.get_global_rect()) or dialog.size.x > smallest.x or dialog.size.y > smallest.y:
			out.append("%s %s" % [dialog.name, dialog.get_global_rect()])
		for part: Control in dialog.find_children("*", "Button", true, false) + dialog.find_children("*", "Label", true, false):
			if part.is_visible_in_tree() and not part.get_parent() is Button and not _in_a_scroll(part) and not dialog.get_global_rect().encloses(part.get_global_rect()):
				out.append("%s: %s" % [dialog.name, part.get("text")])
	for row: Button in hud.recipe_book._list_box.find_children("*", "Button", true, false):
		var square: ColorRect = row.find_children("*", "ColorRect", false, false)[0]
		if row.get_theme_stylebox("normal").get_margin(SIDE_LEFT) < square.position.x + square.size.x:
			out.append("the square covers the name %s" % row.text)
			break
	var sidebar: PanelContainer = hud.world_map.get_node("PinSidebar")
	if sidebar.get_combined_minimum_size().y > WorldMap.SIDEBAR_SIZE.y:
		out.append("the sidebar needs %s with every pin" % sidebar.get_combined_minimum_size().y)
	check(out.is_empty(), "at 1600x900 and 1280x720 all four dialogs and what they show fit on screen (%s)" % [out])
	var still_open: Array[String] = []
	hud.recipe_book._close_btn.pressed.emit()
	hud.world_map._close_btn.pressed.emit()
	for button: Button in hud.name_dialog.find_children("*", "Button", true, false):
		if button.text == "Cancel":
			button.pressed.emit()
	TradeScreen.open(player)
	await get_tree().process_frame
	await get_tree().process_frame
	hud.trade_dialog.close_button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	for dialog in _dialogs(hud):
		if dialog.visible:
			still_open.append(str(dialog.name))
	check(still_open.is_empty() and not player.trade_open, "each dialog's Close or Cancel button closes it (%s)" % [still_open])


func _in_a_scroll(part: Control) -> bool:
	var node := part.get_parent()
	while node != null:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false
