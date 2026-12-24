extends "res://tests/test_base.gd"
## The card over an upgradable structure a player faces (#1021).


func run() -> bool:
	var main: Node = await _fresh_run()
	var world: World = main.get_node("Logic/World")
	var at := _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(12, 12))
	_test_habitat_card(main, at)
	_test_every_upgrade(main, at)
	main.queue_free()
	await get_tree().process_frame
	return true


func _face(main: Node, p: Player, cell: Vector2i) -> UpgradeCard:
	p.build_state = Player.BuildState.NONE
	p.target_cell = cell
	main.hud.upgrade_cards.update(main.get_viewport().get_camera_3d(), main.hud.players, main.hud.icons)
	return main.hud.upgrade_cards.card(0)


func _test_habitat_card(main: Node, at: Vector2i) -> void:
	print("Upgrade card")
	var world: World = main.get_node("Logic/World")
	var p: Player = main.get_node("Logic/Objects/Player1")
	var home := world.place_building("habitat", at)
	var key := InputSetup.with_keys("{prev}", p)
	var demolish := InputSetup.with_keys("[{demolish}] Remove", p)

	var card := _face(main, p, home.cell)
	var shown: Array = card.amounts.map(func(l: Label) -> String: return l.text) if card != null else []
	var icons := card.find_children("*", "TextureRect", true, false) if card != null else []
	check(card != null and card.title == "Upgrade to Cottage" and shown == ["0/6", "0/10"]
		and icons.size() == 2 and icons.all(func(t: TextureRect) -> bool: return t.texture != null),
		"facing a habitat shows Upgrade to Cottage with 6 glass and 10 iron plate, each with its icon (%s)" % [shown])
	check(card != null and card.footer == "Not enough materials"
		and card.amounts[0].get_theme_color("font_color") == BuildGhost.COST_MISSING,
		"with too little of a material its amount is red and the footer says so")
	var chip: String = main.hud.prompt_chip(world, home.cell)
	check(not chip.contains("[%s]" % key) and chip.contains(demolish),
		"the prompt under the structure drops its upgrade key and keeps Remove (%s)" % chip)

	p.inventory.add("glass", 6)
	p.inventory.add("iron_plate", 10)
	card = _face(main, p, home.cell)
	check(card != null and card.footer == "%s upgrade" % key
		and card.amounts[1].get_theme_color("font_color") == MenuTheme.ENOUGH,
		"with everything there the amounts are green and the footer offers the key (%s)" % (card.footer if card else ""))

	check(_face(main, p, home.cell + Vector2i(8, 0)) == null and main.hud.upgrade_cards.rects().is_empty(),
		"walking away hides the card")
	p.target_cell = home.cell
	var said := home.prev_interact(p)
	check(home.id == "cottage", "Q still upgrades in one press when everything is there (%s)" % said)
	world.remove_building(home.cell)


func _test_every_upgrade(main: Node, at: Vector2i) -> void:
	var world: World = main.get_node("Logic/World")
	var p: Player = main.get_node("Logic/Objects/Player1")
	var wanted := {"drill": "Upgrade to Drill Mk2", "drill_mk2": "Upgrade to Drill Mk3",
		"drone_hub": "Upgrade to Drone hub Mk2", "drone_hub_mk2": "", "cottage": "Upgrade to Lodge", "lodge": "Bed upgrade"}
	for id: String in wanted:
		var cell := at
		if Buildings.place_rule(id) == "deposit":
			cell = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool: return not Items.is_tree(world.gen.deposits[c].type))[0]
		var b := world.place_building(id, cell)
		var card := _face(main, p, b.cell)
		var title := card.title if card != null else ""
		check(title == wanted[id], "%s: the card says \"%s\" (%s)" % [id, wanted[id], title])
		world.remove_building(b.cell)
