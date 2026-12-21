extends "res://tests/test_base.gd"
## Pinned recipes checklist on the HUD (#392): cap of 3, persistence in GameSettings,
## combined raw needs & held counts, RecipeBook pin button, and non-overlap at 1600x900.

const TEST_SETTINGS_PATH := "user://test_pinned_recipes_settings.cfg"


func run() -> bool:
	var orig_path := GameSettings.path
	var orig_pins := GameSettings.pinned_recipes.duplicate()
	GameSettings.path = TEST_SETTINGS_PATH
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))

	await _test_persistence_and_cap()
	await _test_raw_needs_and_held_counts()
	await _test_recipe_book_pin_button()
	await _test_hud_non_overlap_1600x900()

	GameSettings.set_pinned_recipes(orig_pins, false)
	GameSettings.path = orig_path
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))
	return true


func _test_persistence_and_cap() -> void:
	print("Pinned recipes: persistence and cap of 3")
	GameSettings.set_pinned_recipes([], false)
	check(GameSettings.toggle_pinned_recipe("iron_plate"), "pin 1st recipe succeeds")
	check(GameSettings.toggle_pinned_recipe("copper_wire"), "pin 2nd recipe succeeds")
	check(GameSettings.toggle_pinned_recipe("glass"), "pin 3rd recipe succeeds")
	check(not GameSettings.toggle_pinned_recipe("gold_bar"), "pin 4th recipe is rejected at cap 3")
	check(GameSettings.pinned_recipes.size() == 3, "exactly 3 recipes are pinned")

	# Clear in memory and reload from isolated settings file to verify persistence.
	GameSettings.pinned_recipes.clear()
	GameSettings.load_and_apply()
	check(GameSettings.pinned_recipes == ["iron_plate", "copper_wire", "glass"],
		"pinned recipes persist in settings (%s)" % [GameSettings.pinned_recipes])

	# Unpin one, pin gold_bar, reload and confirm updated set persists.
	check(GameSettings.toggle_pinned_recipe("copper_wire"), "unpin copper_wire succeeds")
	check(GameSettings.toggle_pinned_recipe("gold_bar"), "pin gold_bar succeeds after freeing a slot")
	GameSettings.pinned_recipes.clear()
	GameSettings.load_and_apply()
	check(GameSettings.pinned_recipes == ["iron_plate", "glass", "gold_bar"],
		"updated pins persist after reload (%s)" % [GameSettings.pinned_recipes])

	# set_pinned_recipes deduplicates and trims to MAX_PINNED_RECIPES.
	GameSettings.set_pinned_recipes(["iron_plate", "iron_plate", "glass", "gold_bar", "circuit"])
	check(GameSettings.pinned_recipes == ["iron_plate", "glass", "gold_bar"],
		"set_pinned_recipes deduplicates and caps at 3 (%s)" % [GameSettings.pinned_recipes])
	await get_tree().process_frame


func _test_raw_needs_and_held_counts() -> void:
	print("Pinned recipes: total raw needs and held counts")
	var totals := PinnedRecipesPanel.total_raw_needs(["iron_plate", "glass", "circuit"])
	var expected := {"iron_ore": 1, "copper_ore": 2, "gold_ore": 2, "regolith": 4, "salt": 2}
	check(totals == expected, "combined raw needs match (%s == %s)" % [totals, expected])

	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory.slots.fill(null)
	p.inventory.add("iron_ore", 1)
	p.inventory.add("regolith", 2)
	var crate_cell: Vector2i = main.world.cell_of(p.global_position) + Vector2i(2, 0)
	var crate: Building = main.world.place_building("crate", crate_cell)
	if crate != null and crate.storage != null:
		crate.storage.add("regolith", 3)
	var rows := PinnedRecipesPanel.checklist_rows(["iron_plate", "glass", "circuit"], p, main.world)
	var by_id := {}
	for row: Dictionary in rows:
		by_id[String(row.id)] = row
	check(int(by_id["iron_ore"].have) == 1 and int(by_id["iron_ore"].need) == 1 and bool(by_id["iron_ore"].met),
		"iron_ore 1/1 is marked met")
	check(int(by_id["regolith"].have) == 5 and int(by_id["regolith"].need) == 4 and bool(by_id["regolith"].met),
		"regolith sums player bag (2) + crate storage (3) = 5/4 met")
	check(int(by_id["copper_ore"].have) == 0 and int(by_id["copper_ore"].need) == 2 and not bool(by_id["copper_ore"].met),
		"copper_ore 0/2 is marked unmet")
	main.queue_free()
	await get_tree().process_frame


