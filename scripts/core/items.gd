extends Node
## Item and deposit definitions. Autoloaded as `Items`.
## Data lives here so new resources can be added in one place.

const ITEMS := {
	"regolith": {"name": "Regolith", "color": Color(0.80, 0.45, 0.32)},
	"iron_ore": {"name": "Iron ore", "color": Color(0.55, 0.36, 0.30)},
	"water": {"name": "Water", "color": Color(0.30, 0.75, 0.90)},
	"biomass": {"name": "Biomass", "color": Color(0.35, 0.80, 0.40)},
	"crystal": {"name": "Crystal", "color": Color(1.00, 0.78, 0.30)},
	"iron_plate": {"name": "Iron plate", "color": Color(0.78, 0.80, 0.85)},
}

## Deposits sit on the map and drop items when mined.
## hits: how many hits until it is used up (one item per hit).
## hit_time: seconds of mining per hit, in game time.
const DEPOSITS := {
	"rock": {"item": "regolith", "hits": 4, "hit_time": 0.45, "color": Color(0.62, 0.36, 0.28)},
	"iron": {"item": "iron_ore", "hits": 5, "hit_time": 0.8, "color": Color(0.40, 0.30, 0.30)},
	"plant": {"item": "biomass", "hits": 3, "hit_time": 0.35, "color": Color(0.20, 0.65, 0.40)},
	"crystal": {"item": "crystal", "hits": 4, "hit_time": 1.2, "color": Color(0.98, 0.72, 0.25)},
}

## Order matters: index is used as the tile id in the deposit atlas.
const DEPOSIT_ORDER := ["rock", "iron", "plant", "crystal"]

## Seconds to fill one unit of water from a water tile.
const WATER_COLLECT_TIME := 0.9


func item_name(id: String) -> String:
	return ITEMS.get(id, {}).get("name", id)


func item_color(id: String) -> Color:
	return ITEMS.get(id, {}).get("color", Color.MAGENTA)
