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
		"machine": "smelter",
		"color": Color(0.45, 0.42, 0.48),
		"info": "Heat recipes: plates, wire, glass, bars. Use to load inputs and collect goods; use again to pick a recipe.",
	},
	"refinery": {
		"name": "Refinery",
		"cost": {"iron_plate": 12, "glass": 4, "copper_wire": 6},
		"script": "res://scripts/buildings/refinery.gd",
		"model": "res://assets/models/buildings/refinery.glb",
		"power": 6,
		"machine": "refinery",
		"size": Vector2i(2, 2),
		"unlock": {"item": "glass"},
		"color": Color(0.62, 0.70, 0.40),
		"info": "Wet chemistry: acid, biofuel, lithium, isotope pellets. Use to load inputs and collect goods; use again to pick a recipe.",
	},
	"fabricator": {
		"name": "Fabricator",
		"cost": {"iron_plate": 10, "copper_wire": 10, "glass": 2},
		"script": "res://scripts/buildings/fabricator.gd",
		"model": "res://assets/models/buildings/fabricator.glb",
		"power": 5,
		"machine": "fabricator",
		"size": Vector2i(2, 2),
		"unlock": {"item": "copper_wire"},
		"color": Color(0.45, 0.60, 0.75),
		"info": "Parts: frames, circuits, hull panels, power cells, lenses. Use to load inputs and collect goods; use again to pick a recipe.",
	},
	"vein_extractor": {
		"name": "Vein extractor",
		"cost": {"iron_plate": 10, "aluminium": 4, "copper_wire": 6},
		"script": "res://scripts/buildings/vein_extractor.gd",
		"model": "res://assets/models/buildings/vein_extractor.glb",
		"power": 6,
		"place": "zone_vein",
		"size": Vector2i(2, 2),
		"unlock": {"item": "aluminium"},
		"color": Color(0.80, 0.62, 0.30),
		"info": "Place inside a vein zone (press Z). Mines that vein's ore forever into its own storage. Use to collect.",
	},
	"grow_dome": {
		"name": "Grow dome",
		"cost": {"glass": 8, "iron_plate": 4, "regolith": 6},
		"script": "res://scripts/buildings/grow_dome.gd",
		"model": "res://assets/models/buildings/grow_dome.glb",
		"power": 3,
		"machine": "grow_dome",
		"size": Vector2i(2, 2),
		"unlock": {"item": "glass"},
		"zone_bonus": {"zone": "fertile", "mult": 1.5},
		"color": Color(0.45, 0.75, 0.50),
		"info": "Turns water into biomass for oxygen and food. Grows 50% faster in fertile ground.",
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
		"zone_bonus": {"zone": "sunny", "mult": 1.25},
		"color": Color(0.25, 0.35, 0.60),
		"info": "Makes up to 8 power in daylight, nothing at night. 25% more on a sunny flat.",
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

const ORDER := ["crate", "smelter", "drill", "drone_hub", "solar", "battery", "oxygen_gen", "refinery", "fabricator"]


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


## Has the colony seen the item that unlocks this building? `seen` is World.seen_items.
func is_unlocked(id: String, seen: Dictionary) -> bool:
	var u: Dictionary = DEFS[id].get("unlock", {})
	return u.is_empty() or seen.has(u.item)


## "Make Glass to unlock" for a locked building, "" otherwise.
func unlock_hint(id: String, seen: Dictionary) -> String:
	if is_unlocked(id, seen):
		return ""
	return "Make %s to unlock" % Items.item_name(DEFS[id].unlock.item)


## Output multiplier of a building whose footprint covers `cells`: its `zone_bonus` applies when
## most of the cells lie in that zone type, otherwise 1.0.
func zone_mult(id: String, gen: WorldGen, cells: Array[Vector2i]) -> float:
	var bonus: Dictionary = DEFS[id].get("zone_bonus", {})
	if bonus.is_empty() or cells.is_empty():
		return 1.0
	var inside := 0
	for c in cells:
		if gen.zone_at(c).get("type", "") == bonus.zone:
			inside += 1
	return bonus.mult if inside * 2 > cells.size() else 1.0


## Short tag such as "+25% sunny flat" for the zone bonus a building gets on `cells`, "" when none.
func zone_bonus_text(id: String, gen: WorldGen, cells: Array[Vector2i]) -> String:
	var mult := zone_mult(id, gen, cells)
	if mult == 1.0:
		return ""
	return "+%d%% %s" % [roundi((mult - 1.0) * 100.0), WorldGen.ZONES[DEFS[id].zone_bonus.zone].name]
