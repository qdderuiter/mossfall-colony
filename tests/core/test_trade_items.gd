extends "res://tests/test_base.gd"
## What only the trade ship sells (#940): prism crystal, orbital chart and recall flare.

const ITEMS: Array[String] = ["prism_crystal", "orbital_chart", "recall_flare"]
const VISITS := 40
const HOURS_PER_DAY := 24.0
const NOON := 12.0


func run() -> bool:
	print("Trade ship items")
	var elapsed_before := GameClock.elapsed
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	_test_only_from_the_ship(world, player, main.hud.trade_dialog)
	_test_prism(world)
	_test_flare(world, player)
	_test_one_item_a_visit(world)
	_test_chart(world, player)
	_test_saved(world, player)
	main.queue_free()
	await get_tree().process_frame
	GameClock.elapsed = elapsed_before
	_clear_test_saves()  # the day jumps autosaved, which the menu tests must not see
	return true


func _offers_on(world: World, day: int) -> Array[Dictionary]:
	GameClock.elapsed = 0.0  # a jump only goes forward
	GameClock.jump_to_hours((day - 1) * HOURS_PER_DAY + NOON)
	return world.trade.offers()


func _test_only_from_the_ship(world: World, player: Player, dialog: TradeDialog) -> void:
	var sources := str([Recipes.RECIPES, Items.DEPOSITS, Items.FISH, Items.CRYSTALS, Letters.LETTERS, Poi.SITES, Trade.TRADE_OFFERS])
	var elsewhere := ITEMS.filter(func(item: String) -> bool: return sources.contains(item))
	check(elsewhere.is_empty(), "no recipe, deposit, drop, letter or site gives a ship-only item %s" % [elsewhere])

	var sold := {}
	var one_each := true
	for visit in range(1, VISITS + 1):
		var special := _offers_on(world, visit * Trade.VISIT_EVERY_DAYS).filter(func(o: Dictionary) -> bool: return o.has("ship_only"))
		one_each = one_each and special.size() == 1
		for offer in special:
			sold[offer["get"].keys()[0]] = true
	check(one_each and sold.size() == ITEMS.size(), "every visit offers exactly one of them, and all three come by %s" % [sold.keys()])

	dialog._rebuild(player, _offers_on(world, Trade.VISIT_EVERY_DAYS))
	var titles := dialog.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == "EXCLUSIVE")
	var above_item: bool = titles.size() == 1 and dialog.rows[-1].get_parent().get_parent() == titles[0].get_parent().get_parent()
	check(above_item, "the trade screen has the subheading Exclusive right above it")


func _test_prism(world: World) -> void:
	var m := world.place_building("smelter", _open_block(world, Vector2i(3, 3), 2)) as Smelter
	var power := m.power_use()
	var bag := Inventory.new(1)
	bag.add(Items.CRYSTAL_PRISM, 1)
	m.slot_crystal(Items.CRYSTAL_PRISM, bag)
	check(is_equal_approx(m.crystal_speed_mult(), 1.25) and is_equal_approx(m.power_use(), power * 0.7) and m.bonus_chance() == 0.0,
		"the prism crystal gives +25% speed and 30% less power")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(m.to_save()))
	m.crystal = ""
	m.from_save(saved)
	check(m.crystal == Items.CRYSTAL_PRISM, "a slotted prism crystal survives save and load")
	world.remove_building(m.cell)


