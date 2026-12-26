class_name SignalSpire
extends Building
## The colony's goal: a 3x3 spire that collects six kinds of parts, charges for two game days
## and then sends the signal ("more settlers are on their way"). Only one can be built.

const NEEDS := {"frame": 10, "circuit": 6, "hull_panel": 8, "power_cell": 4, "focus_lens": 2, "isotope_pellet": 3}
const CHARGE_DAYS := 2.0  # game days of charging at full power
const CHARGE_POWER := 20.0  # drawn only while charging
const MAX_BOOST := 1.0  # extra speed from spare power: up to this much on top of 1x
const MESSAGE := "Signal sent. More settlers are on their way."
const RING_SPIN := 1.6  # rad/s while charging
const RING_SPIN_DONE := 0.25  # slow turn once the signal is out
const LENS_IDLE := 0.25  # lens emission multiplier with no charge
const LENS_FULL := 3.5  # and when charged or sent

var delivered := {}  # part -> count in the spire
var charge := 0.0  # game seconds charged
var signal_sent := false


func _save_fields() -> Dictionary:
	return {"delivered": delivered.duplicate(), "charge": charge, "signal_sent": signal_sent}


func _load_fields(d: Dictionary) -> void:
	delivered = Building.counts_from(d.get("delivered", {}))
	charge = float(d.get("charge", 0.0))
	signal_sent = bool(d.get("signal_sent", false))
	if signal_sent and world != null:
		_announce_signal()


## The colony knows the signal is out, which also unlocks the trade pad.
func _announce_signal() -> void:
	world.colony.signal_sent = true
	world.note_item(Buildings.SIGNAL_SENT)


func charge_seconds() -> float:
	return CHARGE_DAYS * GameClock.day_seconds()


func remaining() -> Dictionary:
	var out := {}
	for item: String in NEEDS:
		var left: int = NEEDS[item] - delivered.get(item, 0)
		if left > 0:
			out[item] = left
	return out


func is_full() -> bool:
	return remaining().is_empty()


func is_charging() -> bool:
	return is_full() and not signal_sent


func power_use() -> float:
	return CHARGE_POWER if is_charging() else 0.0


## What the bottleneck view shows over it (#917): the first part it misses, BOLT_SIGN while it cannot charge,
## else "".
func bottleneck_sign() -> String:
	if signal_sent:
		return ""
	if not is_full():
		return str(remaining().keys()[0])
	return BOLT_SIGN if power_ratio() <= 0.0 else ""


## Charge seconds gained per game second. Spare power equal to CHARGE_POWER doubles it, e.g. 10 spare -> 1.5.
func charge_speed() -> float:
	return power_ratio() * (1.0 + minf(world.power.spare_of(self) / CHARGE_POWER, MAX_BOOST))


func wants() -> Dictionary:
	return remaining()


func accepts_delivery(item: String) -> bool:
	return remaining().has(item)


func deliver(item: String, amount: int) -> int:
	var left: int = remaining().get(item, 0)
	var put := mini(amount, left)
	if put > 0:
		delivered[item] = delivered.get(item, 0) + put
	return amount - put


func _tick(dt: float) -> void:
	if not is_charging():
		return
	charge += dt * charge_speed()
	if charge >= charge_seconds():
		charge = charge_seconds()
		signal_sent = true
		_announce_signal()
		world.goal_event.emit("signal_sent", 1)


func _run_clocks(dt: float) -> void:
	if is_charging():
		charge = minf(charge + dt * charge_speed(), charge_seconds())  # the host says when the signal is out


## Loads the parts the player carries.
func interact(player: Player) -> String:
	var parts: PackedStringArray = []
	for item: String in NEEDS:
		var n := mini(player.inventory.count(item), remaining().get(item, 0))
		if n > 0:
			deliver(item, player.inventory.remove(item, n))
			parts.append("%d %s" % [n, Items.item_name(item)])
	return "Loaded " + ", ".join(parts) if not parts.is_empty() else info_text()


func parts_total() -> int:
	var n := 0
	for item: String in NEEDS:
		n += NEEDS[item]
	return n


func parts_done() -> int:
	return parts_total() - _sum(remaining())


func _sum(d: Dictionary) -> int:
	var n := 0
	for k: String in d:
		n += d[k]
	return n


func info_text() -> String:
	if signal_sent:
		return "Signal spire: signal sent"
	if is_full():
		var note := "  [Low power]" if power_ratio() < 0.99 else ""
		var speed := snappedf(charge_speed(), 0.1)  # the precision shown, so "x1.0" never appears
		if speed > 1.0:
			note = " (x%.1f)" % speed
		return "Signal spire: charging %d%%%s" % [roundi(100.0 * charge / charge_seconds()), note]
	var parts: PackedStringArray = []
	for item: String in remaining():
		parts.append("%d %s" % [remaining()[item], Items.item_name(item)])
	return "Signal spire: %d/%d parts. Needs %s" % [parts_done(), parts_total(), ", ".join(parts)]


## The lens glows brighter as the spire charges and stays lit once the signal is sent.
func emission_scale(mat_name: String) -> float:
	if mat_name != "emit_lens":
		return 1.0
	if signal_sent:
		return LENS_FULL
	return lerpf(LENS_IDLE, LENS_FULL, charge / charge_seconds()) if is_full() else LENS_IDLE


func spin_speed(node_name: String) -> float:
	if node_name != "anim_ring":
		return 0.0
	if signal_sent:
		return RING_SPIN_DONE
	return RING_SPIN * power_ratio() if is_charging() else 0.0
