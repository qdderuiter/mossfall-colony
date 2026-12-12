class_name Habitat
extends Building
## A 2x2 house: 2 beds and a small pantry of biomass that drones fill. Settlers live here.
## The pantry is a plain count (drones deliver, residents eat), so the building stays save-ready.

const BEDS := 2
const PANTRY_SLOTS := 1  # one kind of item: biomass
const PANTRY_MAX := 10
const POD_AIR_CELLS := 6  # the crash pod's air reaches this far for a habitat
const FOOD := "biomass"
const LIT_BELOW := 0.6  # daylight under which occupied windows glow
const WINDOW_LIT := 5.0  # emission multiplier of a lit window (the model's own strength is the dim 1.0)
const WINDOW_DIM := 0.15

var residents: Array = []  # Settler refs
var pantry := 0  # biomass in the pantry


func _on_setup() -> void:
	box_height = 50.0


func _save_fields() -> Dictionary:
	return {"pantry": pantry}


func _load_fields(d: Dictionary) -> void:
	pantry = int(d.get("pantry", 0))


func free_beds() -> int:
	return BEDS - residents.size()


## Is there air here: a working oxygen generator whose radius reaches the centre, or the crash pod nearby.
func is_aired() -> bool:
	if world == null:
		return false
	for b: Building in world.buildings.values():
		if b.id == "crash_pod" and global_position.distance_to(b.global_position) <= POD_AIR_CELLS * World.TILE:
			return true
		if b.id == "oxygen_gen" and b.refills_oxygen_at(global_position):
			return true
	return false


## The cell in front of the door, where residents come and go.
func door_cell() -> Vector2i:
	return cell + Vector2i(0, size.y)


func wants() -> Dictionary:
	return {FOOD: PANTRY_MAX - pantry} if pantry < PANTRY_MAX else {}


func accepts_delivery(item: String) -> bool:
	return item == FOOD and pantry < PANTRY_MAX


func deliver(item: String, amount: int) -> int:
	if item != FOOD:
		return amount
	var put := mini(amount, PANTRY_MAX - pantry)
	pantry += put
	return amount - put


## Every resident eats one biomass; the ones that find none are hungry until the next meal.
func eat() -> void:
	for s in residents:
		if pantry > 0:
			pantry -= 1
			s.hungry = false
		else:
			s.hungry = true


## Loads biomass from the player, or lists the residents.
func interact(player: Player) -> String:
	var n := mini(player.inventory.count(FOOD), PANTRY_MAX - pantry)
	if n > 0:
		pantry += player.inventory.remove(FOOD, n)
		return "Stocked %d biomass" % n
	if residents.is_empty():
		return "Nobody lives here yet. Needs air and 3 biomass."
	var names: PackedStringArray = []
	for s in residents:
		names.append(s.settler_name)
	return "Residents: " + ", ".join(names)


## "No air" or "Hungry" while a need is unmet, else "".
func need_tag() -> String:
	if not residents.is_empty() and not is_aired():
		return "No air"
	return "Hungry" if residents.any(func(s) -> bool: return s.hungry) else ""


## The HUD status tag over the dome.
func status_text() -> String:
	return need_tag()


## Is a resident indoors (asleep or sitting out a need)?
func someone_home() -> bool:
	return residents.any(func(s) -> bool: return s.at_home)


## Windows glow in the evening and at night while a resident is home.
func emission_scale(mat_name: String) -> float:
	if mat_name == "emit_window":
		return WINDOW_LIT if GameClock.daylight() < LIT_BELOW and someone_home() else WINDOW_DIM
	return 1.0


func info_text() -> String:
	return "Habitat: %d/%d beds, %d biomass, %s" % [residents.size(), BEDS, pantry, "aired" if is_aired() else "no air"]


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, size.x * World.TILE - 16, size.y * World.TILE - 28)
