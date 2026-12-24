class_name Habitat
extends Building
## A home: beds and a small pantry of biomass that drones fill. Settlers live here. Every tier
## (habitat, cottage, lodge; see the `upgrade` rows in Buildings) runs this script; the third action
## key (Q) grows it, and fills a Lodge's furniture slot.
## The pantry is a plain count (drones deliver, residents eat), so the building stays save-ready.

## Furniture for the slots a tier offers; `comfort` is what it adds to `comfort()`.
const FURNITURE := {
	"bed_upgrade": {"name": "Bed upgrade", "comfort": 2, "cost": {"wood": 6, "glass": 2}},
}
const PANTRY_MAX := 10
const FOOD := "biomass"
const LIT_BELOW := 0.6  # daylight under which occupied windows glow
const WINDOW_LIT := 5.0  # emission multiplier of a lit window (the model's own strength is the dim 1.0)
const WINDOW_DIM := 0.15

var residents: Array = []  # Settler refs
var pantry := 0  # biomass in the pantry
var furniture: Array[String] = []  # FURNITURE ids standing in the slots
var _decor := {}  # cached Decor.near result, see decor_near
var _decor_version := -1  # Colony.grid_version it was counted at


func _save_fields() -> Dictionary:
	return {"pantry": pantry, "furniture": furniture.duplicate()}


func _load_fields(d: Dictionary) -> void:
	pantry = int(d.get("pantry", 0))
	furniture.clear()  # saves from before furniture have none
	for f: String in d.get("furniture", []):
		if FURNITURE.has(f):
			furniture.append(f)


func beds() -> int:
	return Buildings.def(id).beds


func free_beds() -> int:
	return beds() - residents.size()


func furniture_slots() -> int:
	return Buildings.def(id).get("furniture_slots", 0)


## Comfort from the furniture, read by the comfort system (#179). A bare home has 0; nothing requires it.
func comfort() -> int:
	var total := 0
	for f in furniture:
		total += FURNITURE[f].comfort
	return total


## The decor around the house as {id: count}. Cached until a building changes: mood asks every frame.
func decor_near() -> Dictionary:
	if _decor_version != world.colony.grid_version:
		_decor_version = world.colony.grid_version
		_decor = Decor.near(world, Rect2i(cell, size))
	return _decor


func build_cost() -> Dictionary:
	var out := super()
	for f in furniture:
		var piece := Buildings.price(FURNITURE[f].cost)
		for item: String in piece:
			out[item] = out.get(item, 0) + piece[item]
	return out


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
	var asleep := world.sleep.try_sleep(player, self) if world.sleep != null else ""
	if asleep != "":
		return asleep
	if residents.is_empty():
		return "Nobody lives here yet. Needs 3 biomass."
	var names: PackedStringArray = []
	for s in residents:
		names.append(s.settler_name)
	return "Residents: " + ", ".join(names)


## "Sleep" while use would put the player to bed, then what Q would do.
func use_hint(player: Player) -> String:
	var parts: PackedStringArray = []
	var stocks := player.inventory.count(FOOD) > 0 and pantry < PANTRY_MAX  # use stocks the pantry first
	if not stocks and world.sleep != null and world.sleep.can_sleep(self):
		parts.append(InputSetup.with_keys("{use}: Sleep", player))
	var grow := _grow_hint(player)
	if grow != "":
		parts.append(grow)
	return " · ".join(parts)


## What Q would do now: the next tier with its cost, or why it cannot grow; then the empty furniture slot.
func _grow_hint(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if not up.is_empty():
		var tier: String = Buildings.def(up.to).tier
		var err := world.upgrade_error(self)
		return "%s blocked: %s" % [tier, err] if err != "" else InputSetup.with_keys("{prev}: %s, %s" % [tier, Buildings.list_text(Buildings.price(up.cost))], player)
	if furniture.size() < furniture_slots():
		var bed: Dictionary = FURNITURE.bed_upgrade
		return InputSetup.with_keys("{prev}: %s (+%d comfort), %s" % [bed.name, bed.comfort, Buildings.list_text(Buildings.price(bed.cost))], player)
	return ""


func upgrade_offer(player: Player) -> Dictionary:
	var offer := super(player)
	if not offer.is_empty():
		offer.blocked = world.upgrade_error(self)
	elif furniture.size() < furniture_slots():
		var bed: Dictionary = FURNITURE.bed_upgrade
		offer = {"title": bed.name, "cost": Buildings.price(bed.cost), "blocked": ""}
	return offer


## Q: upgrade to the next tier, or furnish a free slot.
func prev_interact(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if not up.is_empty():
		return _upgrade(player, up.cost)
	if furniture.size() < furniture_slots():
		return _furnish(player, "bed_upgrade")
	return ""


func _upgrade(player: Player, cost: Dictionary) -> String:
	var err := world.upgrade_error(self)
	if err != "":
		return "Can't upgrade: " + err
	var short := player.pay_for(self, cost)
	if short != "":
		return short
	world.upgrade_building(self)
	PlacePulse.spawn(world, self)
	return "Upgraded to %s, %d beds" % [display_name(), beds()]


func _furnish(player: Player, piece: String) -> String:
	var short := player.pay_for(self, FURNITURE[piece].cost)
	if short != "":
		return short
	furniture.append(piece)
	return "%s placed, +%d comfort" % [FURNITURE[piece].name, FURNITURE[piece].comfort]


## "Hungry" while a resident is hungry, else "".
func need_tag() -> String:
	return "Hungry" if residents.any(func(s) -> bool: return s.hungry) else ""


## The HUD status tag over the dome.
func status_text() -> String:
	return need_tag()


## Is a resident indoors (asleep or sitting out a need)?
func someone_home() -> bool:
	return residents.any(func(s) -> bool: return s.at_home)


## Windows glow in the evening, at night and in fog while a resident is home.
func emission_scale(mat_name: String) -> float:
	if mat_name == "emit_window":
		var gloomy := GameClock.daylight() < LIT_BELOW or Weather.intensity_now("fog") > 0.0
		return WINDOW_LIT if gloomy and someone_home() else WINDOW_DIM
	return 1.0


func info_text() -> String:
	var text := "%s: %d/%d beds, %d biomass" % [Buildings.def(id).tier, residents.size(), beds(), pantry]
	return text + ", comfort +%d" % comfort() if comfort() > 0 else text
