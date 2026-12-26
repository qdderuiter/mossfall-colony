class_name Beacon
extends Building
## Waypoint beacon: a named travel point. Use opens its panel (BeaconScreen), which lists the other beacons.
## The travel rules live in BeaconTravel. Art is a stopgap built in code until the set A model is in.

const NAME_PREFIX := "Beacon"
const MAST := Color(0.55, 0.60, 0.66)
const LIGHT := Color(0.45, 0.90, 0.95)

var beacon_name := ""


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


func can_name() -> bool:
	return true


func given_name() -> String:
	return beacon_name


## A beacon always has a name, so an empty one is ignored.
func set_given_name(text: String) -> void:
	var cleaned := clean_name(text)
	if cleaned != "":
		beacon_name = cleaned


func destinations() -> Array[Beacon]:
	var out := Beacon.all(world)
	out.erase(self)
	return out


func display_name() -> String:
	return beacon_name


func status_text() -> String:
	return "" if world.power.is_linked(self) else NO_LINK_TEXT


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
