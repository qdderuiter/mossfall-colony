extends Node
## Item and deposit definitions. Autoloaded as `Items`.
## Data lives here so new resources can be added in one place.

const ITEMS := {
	"regolith": {"name": "Rock", "color": Color(0.80, 0.45, 0.32)},
	"iron_ore": {"name": "Iron ore", "color": Color(0.55, 0.36, 0.30)},
	"copper_ore": {"name": "Copper ore", "color": Color(0.25, 0.70, 0.50)},
	"titanium_ore": {"name": "Titanium ore", "color": Color(0.40, 0.38, 0.48)},
	"coal": {"name": "Coal", "color": Color(0.16, 0.16, 0.18)},
	"bauxite": {"name": "Bauxite", "color": Color(0.80, 0.45, 0.25)},
	"sulfur": {"name": "Sulfur", "color": Color(0.95, 0.85, 0.20)},
	"gold_ore": {"name": "Gold ore", "color": Color(1.00, 0.80, 0.30)},
	"uranium_ore": {"name": "Uranium ore", "color": Color(0.60, 0.95, 0.20)},
	"salt": {"name": "Salt", "color": Color(0.95, 0.90, 0.90)},
	"lithium_ore": {"name": "Lithium ore", "color": Color(0.80, 0.55, 0.90)},
	"water": {"name": "Water", "color": Color(0.30, 0.75, 0.90)},
	"biomass": {"name": "Biomass", "color": Color(0.35, 0.80, 0.40)},
	"wood": {"name": "Wood", "color": Color(0.55, 0.38, 0.24)},
	"sapling": {"name": "Sapling", "color": Color(0.45, 0.72, 0.28)},
	"crystal": {"name": "Crystal", "color": Color(1.00, 0.70, 0.30)},
	# Tuning crystals slotted into a machine (see Machine, #243).
	"crystal_amber": {"name": "Amber crystal", "color": Color(1.00, 0.72, 0.22)},
	"crystal_azure": {"name": "Azure crystal", "color": Color(0.30, 0.68, 1.00)},
	"crystal_violet": {"name": "Violet crystal", "color": Color(0.68, 0.45, 0.95)},
	# Sold by the trade ship and found nowhere else (see Trade.SHIP_ONLY, #940).
	"prism_crystal": {"name": "Prism crystal", "color": Color(0.96, 0.62, 0.84)},
	"orbital_chart": {"name": "Orbital chart", "color": Color(0.36, 0.62, 0.86)},
	"recall_flare": {"name": "Recall flare", "color": Color(0.95, 0.34, 0.26)},
	"iron_plate": {"name": "Iron plate", "color": Color(0.78, 0.80, 0.85)},
	# Picked from wild plants by hand (see Forage).
	"moss_berry": {"name": "Moss berry", "color": Color(0.46, 0.27, 0.78)},
	"sun_herb": {"name": "Sun herb", "color": Color(1.00, 0.76, 0.16)},
	"glow_petal": {"name": "Glow petal", "color": Color(1.00, 0.47, 0.72)},
	# Grown in garden plots (see Crops); picking a wild plant also gives a seed.
	"moss_berry_seed": {"name": "Moss berry seed", "color": Color(0.62, 0.50, 0.82)},
	"sun_bean_seed": {"name": "Sun bean seed", "color": Color(0.84, 0.66, 0.32)},
	"glow_root_seed": {"name": "Glow root seed", "color": Color(0.86, 0.62, 0.72)},
	"sun_bean": {"name": "Sun bean", "color": Color(0.95, 0.82, 0.20)},
	"glow_root": {"name": "Glow root", "color": Color(0.45, 0.92, 0.95)},
	# Made by machines (see Recipes).
	"copper_wire": {"name": "Copper wire", "color": Color(0.85, 0.52, 0.30)},
	"cable": {"name": "Cable", "color": Color(0.28, 0.34, 0.42)},
	"glass": {"name": "Glass", "color": Color(0.70, 0.92, 0.95)},
	"gold_bar": {"name": "Gold bar", "color": Color(0.98, 0.80, 0.25)},
	"aluminium": {"name": "Aluminium", "color": Color(0.82, 0.86, 0.90)},
	"titanium_bar": {"name": "Titanium bar", "color": Color(0.55, 0.58, 0.72)},
	"acid": {"name": "Acid", "color": Color(0.80, 0.95, 0.25)},
	"lithium": {"name": "Lithium", "color": Color(0.88, 0.70, 0.95)},
	"isotope_pellet": {"name": "Isotope pellet", "color": Color(0.50, 0.95, 0.45)},
	"biofuel": {"name": "Biofuel", "color": Color(0.55, 0.65, 0.20)},
	"frame": {"name": "Frame", "color": Color(0.62, 0.68, 0.74)},
	"circuit": {"name": "Circuit", "color": Color(0.25, 0.65, 0.45)},
	"power_cell": {"name": "Power cell", "color": Color(0.95, 0.65, 0.30)},
	"focus_lens": {"name": "Focus lens", "color": Color(0.60, 0.85, 1.00)},
	"scanner": {"name": "Scanner", "color": Color(0.32, 0.90, 0.85)},
	"hull_panel": {"name": "Hull panel", "color": Color(0.45, 0.55, 0.62)},
	# Gear the colonist wears (see Gear).
	"tool_mk2": {"name": "Pick Mk2", "color": Color(0.55, 0.75, 0.90)},
	"tool_mk3": {"name": "Pick Mk3", "color": Color(0.90, 0.75, 0.40)},
	"backpack_1": {"name": "Backpack", "color": Color(0.55, 0.68, 0.42)},
	"backpack_2": {"name": "Big backpack", "color": Color(0.38, 0.55, 0.52)},
	"boots_1": {"name": "Trail boots", "color": Color(0.66, 0.46, 0.36)},
	"boots_2": {"name": "Swift boots", "color": Color(0.78, 0.55, 0.62)},
	# Fishing: the rod and the catches (see FISH).
	"fishing_rod": {"name": "Fishing rod", "color": Color(0.70, 0.52, 0.34)},
	# Turns into the player's companion as soon as it is carried (see BuddyBot).
	"buddy_bot": {"name": "Buddy bot kit", "color": Color(0.95, 0.60, 0.35)},
	# Placed from the build menu as the drivable Rover.
	"rover_kit": {"name": "Rover kit", "color": Color(0.93, 0.52, 0.18)},
	"reed_minnow": {"name": "Reed minnow", "color": Color(0.62, 0.72, 0.45)},
	"amber_perch": {"name": "Amber perch", "color": Color(0.90, 0.66, 0.28)},
	"lantern_eel": {"name": "Lantern eel", "color": Color(0.45, 0.85, 0.70)},
	"silver_dart": {"name": "Silver dart", "color": Color(0.75, 0.82, 0.88)},
	"coral_flounder": {"name": "Coral flounder", "color": Color(0.90, 0.50, 0.45)},
	"moon_ray": {"name": "Moon ray", "color": Color(0.55, 0.55, 0.85)},
}

