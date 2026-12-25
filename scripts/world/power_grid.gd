class_name PowerGrid
extends RefCounted
## The colony's power networks. Buildings join a network by standing at most one tile apart, by standing within reach of a
## power pole, or by standing within reach of the crash pod (a free hub). Each network runs its own
## supply, demand, battery and `ratio`. The aggregate fields (`supply`, `demand`, `capacity`, `ratio`)
## sum or take the worst of the networks that can run, for the HUD, goals and shortage hints.
## While `legacy_shared_grid` is set (old saves) every building shares one network, as before poles existed.

## One connected group of buildings.
class Net extends RefCounted:
	var members: Array = []
	# The members `_update_net` asks every frame, picked out once: most of a big colony makes and draws nothing.
	var sources: Array[Building] = []
	var users: Array[Building] = []
	var batteries: Array = []
	var supply := 0.0
	var demand := 0.0
	var capacity := 0.0
	var stored := 0.0
	var ratio := 1.0
	var spare := 0.0  # supply nothing uses: above 0 only while the batteries are full
	var has_source := false  # at least one producer or battery: without one the machines are "unlinked"
	var linked := true  # false for a network with no source (its consumers show "No power link")
	var consumers := 0

const AUTO_LINK := 2  # footprint distance that joins by itself: 1 is touching, 2 leaves one empty tile
const NO_POWER_HINT := "No power: place it next to a powered structure, or run a cable"

## Tests set this so worlds made after it start on the old single shared grid.
static var new_world_legacy := false

var supply := 0.0
var demand := 0.0
var capacity := 0.0
var ratio := 1.0
var legacy_shared_grid := new_world_legacy
## While true, `rebuild` does nothing (a restore places many buildings, then rebuilds once).
var defer := false
var nets: Array[Net] = []
var unlinked := 0  # consumers that are in a network with no source
var _net_of := {}  # Building -> Net
var _all := []  # the buildings the networks were built from
var _batteries: Array = []

## Total stored power. Setting it spreads the charge over the batteries by capacity.
var stored: float:
	get:
		var total := 0.0
		for b in _batteries:
			total += b.charge
		return total
	set(v):
		var cap := 0.0
		for b in _batteries:
			cap += b.battery_capacity()
		for b in _batteries:
			b.charge = clampf(v * b.battery_capacity() / cap, 0.0, b.battery_capacity()) if cap > 0.0 else 0.0


## Gap in cells between two footprints along one axis: 1 when they touch, 0 never (they cannot overlap).
static func _gap(a_start: int, a_len: int, b_start: int, b_len: int) -> int:
	return maxi(0, maxi(b_start - (a_start + a_len - 1), a_start - (b_start + b_len - 1)))


## Chebyshev distance in cells between the footprints of two buildings (1 when they touch).
static func cell_distance(a: Building, b: Building) -> int:
	return maxi(_gap(a.cell.x, a.size.x, b.cell.x, b.size.x), _gap(a.cell.y, a.size.y, b.cell.y, b.size.y))


## Do two buildings share a network? At most one empty tile apart, or within the reach of a pole or the pod.
static func connects(a: Building, b: Building) -> bool:
	return _connects(a.id, a.cell, a.size, b.id, b.cell, b.size)


static func _connects(id_a: String, cell_a: Vector2i, size_a: Vector2i, id_b: String, cell_b: Vector2i, size_b: Vector2i) -> bool:
	var gx := _gap(cell_a.x, size_a.x, cell_b.x, size_b.x)
	var gy := _gap(cell_a.y, size_a.y, cell_b.y, size_b.y)
	var d := maxi(gx, gy)
	if d <= AUTO_LINK:
		return true
	var la := Buildings.power_link_of(id_a)
	var lb := Buildings.power_link_of(id_b)
	if la > 0 and lb > 0:
		return d <= maxi(la, lb)
	if la > 0:
		return d <= Buildings.power_reach_of(id_a)
	if lb > 0:
		return d <= Buildings.power_reach_of(id_b)
	return false


## `connects` for two buildings that do not stand yet.
static func would_connect(id_a: String, cell_a: Vector2i, rot_a: int, id_b: String, cell_b: Vector2i, rot_b: int) -> bool:
	return _connects(id_a, cell_a, Buildings.size_of(id_a, rot_a), id_b, cell_b, Buildings.size_of(id_b, rot_b))


## What placing `id` at `anchor` would join: {"links": the buildings it would connect to, "hint": what is
## missing ("" when fine or when the building does not use the grid)}. For the build ghost.
func preview(id: String, anchor: Vector2i, rot: int) -> Dictionary:
	var uses: bool = Buildings.def(id).get("power", 0) > 0
	if not uses and Buildings.power_link_of(id) == 0:
		return {"links": [], "hint": ""}
	var size := Buildings.size_of(id, rot)
	var links: Array[Building] = []
	var powered := legacy_shared_grid
	for b: Building in _all:
		if _connects(id, anchor, size, b.id, b.cell, b.size):
			links.append(b)
			powered = powered or is_linked(b)
	var hint := ""
	if uses and not powered:
		hint = NO_POWER_HINT
	return {"links": links, "hint": hint}


