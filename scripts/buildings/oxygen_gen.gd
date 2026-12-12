class_name OxygenGen
extends Building
## Turns water and biomass into oxygen, and refills tanks within RADIUS tiles.

const RADIUS := 4.0
const PER_PAIR := 120.0  # oxygen from 1 water + 1 biomass
const MAX_OXYGEN := 600.0
const MAX_INPUT := 30
const MAKE_RATE := 20.0  # oxygen per game second while converting

var water := 0
var biomass := 0
var oxygen := 0.0
var _pending := 0.0  # oxygen still to release from the current pair


func _on_setup() -> void:
	box_height = 34.0


func _tick(dt: float) -> void:
	if _pending <= 0.0 and water > 0 and biomass > 0 and oxygen < MAX_OXYGEN:
		water -= 1
		biomass -= 1
		_pending = PER_PAIR
	if _pending > 0.0:
		var make: float = min(_pending, MAKE_RATE * dt * power_ratio(), MAX_OXYGEN - oxygen)
		_pending -= make
		oxygen += make


func _save_fields() -> Dictionary:
	return {"water": water, "biomass": biomass, "oxygen": oxygen, "pending": _pending}


func _load_fields(d: Dictionary) -> void:
	water = int(d.get("water", 0))
	biomass = int(d.get("biomass", 0))
	oxygen = float(d.get("oxygen", 0.0))
	_pending = float(d.get("pending", 0.0))


func refills_oxygen_at(pos: Vector2) -> bool:
	return oxygen > 0.0 and pos.distance_to(global_position) <= RADIUS * World.TILE


## Takes up to `amount` oxygen for a player's tank. Returns how much it gave.
func draw_oxygen(amount: float) -> float:
	var give: float = min(amount, oxygen)
	oxygen -= give
	return give


func interact(player: Player) -> String:
	var w: int = min(player.inventory.count("water"), MAX_INPUT - water)
	var b: int = min(player.inventory.count("biomass"), MAX_INPUT - biomass)
	water += player.inventory.remove("water", w)
	biomass += player.inventory.remove("biomass", b)
	if w + b == 0:
		return "Bring water and biomass"
	return "Loaded %d water, %d biomass" % [w, b]


func wants() -> Dictionary:
	var out := {}
	if water * 2 < MAX_INPUT:
		out["water"] = MAX_INPUT - water
	if biomass * 2 < MAX_INPUT:
		out["biomass"] = MAX_INPUT - biomass
	return out


func accepts_delivery(item: String) -> bool:
	return (item == "water" and water < MAX_INPUT) or (item == "biomass" and biomass < MAX_INPUT)


func deliver(item: String, amount: int) -> int:
	var put := 0
	if item == "water":
		put = min(amount, MAX_INPUT - water)
		water += put
	elif item == "biomass":
		put = min(amount, MAX_INPUT - biomass)
		biomass += put
	return amount - put


func info_text() -> String:
	return "Oxygen generator: %d oxygen, %d water, %d biomass" % [roundi(oxygen), water, biomass]


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 40, 26)
	var f := oxygen / MAX_OXYGEN
	draw_circle(Vector2(0, -52), 12, Color(0.2, 0.3, 0.35))
	draw_circle(Vector2(0, -52), 4 + 8 * f, Color(0.5, 0.95, 1.0, 0.8))
	draw_arc(Vector2.ZERO, RADIUS * World.TILE, 0, TAU, 64, Color(0.5, 0.9, 1.0, 0.15 if oxygen > 0 else 0.05), 2.0)