func _test_flare(world: World, player: Player) -> void:
	var pod := world.find_building("crash_pod")
	player.inventory.clear()
	player.inventory.add(Items.RECALL_FLARE, 2)
	player.global_position = world.center_of(world.poi.spots.keys()[0])
	var far := world.cell_of(player.global_position).distance_to(pod.cell)
	player.use_slot(0)
	var near := world.cell_of(player.global_position).distance_to(pod.cell)
	check(far >= Poi.MIN_POD_CELLS and near <= 3.0 and player.inventory.count(Items.RECALL_FLARE) == 1,
		"a recall flare brings you from %.0f cells away back to the pod, and one is used up" % far)

	player.global_position = world.center_of(world.poi.spots.keys()[0])
	var requests := Requests.new()
	requests._perform(player, Requests.Act.EQUIP, [0, Items.RECALL_FLARE])
	requests.free()
	check(world.cell_of(player.global_position).distance_to(pod.cell) <= 3.0 and player.inventory.count(Items.RECALL_FLARE) == 0,
		"the host uses the flare up when a co-op client asks for it")


func _test_chart(world: World, player: Player) -> void:
	world.poi.from_save({})
	player.inventory.clear()
	player.inventory.add(Items.ORBITAL_CHART, 1)
	var here := world.cell_of(player.global_position)
	var by_distance: Array = world.poi.spots.keys()
	by_distance.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return here.distance_squared_to(a) < here.distance_squared_to(b))
	world.poi.open(by_distance[0])  # opened already, so the chart must skip it
	var before := world.poi.mapped_cells().size()
	player.use_slot(0)
	check(world.poi.mapped_cells().size() == before + 1 and world.poi.is_seen(by_distance[1]) and not world.poi.is_opened(by_distance[1])
		and player.inventory.count(Items.ORBITAL_CHART) == 0, "an orbital chart puts the nearest unopened site on the map")

	for cell: Vector2i in world.poi.spots:
		world.poi.open(cell)
	player.inventory.add(Items.ORBITAL_CHART, 1)
	player.use_slot(0)
	world.trade.from_save({})
	var kept := player.inventory.count(Items.ORBITAL_CHART) == 1
	var offered := range(1, VISITS + 1).any(func(visit: int) -> bool:
		return _offers_on(world, visit * Trade.VISIT_EVERY_DAYS).any(func(o: Dictionary) -> bool: return o.id == Items.ORBITAL_CHART))
	check(kept and not offered, "with every site opened no chart is offered, and one you still have is not wasted")


## Mapping the last site while the ship is here must not put a second item on sale.
func _test_one_item_a_visit(world: World) -> void:
	var trade := world.trade
	world.poi.from_save({})
	world.place_building("trade_pad", _open_block(world, Vector2i(4, 4), 2))
	var chart_day := 0
	for visit in range(1, VISITS + 1):
		if _offers_on(world, visit * Trade.VISIT_EVERY_DAYS).back().id == Items.ORBITAL_CHART:
			chart_day = visit * Trade.VISIT_EVERY_DAYS
			break
	trade.from_save({})
	trade.update()  # the ship lands; nobody has looked at the offers yet
	for cell: Vector2i in world.poi.spots:
		world.poi.open(cell)
	var bag := Inventory.new(3)
	bag.add("copper_wire", 15)
	bag.add("circuit", 2)
	trade.accept(trade.offers().size() - 1, bag)
	trade.from_save(JSON.parse_string(JSON.stringify(trade.to_save())))
	var last: Dictionary = trade.offers().back()
	check(chart_day > 0 and bag.count(Items.ORBITAL_CHART) == 1 and last.id == Items.ORBITAL_CHART and trade.is_taken(last.id),
		"the ship keeps its one item all visit, also when the last site gets mapped and after save and load")


func _test_saved(world: World, player: Player) -> void:
	player.inventory.clear()
	for item in ITEMS:
		player.inventory.add(item, 1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"bag": player.inventory.to_save(), "poi": world.poi.to_save()}))
	var mapped := world.poi.mapped_cells().size()
	player.inventory.clear()
	world.poi.from_save({})
	player.inventory.from_save(saved.bag)
	world.poi.from_save(saved.poi)
	check(ITEMS.all(func(item: String) -> bool: return player.inventory.count(item) == 1) and world.poi.mapped_cells().size() == mapped,
		"all three items and the sites a chart showed survive save and load")