## Would `id` placed at `anchor` be on a network at once: within reach of a pole or the pod, or a tile
## from a linked building? A pole counts even before anything feeds it. Always true on the old shared grid.
func would_join(id: String, anchor: Vector2i, rot: int) -> bool:
	if legacy_shared_grid:
		return true
	var size := Buildings.size_of(id, rot)
	return _all.any(func(b: Building) -> bool:
		return (Buildings.power_link_of(b.id) > 0 or is_linked(b)) and _connects(id, anchor, size, b.id, b.cell, b.size))


## Works out which buildings share a network (union-find). Call after any building is placed or removed.
func rebuild(buildings: Array) -> void:
	if defer:
		return
	_all = buildings.duplicate()
	var n := _all.size()
	var parent: Array[int] = []
	parent.resize(n)
	for i in n:
		parent[i] = i
	if legacy_shared_grid:
		for i in n:
			parent[i] = 0
	else:
		var at := {}
		for i in n:
			for c: Vector2i in _all[i].cells():
				at[c] = i
		for i in n:
			_join_neighbours(parent, at, i)
			if Buildings.power_link_of(_all[i].id) > 0:
				_join_hub(parent, at, i)
	var by_root := {}
	nets.clear()
	_net_of.clear()
	_batteries.clear()
	for i in n:
		var root := _find(parent, i)
		if not by_root.has(root):
			var fresh := Net.new()
			by_root[root] = fresh
			nets.append(fresh)
		var net: Net = by_root[root]
		net.members.append(_all[i])
		_net_of[_all[i]] = net
		var b = _all[i]
		if b.battery_capacity() > 0.0:
			net.batteries.append(b)
			_batteries.append(b)
		if b.is_power_source():
			net.has_source = true
			net.sources.append(b)
		if b.uses_power():
			net.users.append(b)
	for net in nets:
		net.linked = legacy_shared_grid or net.has_source
	_refresh_totals()


## Joins building `i` of `_all` to those at most AUTO_LINK away to its right or below it; the ones on its left and above it
## find it the same way. `at` is cell -> index.
func _join_neighbours(parent: Array[int], at: Dictionary, i: int) -> void:
	var b: Building = _all[i]
	var end := b.cell + b.size
	for y in range(b.cell.y, end.y + AUTO_LINK):
		for x in range(end.x if y < end.y else b.cell.x - AUTO_LINK, end.x + AUTO_LINK):
			var j: int = at.get(Vector2i(x, y), -1)
			if j >= 0:
				_union(parent, i, j)


## Joins hub `i` of `_all` (a pole or the pod) to every building in its reach and every hub in its longer link range. The
## same pairs as `connects`, but found by the cells round the hub (`at`: cell -> index): with sixty poles in a base of
## 1,000 buildings, asking `connects` about every building took some 150 ms.
func _join_hub(parent: Array[int], at: Dictionary, i: int) -> void:
	var hub: Building = _all[i]
	var footprint := Rect2i(hub.cell, hub.size)
	var reach := footprint.grow(Buildings.power_reach_of(hub.id))
	var link := footprint.grow(Buildings.power_link_of(hub.id))
	for y in range(link.position.y, link.end.y):
		for x in range(link.position.x, link.end.x):
			var c := Vector2i(x, y)
			var j: int = at.get(c, -1)
			if j >= 0 and j != i and (reach.has_point(c) or Buildings.power_link_of(_all[j].id) > 0):
				_union(parent, i, j)


static func _find(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: Array[int], a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)


func net_of(b: Building) -> Net:
	return _net_of.get(b)


## 0..1: how fast `b` runs. A consumer outside any network with a source gets 0.
func ratio_of(b: Building) -> float:
	if legacy_shared_grid:
		return ratio
	var net := net_of(b)
	if net == null or not net.linked:
		return 0.0
	return net.ratio


## Power `b`'s network makes that no machine draws and no battery still needs.
func spare_of(b: Building) -> float:
	var net := net_of(b)
	return net.spare if net != null and net.linked else 0.0


## Is `b` connected to a network with a source? Always true on the old shared grid.
func is_linked(b: Building) -> bool:
	if legacy_shared_grid:
		return true
	var net := net_of(b)
	return net != null and net.linked


func update(buildings: Array, dt: float) -> void:
	if buildings.size() != _all.size() or (buildings.size() > 0 and _net_of.get(buildings[0]) == null):
		rebuild(buildings)
	for net in nets:
		_update_net(net, dt)
	_refresh_totals()


