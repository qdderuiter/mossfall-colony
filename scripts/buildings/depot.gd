class_name Depot
extends "res://scripts/buildings/crate.gd"
## Truck stop (#198): a 2x2 store with the filters, priority and request slot of a crate, so drones and trucks work
## from the same settings. Two depots joined by a road become a route with one truck (see HaulRoutes and Truck).

const SLOTS := 24
const NO_PARTNER := Vector2i(-1, -1)
const NO_ROUTE_TEXT := "No route: join it to another depot with a road"
const BLOCKED_TEXT := "Route blocked: mend the road"
const RESTING_TEXT := "Truck rests until morning"

const HULL := Color(0.90, 0.87, 0.79)
const FRAME := Color(0.20, 0.21, 0.24)
const PAVING := Color(0.58, 0.57, 0.55)
const DOOR := Color(0.42, 0.45, 0.50)
const TRIM := Color(0.93, 0.52, 0.20)
const LAMP := Color(0.35, 0.85, 0.95)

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


## Placeholder until the Codex model (#325): a loading hall at the back of a paved yard.
func stopgap_model() -> Node3D:
	var root := Node3D.new()
	_part(root, _box(Vector3(2.80, 0.12, 2.80)), PAVING, Vector3(0, 0.06, 0))
	_part(root, _box(Vector3(2.50, 1.25, 1.20)), HULL, Vector3(0, 0.74, -0.70))
	_part(root, _box(Vector3(2.66, 0.14, 1.36)), FRAME, Vector3(0, 1.43, -0.70))
	_part(root, _box(Vector3(2.46, 0.08, 1.16)), HULL, Vector3(0, 1.53, -0.70))  # light roof inside a dark rim
	_part(root, _box(Vector3(0.50, 0.14, 0.50)), DOOR, Vector3(0.75, 1.63, -0.80))
	_part(root, _box(Vector3(2.70, 0.08, 0.10)), TRIM, Vector3(0, 1.34, -0.02))
	for x: float in [-0.62, 0.62]:  # two roller doors, each with a lamp over it
		_part(root, _box(Vector3(0.92, 0.90, 0.06)), DOOR, Vector3(x, 0.57, -0.08))
		_part(root, _box(Vector3(0.30, 0.07, 0.08)), LAMP, Vector3(x, 1.14, -0.06), true)
	for x: float in [-1.25, 1.25]:  # bollards at the yard's front corners
		_part(root, _box(Vector3(0.14, 0.42, 0.14)), TRIM, Vector3(x, 0.33, 1.25))
	_part(root, _box(Vector3(0.52, 0.46, 0.52)), TRIM, Vector3(-0.95, 0.35, 0.50))
	_part(root, _box(Vector3(0.44, 0.36, 0.44)), HULL, Vector3(-0.92, 0.76, 0.50))
	_part(root, _box(Vector3(0.52, 0.46, 0.52)), DOOR, Vector3(0.98, 0.35, 0.42))
	return root


static func _box(box_size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	return mesh
