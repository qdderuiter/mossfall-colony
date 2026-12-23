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
## `_matches` tests), cooldown (game seconds the condition must hold before the alert shows, so a
## flickering machine stays quiet), glyph (one letter on the icon), ranked by the table order.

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

var hits: Array[Dictionary] = []  # {id, key, px}: alerts that held long enough, in table order
var _since := {}  # key -> game time the condition was first seen


## Rescans `world` at game time `now` (seconds).
func update(world: World, now: float) -> void:
	var seen := {}
	var fresh: Array[Dictionary] = []
	for id: String in ALERTS:
		if id in GameSettings.muted_alerts:
			continue
		for hit in _scan(id, world):
			var key: String = hit.key
			seen[key] = true
			if not _since.has(key):
				_since[key] = now
			if now - float(_since[key]) >= float(ALERTS[id].cooldown):
				fresh.append(hit)
	for key: String in _since.keys():
		if not seen.has(key):
			_since.erase(key)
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


## Every place `id` fires right now: [{id, key, px}].
func _scan(id: String, world: World) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var check: String = ALERTS[id].check
	if check == "storm_warning":
		var w := Weather.warning(Weather.world_seed, GameClock.absolute_hours())
		if not w.is_empty() and not Weather.EVENTS[w.id].good:
			found.append({"id": id, "key": id, "px": NO_TARGET})
		return found
	for b: Building in world.buildings.values():
		if _matches(check, b, world):
			found.append({"id": id, "key": "%s@%d,%d" % [id, b.cell.x, b.cell.y], "px": b.global_position})
	return found


static func _matches(check: String, b: Building, world: World) -> bool:
	match check:
		"drill_full":
			return b is Drill and b.is_full()
		"machine_idle":
			return b is Machine and b.recipe != "" and not b.has_inputs()
		"storage_full":
			return b.is_storage() and not b is Machine and _is_full(b.storage)
		"route_blocked":
			return b is Depot and world.haul.is_home(b as Depot) and world.haul.is_blocked(b as Depot)
		"pantry_empty":
			return b is Habitat and not b.residents.is_empty() and b.pantry <= 0
		"battery_empty":
			return b.battery_capacity() > 0.0 and world.power.stored <= EMPTY_CHARGE \
				and GameClock.daylight() < DUSK_BELOW
	return false


## True when every slot holds a full stack (nothing more fits).
static func _is_full(inv: Inventory) -> bool:
	for s in inv.slots:
		if s == null or s.count < Inventory.STACK_MAX:
			return false
	return true
