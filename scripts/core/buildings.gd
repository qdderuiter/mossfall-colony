extends Node
## Building definitions. Autoloaded as `Buildings`.

const DEFS := {
	"crate": {
		"name": "Storage crate",
		"cost": {"regolith": 8},
		"script": "res://scripts/buildings/crate.gd",
		"color": Color(0.70, 0.55, 0.38),
		"info": "Stores items. Use to drop everything in; use with empty hands to take it all out.",
	},
	"smelter": {
		"name": "Smelter",
		"cost": {"regolith": 15, "iron_ore": 5},
		"script": "res://scripts/buildings/smelter.gd",
		"color": Color(0.45, 0.42, 0.48),
		"info": "Use to load iron ore. Makes 1 iron plate every 3 seconds. Use again to collect plates.",
	},
	"drill": {
		"name": "Drill",
		"cost": {"regolith": 10, "iron_plate": 4},
		"needs_deposit": true,
		"script": "res://scripts/buildings/drill.gd",
		"color": Color(0.85, 0.70, 0.30),
		"info": "Place on a deposit. Mines it forever into its own storage. Use to collect.",
	},
	"drone_hub": {
		"name": "Drone hub",
		"cost": {"regolith": 12, "iron_plate": 8},
		"script": "res://scripts/buildings/drone_hub.gd",
		"color": Color(0.55, 0.70, 0.78),
		"info": "2 drones carry items from drills and smelters within 8 tiles to the nearest crate.",
	},
}

const ORDER := ["crate", "smelter", "drill", "drone_hub"]


func cost_text(id: String, inv: Inventory) -> String:
	var parts: PackedStringArray = []
	for item in DEFS[id].cost:
		parts.append("%s %d/%d" % [Items.item_name(item), inv.count(item) if inv else 0, DEFS[id].cost[item]])
	return ", ".join(parts)


func can_afford(id: String, inv: Inventory) -> bool:
	for item in DEFS[id].cost:
		if inv.count(item) < DEFS[id].cost[item]:
			return false
	return true


func pay(id: String, inv: Inventory) -> void:
	for item in DEFS[id].cost:
		inv.remove(item, DEFS[id].cost[item])