func _update_net(net: Net, dt: float) -> void:
	net.supply = 0.0
	net.demand = 0.0
	net.capacity = 0.0
	net.consumers = 0
	net.stored = 0.0
	net.spare = 0.0
	for b in net.sources:
		net.supply += b.power_output()
	for b in net.users:
		var use := b.power_use()
		net.demand += use
		if use > 0.0:
			net.consumers += 1
	for b in net.batteries:
		net.capacity += b.battery_capacity()
		net.stored += b.charge
	if not net.linked:
		net.ratio = 0.0
		return
	net.stored = minf(net.stored, net.capacity)
	if net.capacity > 0.0:  # an aurora night tops the batteries up a little
		net.stored = minf(net.capacity, net.stored + net.capacity * Weather.trickle_now() * dt)
	var surplus := net.supply - net.demand
	if surplus >= 0.0:
		net.ratio = 1.0
		net.stored = minf(net.capacity, net.stored + surplus * dt)
	else:
		var need := -surplus * dt
		var from_battery := minf(net.stored, need)
		net.stored -= from_battery
		if dt > 0.0:
			net.ratio = clampf((net.supply * dt + from_battery) / (net.demand * dt), 0.0, 1.0)
		elif net.stored <= 0.0:
			net.ratio = clampf(net.supply / net.demand, 0.0, 1.0)  # paused: show what it would be
	net.spare = _spare_from(net)
	_spread_charge(net)


## A battery that is short of full takes the whole surplus, so nothing is spare until then.
static func _spare_from(net: Net) -> float:
	return maxf(0.0, net.supply - net.demand) if is_equal_approx(net.stored, net.capacity) else 0.0


## Spreads a network's charge over its batteries for display.
static func _spread_charge(net: Net) -> void:
	for b in net.batteries:
		b.charge = net.stored * b.battery_capacity() / net.capacity


## The ratio of a network with no supply, demand or charge.
static func _empty_ratio(net: Net) -> float:
	return 1.0 if net.linked else 0.0


## What the networks hold, for a co-op client: [a member's anchor cell, supply, demand, stored, ratio] for each one
## with anything to show. `mirror` gives a network that is left out nothing and `_empty_ratio`.
func numbers() -> Array:
	var out := []
	for net in nets:
		if [net.supply, net.demand, net.stored, net.ratio] != [0.0, 0.0, 0.0, _empty_ratio(net)]:
			out.append([net.members[0].cell, net.supply, net.demand, net.stored, net.ratio])
	return out


## A co-op client: takes the host's `numbers` for `buildings` instead of working them out.
func mirror(buildings: Array, legacy: bool, rows: Array) -> void:
	legacy_shared_grid = legacy
	rebuild(buildings)
	var net_at := {}  # anchor cell -> Net
	for net in nets:
		net.ratio = _empty_ratio(net)
		for b: Building in net.members:
			net_at[b.cell] = net
			net.capacity += b.battery_capacity()
			if b.power_use() > 0.0:
				net.consumers += 1
	for row: Array in rows:
		var net: Net = net_at.get(row[0])
		if net != null:
			net.supply = row[1]
			net.demand = row[2]
			net.stored = row[3]
			net.ratio = row[4]
	for net in nets:
		net.spare = _spare_from(net)
		_spread_charge(net)
	_refresh_totals()


## The colony-wide numbers: networks that can run add up, the worst busy network sets `ratio`.
func _refresh_totals() -> void:
	supply = 0.0
	demand = 0.0
	capacity = 0.0
	unlinked = 0
	var worst := 1.0
	for net in nets:
		if not net.linked:
			unlinked += net.consumers
			continue
		supply += net.supply
		demand += net.demand
		capacity += net.capacity
		if net.demand > 0.0:
			worst = minf(worst, net.ratio)
	ratio = worst


## What to build when the grid cannot carry its load and has no battery to lean on ("" when it is fine).
func shortage_hint(daylight: bool) -> String:
	if capacity > 0.0 or demand <= supply:
		return ""
	if daylight:
		return InputSetup.with_keys("Power is short, machines run slower. Add solar panels ({build}, Power).")
	return InputSetup.with_keys("Power is short tonight. Add a battery or burner generator ({build}, Power).")


## The HUD line: the network `focus` belongs to (the building under the cursor), else the whole colony.
func summary(focus: Building = null) -> String:
	var net := net_of(focus) if focus != null and not legacy_shared_grid else null
	var s: String
	if net != null and net.linked:
		s = "Power %d / %d" % [roundi(net.supply), roundi(net.demand)]
		if net.capacity > 0.0:
			s += "   Battery %d / %d" % [roundi(net.stored), roundi(net.capacity)]
	else:
		s = "Power %d / %d" % [roundi(supply), roundi(demand)]
		if capacity > 0.0:
			s += "   Battery %d / %d" % [roundi(stored), roundi(capacity)]
	var sky := Weather.solar_mult_now()
	if sky < 0.99:
		s += "   Solar %d%%" % roundi(sky * 100.0)
	if unlinked > 0:
		s += "   %d unlinked" % unlinked
	return s
