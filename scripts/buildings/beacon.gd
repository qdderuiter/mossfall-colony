class_name Beacon
extends Building
## Waypoint beacon: a named travel point. Use travels to the chosen destination, Q picks the next one.
## The travel rules live in BeaconTravel. Art is a stopgap built in code until the set A model is in.

const NAME_PREFIX := "Beacon"
const NAME_MAX := 24  # characters a beacon name can hold
const MAST := Color(0.55, 0.60, 0.66)
const LIGHT := Color(0.45, 0.90, 0.95)

var beacon_name := ""
var _choice := 0  # index into destinations(), not saved


func _on_setup() -> void:
	beacon_name = _free_name()


## Every beacon on the map, ordered by name. The travel list and the map pins (#189) read this.
static func all(in_world: World) -> Array[Beacon]:
	var out: Array[Beacon] = []
	for b: Building in in_world.buildings.values():
		if b is Beacon:
			out.append(b)
	out.sort_custom(func(a: Beacon, b: Beacon) -> bool: return a.beacon_name.naturalnocasecmp_to(b.beacon_name) < 0)
	return out


func _free_name() -> String:
	var taken := Beacon.all(world).map(func(b: Beacon) -> String: return b.beacon_name)
	var n := 1
	while "%s %d" % [NAME_PREFIX, n] in taken:
		n += 1
	return "%s %d" % [NAME_PREFIX, n]


## Hook for the naming field. An empty name is ignored.
func rename(text: String) -> void:
	var trimmed := text.strip_edges().left(NAME_MAX)
	if trimmed != "":
		beacon_name = trimmed


func destinations() -> Array[Beacon]:
	var out := Beacon.all(world)
	out.erase(self)
	return out


## The destination Use travels to, or null when this is the only beacon.
func chosen() -> Beacon:
	var list := destinations()
	return null if list.is_empty() else list[_choice % list.size()]


func display_name() -> String:
	return beacon_name


func info_text() -> String:
	var to := chosen()
	if to == null:
		return "%s: build a second beacon to travel" % beacon_name
	return "%s: to %s" % [beacon_name, BeaconTravel.describe(self, to)]


func status_text() -> String:
	return "" if world.power.is_linked(self) else NO_LINK_TEXT


func use_hint(player: Player) -> String:
	var to := chosen()
	return "" if to == null else InputSetup.with_keys("{use}: travel to %s  {prev}: next", player) % BeaconTravel.describe(self, to)


func interact(player: Player) -> String:
	var to := chosen()
	if to == null:
		return info_text()
	return player.travel.start(player, self, to)


func prev_interact(_player: Player) -> String:
	_choice += 1
	return info_text()


func _save_fields() -> Dictionary:
	return {"name": beacon_name}


func _load_fields(d: Dictionary) -> void:
	rename(str(d.get("name", "")))


func stopgap_model() -> Node3D:
	var root := Node3D.new()
	var mast := CylinderMesh.new()
	mast.top_radius = 0.06
	mast.bottom_radius = 0.18
	mast.height = 1.3
	_part(root, mast, MAST, Vector3(0, 0.65, 0))
	var lamp := SphereMesh.new()
	lamp.radius = 0.16
	lamp.height = 0.32
	_part(root, lamp, LIGHT, Vector3(0, 1.42, 0), true)
	return root