## When a species bites. Fishing.open_windows says which of these are open right now.
enum Bite { ANY, DAWN, NIGHT, RAIN }

const FISH_COMMON := 60  # pick weight of a species against the others that bite in the same water
const FISH_UNCOMMON := 30
const FISH_RARE := 10

## Species -> the water it lives in (WorldGen.Region), when it bites (Bite), its pick weight, the item caught and
## its shortest and longest length in cm.
const FISH := {
	"reed_minnow": {"region": WorldGen.Region.LAKE, "bite": Bite.ANY, "weight": FISH_COMMON, "item": "reed_minnow", "cm": Vector2i(6, 14)},
	"amber_perch": {"region": WorldGen.Region.LAKE, "bite": Bite.DAWN, "weight": FISH_UNCOMMON, "item": "amber_perch", "cm": Vector2i(18, 40)},
	"lantern_eel": {"region": WorldGen.Region.LAKE, "bite": Bite.NIGHT, "weight": FISH_RARE, "item": "lantern_eel", "cm": Vector2i(45, 110)},
	"silver_dart": {"region": WorldGen.Region.OCEAN, "bite": Bite.ANY, "weight": FISH_COMMON, "item": "silver_dart", "cm": Vector2i(15, 35)},
	"coral_flounder": {"region": WorldGen.Region.OCEAN, "bite": Bite.RAIN, "weight": FISH_UNCOMMON, "item": "coral_flounder", "cm": Vector2i(25, 60)},
	"moon_ray": {"region": WorldGen.Region.OCEAN, "bite": Bite.NIGHT, "weight": FISH_RARE, "item": "moon_ray", "cm": Vector2i(60, 160)},
}

