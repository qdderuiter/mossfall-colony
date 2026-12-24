class_name Depot
extends "res://scripts/buildings/crate.gd"
## Truck stop (#198): a 2x2 store with the filters, priority and request slot of a crate, so drones and trucks work
## from the same settings. Two depots joined by a road become a route with one truck (see HaulRoutes and Truck).

const SLOTS := 24
const NO_PARTNER := Vector2i(-1, -1)
const NO_ROUTE_TEXT := "No route: join it to another depot with a road"
const BLOCKED_TEXT := "Route blocked: mend the road"
const RESTING_TEXT := "Truck rests until morning"

var partner := NO_PARTNER  # anchor cell of the depot at the other end of its route (HaulRoutes sets it)


func _on_setup() -> void:
	storage = Inventory.new(SLOTS)


func _save_fields() -> Dictionary:
	var d := super()
	d["partner"] = [partner.x, partner.y] if partner != NO_PARTNER else []
	return d


func _load_fields(d: Dictionary) -> void:
	super(d)
	var saved: Array = d.get("partner", [])
	partner = Vector2i(int(saved[0]), int(saved[1])) if saved.size() == 2 else NO_PARTNER


func info_text() -> String:
	return "%s: %d/%d slots%s  %s" % [display_name(), used_slots(), SLOTS, settings_text(), route_text()]


func use_hint(player: Player) -> String:
	var hint := super(player)
	return route_text() if hint == EMPTY_HINT else hint + HINT_SEPARATOR + route_text()


## One line about its route, the same on a co-op client.
func route_text() -> String:
	if world.haul.partner_of(self) == null:
		return NO_ROUTE_TEXT
	if world.haul.is_blocked(self):
		return BLOCKED_TEXT
	if not Truck.is_working_hours():
		return RESTING_TEXT
	return "Route: %d road cells" % world.haul.route_of(self).size()
