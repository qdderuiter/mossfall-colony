extends "res://tests/test_base.gd"
## Inventory and recipe helpers.


func run() -> bool:
	_test_inventory()
	_test_sort()
	_test_move_stack()
	_test_random_moves()
	_test_recipe_helpers()
	return true


func _test_inventory() -> void:
	print("Inventory")
	var inv := Inventory.new(2)
	check(inv.add("regolith", 60) == 0, "60 regolith fits in 2 slots")
	check(inv.add("iron_ore", 1) == 1, "full inventory rejects new item type")
	check(inv.remove("regolith", 15) == 15 and inv.count("regolith") == 45, "remove reduces count")
	check(inv.can_add("iron_ore"), "freed slot can take a new type")

	var crate := Inventory.new(1)
	crate.add("regolith", 48)
	check(inv.transfer_all_to(crate) == 2 and inv.count("regolith") == 43, "partial transfer keeps overflow")
	check(inv.transfer_all_to(crate) == 0, "full storage rejects transfers")
	check(Buildings.refund("crate", crate) == 8, "full inventory loses the entire refund")
	crate.clear()
	check(Buildings.refund("crate", crate) == 0 and crate.count("regolith") == 8, "crate refunds 8 regolith")
	check(crate.transfer_to(inv, "regolith", 10) == 8, "a transfer cannot create missing stock")


func _test_sort() -> void:
	print("Inventory sort")
	var inv := Inventory.new(8)
	inv.slots[1] = {"id": "tool_mk2", "count": 1}
	inv.slots[2] = {"id": "regolith", "count": 30}
	inv.slots[3] = {"id": "glass", "count": 2}
	inv.slots[5] = {"id": "iron_ore", "count": 7}
	inv.slots[6] = {"id": "regolith", "count": 40}
	inv.slots[7] = {"id": "moon_ray", "count": 1}
	var reversed := Inventory.new(8)
	reversed.slots = inv.stacks()
	reversed.slots.reverse()
	inv.sort()
	reversed.sort()
	var expected: Array = [
		{"id": "iron_ore", "count": 7}, {"id": "regolith", "count": 50}, {"id": "regolith", "count": 20},
		{"id": "glass", "count": 2}, {"id": "moon_ray", "count": 1}, {"id": "tool_mk2", "count": 1}, null, null,
	]
	check(inv.slots == expected and reversed.slots == expected, "sort is deterministic: category then name, any start order")
	var emits := [0]
	var unsorted := Inventory.new(2)
	unsorted.slots[1] = {"id": "regolith", "count": 1}
	unsorted.changed.connect(func() -> void: emits[0] += 1)
	unsorted.sort()
	check(emits[0] == 1, "a sort that moves stacks emits changed once")
	var oversized := Inventory.new(3)
	oversized.from_save([{"id": "regolith", "count": 120}, null, {"id": "glass", "count": 60}])
	oversized.sort()
	check(oversized.slots == [{"id": "regolith", "count": 50}, {"id": "regolith", "count": 70}, {"id": "glass", "count": 60}],
		"sort keeps every unit of oversized stacks from a bad save")
	emits[0] = 0
	inv.changed.connect(func() -> void: emits[0] += 1)
	inv.sort()
	check(inv.slots == expected and emits[0] == 0, "sort is idempotent: a second sort changes nothing")


func _test_move_stack() -> void:
	print("Inventory moves")
	var bag := Inventory.new(3)
	var box := Inventory.new(2)
	bag.add("regolith", 45)
	check(bag.move_stack(0, 10, bag) == 0 and bag.slots == [{"id": "regolith", "count": 45}, null, null],
		"a move within one inventory needs a target slot")
	check(bag.move_stack(0, Inventory.half_of(45), box) == 23 and bag.count("regolith") == 22 and box.count("regolith") == 23,
		"half a stack of 45 moves 23 to storage")
	check(bag.move_stack(0, 1, bag, 2) == 1 and bag.slots[2] == {"id": "regolith", "count": 1}, "one item moves to an empty slot")
	box.slots[1] = {"id": "glass", "count": 4}
	check(bag.move_stack(0, 1, box, 1) == 0 and bag.slots[0].count == 21, "part of a stack cannot swap with another item")
	check(bag.move_stack(0, 21, box, 1) == 21 and bag.slots[0] == {"id": "glass", "count": 4}, "a whole stack swaps with another item")


func _test_random_moves() -> void:
	print("Inventory random moves")
	const MOVES := 500
	var rng := RandomNumberGenerator.new()
	rng.seed = 387
	var invs: Array[Inventory] = [Inventory.new(8), Inventory.new(4)]
	var items: Array[String] = ["regolith", "iron_ore", "glass", "tool_mk2"]
	for item in items:
		invs[0].add(item, 70)
	invs[1].add("regolith", 45)
	var before := _totals(invs, items)
	var first_bad := -1
	for step in MOVES:
		var source := invs[rng.randi() % invs.size()]
		var destination := invs[rng.randi() % invs.size()]
		var from := rng.randi() % source.slots.size()
		var to := rng.randi_range(-1, destination.slots.size() - 1)
		var amount := rng.randi_range(0, Inventory.STACK_MAX)
		source.move_stack(from, amount, destination, to)
		if rng.randi() % 20 == 0:
			destination.sort()
		if first_bad == -1 and not (_totals(invs, items) == before and _stacks_valid(invs)):
			first_bad = step
	check(first_bad == -1, "no item lost or duplicated in %d random moves (first bad step %d)" % [MOVES, first_bad])


func _totals(invs: Array[Inventory], items: Array[String]) -> Array:
	return items.map(func(item: String) -> int: return Inventory.total_in(invs, item))


func _stacks_valid(invs: Array[Inventory]) -> bool:
	for inv in invs:
		for s in inv.slots:
			if s != null and (s.count < 1 or s.count > Inventory.STACK_MAX):
				return false
	return true


func _test_recipe_helpers() -> void:
	print("Recipe helpers")
	var circuit := Recipes.raw_needs("circuit")
	check(
		circuit == {"copper_ore": 2, "gold_ore": 2, "regolith": 2, "salt": 1},
		"raw_needs(circuit) expands nested recipes with batch ceiling (%s)" % [circuit]
	)
	var circuit_2 := Recipes.raw_needs("circuit", 2)
	check(
		circuit_2 == {"copper_ore": 3, "gold_ore": 4, "regolith": 4, "salt": 2},
		"raw_needs(circuit, 2) shares copper_wire batch output (%s)" % [circuit_2]
	)
	check(
		Recipes.raw_needs("circuit", 1, {"circuit": true}) == {"circuit": 1}
		and Recipes.raw_needs("circuit", 1, {"copper_wire": true}) == {"copper_wire": 3, "gold_ore": 2, "regolith": 2, "salt": 1}
		and Recipes.raw_needs("iron_ore", 5) == {"iron_ore": 5}
		and Recipes.raw_needs("circuit", 0) == {},
		"raw_needs handles cycles, raw items, and non-positive counts"
	)
	var glass_users := Recipes.used_in("glass")
	check(
		glass_users == ["circuit", "hull_panel", "focus_lens", "scanner"]
		and Recipes.used_in("iron_ore") == ["iron_plate"]
		and Recipes.used_in("tool_mk3").is_empty(),
		"used_in returns every recipe using an item in table order (%s)" % [glass_users]
	)