const TREE_HITS := 3  # chops to fell a tree, one wood each
const CHOP_SECONDS := 1.5  # one chop, in game time, with the starting pick

## Deposits sit on the map and drop items when mined.
## hits: how many hits until it is used up (one item per hit).
## hit_time: seconds of mining per hit, in game time.
## tree: drawn from the tall tree sheet, and drills can't go on it. Every tree falls after TREE_HITS chops
## and leaves a sapling now and then (see Forestry).
const DEPOSITS := {
	# Red plains
	"rock": {"item": "regolith", "hits": 4, "hit_time": 0.45, "color": Color(0.62, 0.36, 0.28)},
	"iron": {"item": "iron_ore", "hits": 5, "hit_time": 0.8, "color": Color(0.40, 0.30, 0.30)},
	"copper": {"item": "copper_ore", "hits": 5, "hit_time": 0.8, "color": Color(0.25, 0.60, 0.45)},
	"titanium": {"item": "titanium_ore", "hits": 6, "hit_time": 1.1, "color": Color(0.30, 0.29, 0.36)},
	# Jungle
	"coal": {"item": "coal", "hits": 5, "hit_time": 0.6, "color": Color(0.12, 0.12, 0.14)},
	"bauxite": {"item": "bauxite", "hits": 5, "hit_time": 0.7, "color": Color(0.75, 0.42, 0.25)},
	"plant": {"item": "biomass", "hits": 3, "hit_time": 0.35, "color": Color(0.20, 0.65, 0.40)},
	"tree_jungle": {"item": "wood", "hits": TREE_HITS, "hit_time": CHOP_SECONDS, "color": Color(0.20, 0.45, 0.20), "tree": true},
	# Golden highlands
	"crystal": {"item": "crystal", "hits": 4, "hit_time": 1.2, "color": Color(0.98, 0.62, 0.25)},
	"sulfur": {"item": "sulfur", "hits": 4, "hit_time": 0.6, "color": Color(0.85, 0.78, 0.30)},
	"gold": {"item": "gold_ore", "hits": 4, "hit_time": 1.3, "color": Color(0.90, 0.85, 0.75)},
	"uranium": {"item": "uranium_ore", "hits": 3, "hit_time": 1.5, "color": Color(0.20, 0.25, 0.15)},
	"tree_golden": {"item": "wood", "hits": TREE_HITS, "hit_time": CHOP_SECONDS, "color": Color(0.90, 0.60, 0.15), "tree": true},
	# Shores
	"salt": {"item": "salt", "hits": 4, "hit_time": 0.5, "color": Color(0.90, 0.85, 0.82)},
	"lithium": {"item": "lithium_ore", "hits": 4, "hit_time": 1.0, "color": Color(0.75, 0.55, 0.85)},
	"tree_palm": {"item": "wood", "hits": TREE_HITS, "hit_time": CHOP_SECONDS, "color": Color(0.30, 0.50, 0.20), "tree": true},
}

