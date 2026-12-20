extends "res://tests/test_base.gd"
## Inventory and recipe helpers.


func run() -> bool:
	_test_inventory()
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
		glass_users == ["circuit", "hull_panel", "focus_lens"]
		and Recipes.used_in("iron_ore") == ["iron_plate"]
		and Recipes.used_in("tool_mk3").is_empty(),
		"used_in returns every recipe using an item in table order (%s)" % [glass_users]
	)
