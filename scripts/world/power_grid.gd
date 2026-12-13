class_name PowerGrid
extends RefCounted
## One shared power network for the whole colony (no wires in the prototype).
## Producers add power, batteries soak up the surplus and cover shortfalls,
## and every consumer runs at `ratio` of full speed.

var supply := 0.0
var demand := 0.0
var stored := 0.0
var capacity := 0.0
var ratio := 1.0


func update(buildings: Array, dt: float) -> void:
	supply = 0.0
	demand = 0.0
	capacity = 0.0
	var batteries: Array = []
	for b in buildings:
		supply += b.power_output()
		demand += b.power_use()
		var size: float = b.battery_capacity()
		if size > 0.0:
			capacity += size
			batteries.append(b)
	stored = min(stored, capacity)
	if capacity > 0.0:  # an aurora night tops the batteries up a little
		stored = min(capacity, stored + capacity * Weather.trickle_now() * dt)
	var net := supply - demand
	if net >= 0.0:
		ratio = 1.0
		stored = min(capacity, stored + net * dt)
	else:
		var need := -net * dt
		var from_battery: float = min(stored, need)
		stored -= from_battery
		if dt > 0.0:
			ratio = clamp((supply * dt + from_battery) / (demand * dt), 0.0, 1.0)
		elif stored <= 0.0:
			ratio = clamp(supply / demand, 0.0, 1.0)  # paused: show what it would be
	# Spread the charge over batteries for display.
	for b in batteries:
		b.charge = stored * b.battery_capacity() / capacity


func summary() -> String:
	var s := "Power %d / %d" % [roundi(supply), roundi(demand)]
	if capacity > 0.0:
		s += "   Battery %d / %d" % [roundi(stored), roundi(capacity)]
	var sky := Weather.solar_mult_now()
	if sky < 0.99:
		s += "   Solar %d%%" % roundi(sky * 100.0)
	return s
