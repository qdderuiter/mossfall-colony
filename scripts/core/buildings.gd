extends Node
## Building definitions. Autoloaded as `Buildings`.

const DEFS := {
	"crate": {
		"name": "Storage crate",
		"cost": {"regolith": 8},
		"script": "res://scripts/buildings/crate.gd",
		"model": "res://assets/models/buildings/crate.glb",
		"color": Color(0.70, 0.55, 0.38),
		"info": "Stores items. Use to drop everything in; use with empty hands to take it all out.",
	},
	"smelter": {
		"name": "Smelter",
		"cost": {"regolith": 15, "iron_ore": 5},
		"script": "res://scripts/buildings/smelter.gd",
		"model": "res://assets/models/buildings/smelter.glb",
		"power": 3,
		"color": Color(0.45, 0.42, 0.48),
		"info": "Use to load iron ore. Makes 1 iron plate every 3 seconds. Use again to collect plates.",
	},
	"drill": {
		"name": "Drill",
		"cost": {"regolith": 10, "iron_plate": 4},
		"needs_deposit": true,
		"script": "res://scripts/buildings/drill.gd",
		"model": "res://assets/models/buildings/drill.glb",
		"power": 3,
		"color": Color(0.85, 0.70, 0.30),
		"info": "Place on a deposit. Mines it forever into its own storage. Use to collect.",
	},
	"drone_hub": {
		"name": "Drone hub",
		"cost": {"regolith": 12, "iron_plate": 8},
		"script": "res://scripts/buildings/drone_hub.gd",
		"model": "res://assets/models/buildings/drone_hub.glb",
		"power": 2,
		"color": Color(0.55, 0.70, 0.78),
		"info": "2 drones carry items from drills and smelters within 8 tiles to the nearest crate.",
	},
	"solar": {
		"name": "Solar panel",
		"cost": {"regolith": 4, "iron_plate": 6},
		"script": "res://scripts/buildings/solar.gd",
		"model": "res://assets/models/buildings/solar.glb",
		"color": Color(0.25, 0.35, 0.60),
		"info": "Makes up to 8 power in daylight, nothing at night.",
	},
	"battery": {
		"name": "Crystal battery",
		"cost": {"crystal": 4, "iron_plate": 4},
		"script": "res://scripts/buildings/battery.gd",
		"model": "res://assets/models/buildings/battery.glb",
		"color": Color(0.85, 0.65, 0.25),
		"info": "Stores 300 spare power for the night.",
	},
	"oxygen_gen": {
		"name": "Oxygen generator",
		"cost": {"regolith": 6, "iron_plate": 6},
		"script": "res://scripts/buildings/oxygen_gen.gd",
		"model": "res://assets/models/buildings/oxygen_gen.glb",
		"color": Color(0.55, 0.80, 0.85),
		"power": 4,
		"info": "Use to load water and biomass. Refills oxygen tanks within 4 tiles.",
	},
	# Not in the build menu: placed at the crash site when a run starts.
	"crash_pod": {
		"name": "Crash pod",
		"cost": {},
		"script": "res://scripts/buildings/crash_pod.gd",
		"model": "res://assets/models/buildings/crash_pod.glb",
		"color": Color(0.88, 0.88, 0.90),
		"info": "Home. Stores items, makes 6 power and refills oxygen nearby.",
	},
}

## Model of the delivery drone (not a building).
const DRONE_MODEL := "res://assets/models/buildings/drone.glb"

const ORDER := ["crate", "smelter", "drill", "drone_hub", "solar", "battery", "oxygen_gen"]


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
