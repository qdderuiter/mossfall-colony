class_name SkyDrops
extends RefCounted
## What fell from the sky and still lies there to collect (#745): supply crates, star shards and meteor deposits.
## Walking up to a crate or shard opens it; a meteor is mined. Whatever is not collected in time is gone again, and
## nothing here touches a building. `SkyEvents` says where things land and what they hold, `SkyDropsView` draws them.
## A co-op client mirrors the host's list (`mirror`) and decides nothing itself.

## A drop started to fall, or is gone.
signal changed
signal landed(kind: String, cell: Vector2i)
## `opened`: a player collected it; otherwise its time ran out.
signal gone(kind: String, cell: Vector2i, opened: bool)
signal announced(text: String)  # one line for the HUD

const WORLD_PART := {"key": "sky_drops", "setup": [World.Setup.BEFORE_MAP, 70],
	"tick": [World.Tick.EVERYWHERE, 10, World.Clock.REAL],
	"blocks": [50, 40]}
const COLLECT_CELLS := 1.2  # a player this close opens a crate or shard
const STAGGER_SECONDS := 0.8  # real seconds between two shards of one shower
const BLOCKED_HINT := "Collect what fell from the sky first"

var world: World
var drops := {}  # Vector2i cell -> {kind, until: absolute game hour, left: real seconds until it lands}
var fallen := {}  # event id -> start hour of its last run whose drops fell, so a run drops once


func setup(p_world: World) -> void:
	world = p_world


## The things event `id`, which began at hour `salt`, sends down round `centre` start to fall, once per run.
func begin(id: String, salt: int, centre: Vector2i, fits: Callable) -> void:
	if fallen.get(id, -1) == salt:
		return
	fallen[id] = salt
	var meteor_cell: Vector2i = world.falling_meteor().get("cell", Vector2i(-1, -1))
	var open := func(c: Vector2i) -> bool: return c != meteor_cell and fits.call(c)
	var kind: String = SkyEvents.FALLS[id].kind
	var row: Dictionary = SkyEvents.KINDS[kind]
	var cells := SkyEvents.fall_cells(id, world.gen.seed_value, salt, centre, world.gen.is_walkable, open)
	for i in cells.size():
		drops[cells[i]] = {"kind": kind, "until": salt + float(row.hours), "left": float(row.fall) + i * STAGGER_SECONDS}
	if not cells.is_empty():
		changed.emit()


## A meteor deposit landed on `cell`: from now on its time runs.
func track_meteor(cell: Vector2i) -> void:
	drops[cell] = {"kind": SkyEvents.METEOR, "left": 0.0,
		"until": GameClock.absolute_hours() + float(SkyEvents.KINDS[SkyEvents.METEOR].hours)}
	changed.emit()


## True when nothing may be built on `cell` because of a drop. A meteor is a deposit, which has its own rules.
func blocks(cell: Vector2i) -> bool:
	return drops.has(cell) and drops[cell].kind != SkyEvents.METEOR


func build_error(cell: Vector2i, _rule: String) -> String:
	return BLOCKED_HINT if blocks(cell) else ""


## The items the crate or shard at `cell` gives.
func gift_at(cell: Vector2i) -> Array[String]:
	var drop: Dictionary = drops[cell]
	var salt := roundi(float(drop.until) - float(SkyEvents.KINDS[drop.kind].hours))  # the hour its event began
	return SkyEvents.gift(drop.kind, world.gen.seed_value, salt, cell)


## Lets things fall for `delta` real seconds, then hands over what players reached and clears what ran out of time.
func update(delta: float) -> void:
	if drops.is_empty() or GameClock.is_paused():
		return
	for cell: Vector2i in drops.keys():
		var drop: Dictionary = drops[cell]
		if drop.left > 0.0:
			drop.left = maxf(drop.left - delta, 0.0)
			if drop.left <= 0.0:
				_land(drop.kind, cell)
		elif not world.mirror_mode:
			_check(cell, drop)


## Every drop as [x, y, kind, until, left].
func to_save() -> Array:
	return drops.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, drops[c].kind, drops[c].until, drops[c].left])


## Takes over the drops in a save's `weather` part (older saves have none).
func from_save(weather: Dictionary) -> void:
	drops = _read(weather.get("sky_drops", []))
	fallen.clear()
	var saved: Dictionary = weather.get("sky_fallen", {})
	for id: String in saved:
		fallen[id] = int(saved[id])
	changed.emit()


## A client takes the host's list; `opened` are the cells of those a player just collected.
func mirror(rows: Array, opened: Array[Vector2i]) -> void:
	var old := drops
	drops = _read(rows)
	for cell: Vector2i in old:
		if not drops.has(cell):
			_tell_gone(old[cell].kind, cell, cell in opened)
		elif old[cell].left > 0.0 and drops[cell].left <= 0.0:  # it landed on the host first
			_land(drops[cell].kind, cell)
	changed.emit()


func _read(rows: Array) -> Dictionary:
	var out := {}
	for row: Array in rows:
		if SkyEvents.KINDS.has(str(row[2])):
			out[Vector2i(int(row[0]), int(row[1]))] = {"kind": str(row[2]), "until": float(row[3]), "left": float(row[4])}
	return out


func _land(kind: String, cell: Vector2i) -> void:
	landed.emit(kind, cell)
	if kind == SkyEvents.CRATE:
		announced.emit("Supply crate landed %s of the crash pod" % DepositList.bearing_text(world, cell))
	elif kind == SkyEvents.SALVAGE:
		announced.emit("Distress signal %s of the crash pod, until 20:00" % DepositList.bearing_text(world, cell))


func _check(cell: Vector2i, drop: Dictionary) -> void:
	var late := GameClock.absolute_hours() >= float(drop.until)
	if drop.kind == SkyEvents.METEOR:
		if not world.deposit_at(cell).get("meteor", false):  # mined out, or a drill stands on it and keeps it
			_remove(cell, true)
		elif late:
			_remove(cell, false)
			world.crumble_meteor(cell)
	elif late:
		_remove(cell, false)
	elif _player_near(cell):
		_open(cell)


func _player_near(cell: Vector2i) -> bool:
	var at := world.center_of(cell)
	return world.get_tree().get_nodes_in_group("players").any(func(p: Player) -> bool:
		return p.global_position.distance_to(at) <= COLLECT_CELLS * World.TILE)


## The gift pops out as pickups, which fly to whoever has room for them; the rest stays on the ground.
func _open(cell: Vector2i) -> void:
	for item in gift_at(cell):
		world.pop_pickup(item, world.center_of(cell))
	_remove(cell, true)


func _remove(cell: Vector2i, opened: bool) -> void:
	var kind: String = drops[cell].kind
	drops.erase(cell)
	_tell_gone(kind, cell, opened)
	changed.emit()


func _tell_gone(kind: String, cell: Vector2i, opened: bool) -> void:
	gone.emit(kind, cell, opened)
	if kind == SkyEvents.CRATE:
		announced.emit("Supply crate opened!" if opened else "The supply crate is gone")
	elif kind == SkyEvents.SALVAGE:
		announced.emit("Salvage recovered. A last log: " + SkyEvents.lore(world.gen.seed_value, cell) if opened \
			else "The distress signal has gone quiet")
