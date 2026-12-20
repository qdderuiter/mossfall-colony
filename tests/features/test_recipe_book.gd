extends "res://tests/test_base.gd"
## Recipe book page with locked silhouettes (#391).


func run() -> bool:
	await _test_recipe_book()
	return true


func _test_recipe_book() -> void:
	print("Recipe book")
	var book := RecipeBook.new()
	add_child(book)
	# Only iron_ore seen -> only iron_plate is unlocked; everything else is locked.
	var seen := {"iron_ore": true}
	book.open(seen)
	await get_tree().process_frame

	check(book.is_open and book.visible, "recipe book opens cleanly")
	check(Recipes.is_unlocked("iron_plate", seen), "iron_plate is unlocked with iron_ore seen")
	check(not Recipes.is_unlocked("circuit", seen), "circuit is locked when copper/gold/glass unseen")
	check(not Recipes.is_unlocked("power_cell", seen), "power_cell is locked when lithium unseen")

	var locked_entry := RecipeBook.entry_data("circuit", seen)
	check(bool(locked_entry.locked) and String(locked_entry.label) == RecipeBook.LOCKED_TEXT,
		"locked entry_data returns silhouette placeholder")
	check((locked_entry.inputs as Dictionary).is_empty() and (locked_entry.raw_needs as Dictionary).is_empty(),
		"locked entry_data exposes no inputs or raw needs")

	var texts := " | ".join(book.visible_texts()).to_lower()
	check(texts.contains("iron plate"), "unlocked iron_plate name shows in the book")
	var leaked: Array[String] = []
	for id: String in Recipes.RECIPES:
		if Recipes.is_unlocked(id, seen):
			continue
		var rname := Recipes.recipe_name(id).to_lower()
		if texts.contains(rname) or texts.contains(id.to_lower()):
			leaked.append(id)
	check(leaked.is_empty(), "no locked recipe names or ids leak into visible text (%s)" % [leaked])

	# Selecting a locked recipe must not reveal its details.
	book.select_recipe("circuit")
	check(book.selected_id == "", "selecting a locked recipe keeps selection cleared")

	# Searching for a locked recipe name must not show any locked silhouette row.
	book.search_query = "circuit"
	book.refresh()
	var after_search := " | ".join(book.visible_texts()).to_lower()
	check(not after_search.contains("circuit") and book._list_box.get_child_count() == 0,
		"searching for a locked recipe never reveals it")

	book.close()
	check(not book.is_open and not book.visible, "recipe book closes cleanly")
	book.queue_free()
	await get_tree().process_frame

	# Live HUD mount: K opens RecipeBook, Esc closes it without opening PauseMenu.
	var main := await _fresh_run()
	var hud: Node = main.hud
	var k_ev := InputEventAction.new()
	k_ev.action = "toggle_recipe_book"
	k_ev.pressed = true
	hud._unhandled_input(k_ev)
	check(hud.recipe_book != null and hud.recipe_book.is_open, "K opens RecipeBook in live HUD")
	var esc_ev := InputEventAction.new()
	esc_ev.action = "p1_cancel"
	esc_ev.pressed = true
	main.pause_menu._unhandled_input(esc_ev)
	hud._unhandled_input(esc_ev)
	check(not hud.recipe_book.is_open and not main.pause_menu.is_open, "Esc closes RecipeBook without opening PauseMenu")
	main.queue_free()
	await get_tree().process_frame
