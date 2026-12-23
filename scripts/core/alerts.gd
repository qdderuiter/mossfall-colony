class_name Alerts
extends RefCounted
## The colony alerts: a table of calm "look here" conditions (a drill is full, the pantry is empty ...)
## and the board that watches them. `update(world, now)` finds every building that matches an alert,
## keeps a hit only after it held for the alert's `cooldown`, and drops it as soon as it clears.
## `groups()` folds hits of one type into a single row ("3 drills full"). Pure logic, no drawing: the
## strip in `scripts/ui/alert_strip.gd` shows it. Alerts for the power link (#173) and a settler waiting
## to be accepted (#175) are added to ALERTS when those features exist.
##
## Row: short (the name in Settings), text (`%d` is the count, `text_one` the singular), severity (info or warn), check (what
## `_matches` tests; `_checks_of` says for which buildings), cooldown (game seconds the condition must hold before the
## alert shows, so a flickering machine stays quiet), glyph (one letter on the icon), ranked by the table order.

const ALERTS := {
	"drill_full": {"short": "Drill full", "text_one": "A drill is full", "text": "%d drills full", "severity": "warn", "check": "drill_full",
		"cooldown": 0.0, "glyph": "D"},
	"machine_idle": {"short": "Machine idle", "text_one": "A machine has no input", "text": "%d machines have no input", "severity": "info",
		"check": "machine_idle", "cooldown": 1.0, "glyph": "M"},
	"storage_full": {"short": "Storage full", "text_one": "A crate or silo is full", "text": "%d crates or silos full", "severity": "warn",
		"check": "storage_full", "cooldown": 0.0, "glyph": "S"},
	"route_blocked": {"short": "Truck route blocked", "text_one": "A truck route is blocked", "text": "%d truck routes blocked", "severity": "warn",
		"check": "route_blocked", "cooldown": 0.0, "glyph": "T"},
	"pantry_empty": {"short": "Pantry empty", "text_one": "A pantry is empty", "text": "%d pantries empty", "severity": "warn",
		"check": "pantry_empty", "cooldown": 0.0, "glyph": "P"},
	"battery_empty": {"short": "Battery empty", "text_one": "The battery is empty at dusk", "text": "%d batteries empty at dusk", "severity": "warn",
		"check": "battery_empty", "cooldown": 1.0, "glyph": "B"},
	"storm_warning": {"short": "Storm warning", "text_one": "A dust storm is coming", "text": "%d dust storms are coming", "severity": "info",
		"check": "storm_warning", "cooldown": 0.0, "glyph": "~"},
}

const MAX_SHOWN := 6  # icons on screen; the rest fold into a "+N" chip
const DUSK_BELOW := 0.5  # daylight under which an empty battery is worth a word
const EMPTY_CHARGE := 0.5  # stored power at or under which a battery counts as empty
const NO_TARGET := Vector2(INF, INF)  # an alert with nothing to look at (the storm)

static var _checks_by_building := {}  # building id -> the checks its kind can match, filled by `_checks_of`

var hits: Array[Dictionary] = []  # {id, px}: alerts that held long enough, in table order
var _since := {}  # alert id -> {cell: game time the condition was first seen there}


## Rescans `world` at game time `now` (seconds).
func update(world: World, now: float) -> void:
	var places := _scan(world)
	var since := {}
	var fresh: Array[Dictionary] = []
	for id: String in ALERTS:
		if id in GameSettings.muted_alerts:
			continue
		var cooldown := float(ALERTS[id].cooldown)
		var before: Dictionary = _since.get(id, {})
		var first_seen := {}
		var found: Dictionary = places[ALERTS[id].check]
		for cell: Vector2i in found:
			var seen_at: float = before.get(cell, now)
			first_seen[cell] = seen_at
			if now - seen_at >= cooldown:
				fresh.append({"id": id, "px": found[cell]})
		since[id] = first_seen
	_since = since
	hits = fresh


## Rows for the strip: {id, text, severity, glyph, count, targets: Array[Vector2]}, at most
## MAX_SHOWN of them. `hidden` (from the last call) is how many more rows did not fit.
func groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_id := {}
	for hit in hits:
		var id: String = hit.id
		if not by_id.has(id):
			var row: Dictionary = ALERTS[id]
			var g := {"id": id, "severity": row.severity, "glyph": row.glyph, "count": 0, "targets": [] as Array[Vector2]}
			by_id[id] = g
			out.append(g)
		by_id[id].count += 1
		if hit.px != NO_TARGET:
			by_id[id].targets.append(hit.px)
	for g in out:
		g["text"] = text_of(g.id, g.count)
	return out


## The icons to draw (at most MAX_SHOWN) and how many rows the "+N" chip stands for.
func shown(limit := MAX_SHOWN) -> Dictionary:
	var all := groups()
	var rows: Array[Dictionary] = []
	for i in mini(all.size(), limit):
		rows.append(all[i])
	return {"rows": rows, "more": maxi(all.size() - limit, 0)}


static func text_of(id: String, count: int) -> String:
	var row: Dictionary = ALERTS[id]
	return row.text_one if count == 1 else row.text % count


## Every place that matches right now: {check: {cell: px}}. One pass over the buildings, looking only at the
## checks that fit each one: this runs ten times a second, and most of a big base is cable, poles and panels.
static func _scan(world: World) -> Dictionary:
	var found := {}
	for id: String in ALERTS:
		found[ALERTS[id].check] = {}
	var storm := Weather.warning(Weather.world_seed, GameClock.absolute_hours())
	if not storm.is_empty() and not Weather.EVENTS[storm.id].good:
		found.storm_warning[Vector2i.ZERO] = NO_TARGET
	for b: Building in world.buildings.values():
		for check: String in _checks_of(b):
			if _matches(check, b, world):
				found[check][b.cell] = b.global_position
	return found


## The checks a building of this kind can ever match; `_matches` then looks at the state it is in now.
static func _checks_of(b: Building) -> Array[String]:
	if _checks_by_building.has(b.id):
		return _checks_by_building[b.id]
	var checks: Array[String] = []
	if b is Drill:
		checks.append("drill_full")
	if b is Machine:
		checks.append("machine_idle")
	if b.is_storage() and not b is Machine:
		checks.append("storage_full")
	if b is Depot:
		checks.append("route_blocked")
	if b is Habitat:
		checks.append("pantry_empty")
	if b.battery_capacity() > 0.0:
		checks.append("battery_empty")
	_checks_by_building[b.id] = checks
	return checks


## Does `b` match `check` right now? Only for the checks `_checks_of` lists for it.
static func _matches(check: String, b: Building, world: World) -> bool:
	match check:
		"drill_full":
			return (b as Drill).is_full()
		"machine_idle":
			return b.recipe != "" and not (b as Machine).has_inputs()
		"storage_full":
			return _is_full(b.storage)
		"route_blocked":
			return world.haul.is_home(b as Depot) and world.haul.is_blocked(b as Depot)
		"pantry_empty":
			return not b.residents.is_empty() and b.pantry <= 0
		"battery_empty":
			return world.power.stored <= EMPTY_CHARGE and GameClock.daylight() < DUSK_BELOW
	return false


## True when every slot holds a full stack (nothing more fits).
static func _is_full(inv: Inventory) -> bool:
	for s in inv.slots:
		if s == null or s.count < Inventory.STACK_MAX:
			return false
	return true