func _test_recipe_book_pin_button() -> void:
	print("Pinned recipes: RecipeBook pin button")
	GameSettings.set_pinned_recipes([], false)
	var book := RecipeBook.new()
	add_child(book)
	var seen := {"iron_ore": true, "copper_ore": true, "regolith": true, "salt": true, "gold_ore": true}
	book.open(seen)
	await get_tree().process_frame

	# Locked recipe must never expose a pin button.
	book.select_recipe("power_cell")
	var locked_texts := " | ".join(book.visible_texts()).to_lower()
	check(not locked_texts.contains("pin"), "locked recipe does not show pin controls")

	# Unlocked recipe exposes Pin -> Unpin toggle.
	book.select_recipe("iron_plate")
	var pin_btn := _find_button_with_prefix(book._detail_box, "Pin")
	check(pin_btn != null and not pin_btn.disabled, "unlocked recipe shows enabled Pin button")
	var emitted := [0]
	book.pins_changed.connect(func() -> void: emitted[0] += 1)
	pin_btn.pressed.emit()
	check(GameSettings.is_recipe_pinned("iron_plate") and emitted[0] == 1,
		"pressing Pin pins iron_plate and emits pins_changed")

	var unpin_btn := _find_button_with_prefix(book._detail_box, "Unpin")
	check(unpin_btn != null, "pinned recipe switches button to Unpin")

	# Fill up to 3 pins and verify a 4th unlocked recipe shows disabled Pin (3/3).
	GameSettings.set_pinned_recipes(["iron_plate", "copper_wire", "glass"], false)
	book.select_recipe("gold_bar")
	var capped_btn := _find_button_with_prefix(book._detail_box, "Pin")
	check(capped_btn != null and capped_btn.disabled and capped_btn.text == "Pin (3/3)",
		"4th unlocked recipe disables Pin button at 3/3")

	book.queue_free()
	await get_tree().process_frame


func _test_hud_non_overlap_1600x900() -> void:
	print("Pinned recipes: HUD non-overlap at 1600x900")
	var main := await _fresh_run()
	var vp: Window = get_viewport()
	var orig_size: Vector2i = vp.size
	vp.size = Vector2i(1600, 900)
	var hud: Node = main.hud
	GameSettings.set_pinned_recipes(["iron_plate", "glass", "circuit"], false)
	hud.pinned_panel.refresh()
	if hud.alert_strip != null:
		hud.alert_strip.size = Vector2(AlertStrip.ICON, AlertStrip.ICON * 3 + AlertStrip.GAP * 2)
		hud.alert_strip.visible = true
	await get_tree().process_frame
	await get_tree().process_frame

	var p_rect: Rect2 = hud.pinned_panel.panel_rect()
	check(hud.pinned_panel.visible and p_rect.size.x > 0.0 and p_rect.size.y > 0.0,
		"pinned checklist panel is visible with non-zero size (%s)" % [p_rect])
	check(p_rect.position.x >= 0.0 and p_rect.position.y >= 0.0 and p_rect.end.x <= 1600.0 and p_rect.end.y <= 900.0,
		"pinned checklist fits inside 1600x900 viewport (%s)" % [p_rect])

	# GoalOverlay drawer spans top-centre under TopBar (max width 520 + companion).
	var goal_rect := Rect2(Vector2((1600.0 - GoalOverlay.LINE_MAX_W) * 0.5, GoalOverlay.TOAST_Y), Vector2(GoalOverlay.LINE_MAX_W, 80.0))
	if hud.top_bar != null and hud.top_bar.size.x > 0.0:
		var cluster_w: float = hud.top_bar.size.x + hud.top_bar.companion_width
		goal_rect = Rect2(Vector2(hud.top_bar.position.x + GoalOverlay.DRAWER_INSET, GoalOverlay.TOAST_Y), Vector2(maxf(240.0, cluster_w - GoalOverlay.DRAWER_INSET * 2.0), 80.0))
	check(not p_rect.intersects(goal_rect),
		"pinned checklist (%s) does not overlap goal line (%s)" % [p_rect, goal_rect])

	var alert_rect := Rect2(hud.alert_strip.position, hud.alert_strip.size)
	check(not p_rect.intersects(alert_rect),
		"pinned checklist (%s) does not overlap alert strip (%s)" % [p_rect, alert_rect])

	vp.size = orig_size
	main.queue_free()
	await get_tree().process_frame


func _find_button_with_prefix(node: Node, prefix: String) -> Button:
	for ch in node.get_children():
		if ch is Button and (ch as Button).text.begins_with(prefix):
			return ch as Button
	return null
