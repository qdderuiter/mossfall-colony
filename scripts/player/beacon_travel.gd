class_name BeaconTravel
extends RefCounted
## One player's beacon trip: the fade out, the jump at its darkest point, the fade in and the cooldown.
## Power cells are paid at the jump, so an interrupted trip costs nothing.

signal arrived  # the player was just moved (camera snap, sound and VFX hook)

const DURATION := 1.5  # seconds for the whole trip, fade included
const COOLDOWN := 20.0  # game seconds after a jump before the next trip
const CELLS_PER_POWER_CELL := 40.0
const FUEL := "power_cell"
const NO_POWER := "No power there"
const TOO_FEW := "Not enough cells"
const NO_ROOM := "No room to arrive there"
## Where the player lands around the destination, first free one wins.
const LANDING: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP,
	Vector2i(-1, 1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1)]

var cooldown_left := 0.0
var _from: Beacon
var _to: Beacon
var _elapsed := 0.0
var _jumped := false


static func distance(from: Beacon, to: Beacon) -> int:
	return roundi(Vector2(to.cell - from.cell).length())


## Power cells for a trip: one per started 40 cells (40 -> 1, 41 -> 2).
static func cost(from: Beacon, to: Beacon) -> int:
	return maxi(1, ceili(distance(from, to) / CELLS_PER_POWER_CELL))


func is_active() -> bool:
	return _to != null


## 0 clear .. 1 fully dark, for the screen fade.
func fade_alpha() -> float:
	return 1.0 - absf(_elapsed / DURATION * 2.0 - 1.0) if is_active() else 0.0


## Starts a trip and returns the message to show.
func start(player: Player, from: Beacon, to: Beacon) -> String:
	var refusal := why(player, from, to)
	if refusal != "":
		return refusal
	_from = from
	_to = to
	_elapsed = 0.0
	_jumped = false
	return "Travelling to %s" % to.beacon_name


## Why `player` cannot travel from `from` to `to` now, "" when they can.
func why(player: Player, from: Beacon, to: Beacon) -> String:
	return recharging_text() if cooldown_left > 0.0 else _refusal(player, from, to)


## "" once the last trip has worn off.
func recharging_text() -> String:
	return "Recharging, %d s" % ceili(cooldown_left) if cooldown_left > 0.0 else ""


func stop() -> void:
	_from = null
	_to = null
	_elapsed = 0.0


## Real seconds move the fade (pause freezes it, game speed does not); the cooldown runs in game time.
func tick(player: Player, delta: float) -> void:
	cooldown_left = maxf(cooldown_left - GameClock.scaled(delta), 0.0)
	if not is_active() or GameClock.speed() <= 0.0:
		return
	_elapsed += delta
	if not _jumped and _elapsed >= DURATION / 2.0:
		_jump(player)
	if _elapsed >= DURATION:
		stop()


func _jump(player: Player) -> void:
	if not is_instance_valid(_from) or not is_instance_valid(_to):
		player.message.emit("The beacon is gone")
		stop()
		return
	var refusal := _refusal(player, _from, _to)
	if refusal != "":
		player.message.emit(refusal)
		stop()
		return
	player.inventory.remove(FUEL, cost(_from, _to))
	player.global_position = player.world.center_of(_landing(player.world, _to))
	cooldown_left = COOLDOWN
	_jumped = true
	arrived.emit()


func _refusal(player: Player, from: Beacon, to: Beacon) -> String:
	if not to.world.power.is_linked(to):
		return NO_POWER
	if player.inventory.count(FUEL) < cost(from, to):
		return TOO_FEW
	if _landing(player.world, to) == Player.NO_CELL:
		return NO_ROOM
	return ""


static func _landing(world: World, to: Beacon) -> Vector2i:
	return landing_beside(world, to.cells())


## A free cell next to a building that stands on `footprint`, NO_CELL when it is boxed in.
static func landing_beside(world: World, footprint: Array[Vector2i]) -> Vector2i:
	for step in LANDING:
		for cell in footprint:
			var c := cell + step
			if world.gen.in_bounds(c) and not world.is_water(c) and world.building_at(c) == null \
					and not world.gen.deposits.has(c):
				return c
	return Player.NO_CELL
