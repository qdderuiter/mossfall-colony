class_name SignalSpire
extends Building
## The colony's goal: a broken 3x3 spire that stands by the crash pod from the start (#854). Once its base is repaired
## it collects six kinds of parts, charges for two game days and then sends the signal ("more settlers are on their
## way"). There is only one, and it stays where it is.

## The base was repaired or a part went in: the model has something new to show.
signal parts_changed

const ID := "signal_spire"
const NEEDS := {"frame": 10, "circuit": 6, "hull_panel": 8, "power_cell": 4, "focus_lens": 2, "isotope_pellet": 3}
const CHARGE_DAYS := 2.0  # game days of charging at full power
const CHARGE_POWER := 20.0  # drawn only while charging
const MAX_BOOST := 1.0  # extra speed from spare power: up to this much on top of 1x
const MESSAGE := "Signal sent. More settlers are on their way."
const RING_SPIN := 1.6  # rad/s while charging
const RING_SPIN_DONE := 0.25  # slow turn once the signal is out
const LENS_IDLE := 0.25  # lens emission multiplier with no charge
const LENS_FULL := 3.5  # and when charged or sent
const NEAREST_RING := 4  # cells from the pod to the spire's middle: leaves two free cells between them
const WALKWAY := 1  # free cells kept between the spire and other buildings when it is put into a colony

var repaired := false  # the base is whole; until then the spire takes no parts
var delivered := {}  # part -> count in the spire
var charge := 0.0  # game seconds charged
var signal_sent := false


## Stands the spire near the crash pod unless one is there already (new runs and saves from before #854): broken, or
## finished when the colony already sent the signal from a spire that was demolished since.
## `keep_free` are cells it must not cover: the players of a save, who are not in the world yet.
static func stand_broken(world: World, keep_free: Array[Vector2i] = []) -> void:
	var pod := world.find_building("crash_pod")
	if world.mirror_mode or pod == null or world.find_building(ID) != null:  # a co-op client gets the host's
		return
	var to_middle := (Buildings.size_of(ID, 0) - Vector2i.ONE) / 2
	for ring in range(NEAREST_RING, world.gen.grid):  # a big colony may only have room far out
		for dy in range(-ring, ring + 1):  # north first, where its height hides nothing of the pod
			for dx in range(-ring, ring + 1):
				var anchor := pod.cell + Vector2i(dx, dy) - to_middle
				if maxi(absi(dx), absi(dy)) == ring and _has_room(world, anchor, keep_free):
					world.place_building(ID, anchor)
					world.first_built.erase(ID)  # settlers talk about it once it is repaired
					if world.colony.signal_sent:
						var spire := world.find_building(ID) as SignalSpire
						spire._load_fields({"delivered": NEEDS, "charge": spire.charge_seconds(), "signal_sent": true})
					return


static func _has_room(world: World, anchor: Vector2i, keep_free: Array[Vector2i]) -> bool:
	if world.placement_error(ID, anchor) != "":
		return false
	for cell in Buildings.footprint(ID, anchor, 0):
		if keep_free.has(cell) or world.roads.has(cell):  # a building on a road stops the trucks
			return false
	var around := Rect2i(anchor, Buildings.size_of(ID, 0)).grow(WALKWAY)
	for y in range(around.position.y, around.end.y):
		for x in range(around.position.x, around.end.x):
			if world.building_at(Vector2i(x, y)) != null:
				return false
	return true


func _save_fields() -> Dictionary:
	return {"repaired": repaired, "delivered": delivered.duplicate(), "charge": charge, "signal_sent": signal_sent}


func _load_fields(d: Dictionary) -> void:
	repaired = bool(d.get("repaired", true))  # saves from before #854 only have spires a player built whole
	delivered = Building.counts_from(d.get("delivered", {}))
	charge = float(d.get("charge", 0.0))
	signal_sent = bool(d.get("signal_sent", false))
	if signal_sent and world != null:
		_announce_signal()
	parts_changed.emit()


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
	if not repaired or signal_sent:
		return ""
	if not is_full():
		return str(remaining().keys()[0])
	return BOLT_SIGN if power_ratio() <= 0.0 else ""


## Charge seconds gained per game second. Spare power equal to CHARGE_POWER doubles it, e.g. 10 spare -> 1.5.
func charge_speed() -> float:
	return power_ratio() * (1.0 + minf(world.power.spare_of(self) / CHARGE_POWER, MAX_BOOST))


## A wreck needs no power, so it does not ask for a link.
func link_text() -> String:
	return super() if repaired else ""


func wants() -> Dictionary:
	return remaining() if repaired else {}


func accepts_delivery(item: String) -> bool:
	return wants().has(item)


func deliver(item: String, amount: int) -> int:
	var left: int = wants().get(item, 0)
	var put := mini(amount, left)
	if put > 0:
		delivered[item] = delivered.get(item, 0) + put
		parts_changed.emit()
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


func _repair_cost() -> Dictionary:
	return Buildings.cost_of(ID)


## Pays for the base from the player's bag, then the colony's crates and silos.
func _repair(player: Player) -> String:
	var short := player.payment.pay_for(self, _repair_cost())
	if short != "":
		return "%s to repair the spire's base" % short
	repaired = true
	world.first_built[ID] = GameClock.absolute_hours()
	parts_changed.emit()
	PlacePulse.spawn(world, self)
	return "Spire base repaired. It takes parts now"


func use_hint(_player: Player) -> String:
	if repaired:
		return ""
	return InputSetup.with_keys("{use}: Repair base, %s" % Buildings.list_text(_repair_cost()))


## Repairs the base of a broken spire, then loads the parts the player carries.
func interact(player: Player) -> String:
	if not repaired:
		return _repair(player)
	var parts: PackedStringArray = []
	for item: String in NEEDS:
		var n := mini(player.inventory.count(item), wants().get(item, 0))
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


## The HUD's line about the long-term goal, e.g. "Signal: 12/33 parts". "" once the signal is out.
func goal_text() -> String:
	if signal_sent:
		return ""
	var text := "Signal: %d/%d parts" % [parts_done(), parts_total()]
	return text + ", charging %d%%" % _charge_percent() if is_full() else text


func _charge_percent() -> int:
	return roundi(100.0 * charge / charge_seconds())


func info_text() -> String:
	if signal_sent:
		return "Signal spire: signal sent"
	if not repaired:
		return "Broken signal spire. Its base needs %s" % Buildings.list_text(_repair_cost())
	if is_full():
		var note := "  [Low power]" if power_ratio() < 0.99 else ""
		var speed := snappedf(charge_speed(), 0.1)  # the precision shown, so "x1.0" never appears
		if speed > 1.0:
			note = " (x%.1f)" % speed
		return "Signal spire: charging %d%%%s" % [_charge_percent(), note]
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