## Display names of the deposits as the player sees them on the map (the item they drop has its own name).
const DEPOSIT_NAMES := {
	"rock": "Rock", "iron": "Iron deposit", "copper": "Copper deposit", "titanium": "Titanium deposit",
	"coal": "Coal seam", "bauxite": "Bauxite deposit", "plant": "Bio plant", "tree_jungle": "Jungle tree",
	"crystal": "Crystal", "sulfur": "Sulfur deposit", "gold": "Gold deposit", "uranium": "Uranium deposit",
	"tree_golden": "Golden tree", "salt": "Salt deposit", "lithium": "Lithium deposit", "tree_palm": "Palm tree",
}

## Column order of the two sprite sheets from tools/blender/resource_sprites.py.
## Rows are the variants of each type.
const DEPOSIT_SHEET := ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal",
	"gold", "titanium", "salt", "lithium", "uranium", "plant"]
const TREE_SHEET := ["tree_jungle", "tree_palm", "tree_golden"]
const VARIANTS := 3

## Seconds to fill one unit of water from a water tile.
const WATER_COLLECT_TIME := 0.9

## Tuning crystals (#243): a machine holds one and each changes exactly one stat (see Machine).
const CRYSTAL_AMBER := "crystal_amber"
const CRYSTAL_AZURE := "crystal_azure"
const CRYSTAL_VIOLET := "crystal_violet"
const CRYSTALS: Array[String] = [CRYSTAL_AMBER, CRYSTAL_AZURE, CRYSTAL_VIOLET]  # the ones deposits and meteors drop
const CRYSTAL_PRISM := "prism_crystal"  # amber and azure in one, only from the trade ship (#940)
const TUNING_CRYSTALS: Array[String] = [CRYSTAL_AMBER, CRYSTAL_AZURE, CRYSTAL_VIOLET, CRYSTAL_PRISM]  # all that fit a machine
const ORBITAL_CHART := "orbital_chart"
const RECALL_FLARE := "recall_flare"
const USABLE: Array[String] = [ORBITAL_CHART, RECALL_FLARE]  # a click in the bag uses one up (Player.use_slot)
const CRYSTAL_SPEED_BONUS := 0.25  # amber: +25% machine speed
const CRYSTAL_POWER_CUT := 0.30  # azure: -30% power draw
const CRYSTAL_BONUS_CHANCE := 0.20  # violet: 20% chance a finished batch yields one extra item


## Plants and rocks use the stable variant selected for each cell.
func model_path(deposit_type: String, variant: int = 0) -> String:
	if is_tree(deposit_type):
		return "res://assets/models/trees/%s.glb" % deposit_type
	if deposit_type == "plant":
		return "res://assets/models/deposits/plant_%d.glb" % (variant % VARIANTS)
	if deposit_type == "rock":
		const ROCK_MODELS := ["rock", "rock_teal", "rock_brown"]
		return "res://assets/models/deposits/%s.glb" % ROCK_MODELS[variant % ROCK_MODELS.size()]
	return "res://assets/models/deposits/%s.glb" % deposit_type


func item_name(id: String) -> String:
	return ITEMS.get(id, {}).get("name", id)


func item_color(id: String) -> Color:
	return ITEMS.get(id, {}).get("color", Color.MAGENTA)


func is_tree(deposit_type: String) -> bool:
	return DEPOSITS.get(deposit_type, {}).get("tree", false)


## Name shown for a deposit type on the map.
func deposit_name(type: String) -> String:
	return DEPOSIT_NAMES.get(type, type.capitalize())


## Short player-facing effect line for a tuning crystal (#243).
func crystal_effect(id: String) -> String:
	match id:
		CRYSTAL_AMBER:
			return "+%d%% speed" % roundi(CRYSTAL_SPEED_BONUS * 100.0)
		CRYSTAL_AZURE:
			return "-%d%% power draw" % roundi(CRYSTAL_POWER_CUT * 100.0)
		CRYSTAL_VIOLET:
			return "%d%% bonus output" % roundi(CRYSTAL_BONUS_CHANCE * 100.0)
		CRYSTAL_PRISM:
			return "%s, %s" % [crystal_effect(CRYSTAL_AMBER), crystal_effect(CRYSTAL_AZURE)]
		_:
			return ""

