class_name Prediction
extends RefCounted
## Online co-op (#598, docs/plan-online-coop.md): a client walks its own colonist at once, by the same rules as the host,
## and then keeps to where the host has it. Every message about held keys carries the client's physics tick, and every
## mover message tells it which of those ticks the host's position belongs to (`Follower`). What was predicted for that
## tick is compared with it, so the time a message is under way is not taken for a mistake.
## Movement only: mining, building and items stay with the host.

const KEPT_TICKS := 120  # two seconds of past positions, more than any round trip that can still be played with
const EASE_SECONDS := 0.1
const SNAP_PX := 32.0  # the colonist jumps over a gap this wide (a beacon) and glides over a smaller one
const IGNORED_PX := 0.5  # a position travels in quarter px, and the two sides may rest a hair apart against a wall
const TURN := 0.2  # a change of the direction (length 0..1) the other side has to hear of at once

var can_walk := true  # false while the host has the colonist travelling, asleep or seated
var _colonist: Player
var _ticks: Array[int] = []  # the last KEPT_TICKS physics ticks, oldest first
var _spots: Array[Vector2] = []  # where the colonist was after each, with every correction so far
var _owed := Vector2.ZERO  # what is left of the corrections, on its way into the colonist's position
var _owed_seconds := 0.0  # time left for that
var _steered := -1  # the last tick in which the player walked or aimed


## Host: which tick of its own machine a client's colonist has got to here.
class Follower:
	const SLACK_TICKS := 6  # a message this much early or late is the network's doing, not a machine that hung
	const LIVE_TICKS := 30  # the host drops held keys after Player.REMOTE_TIMEOUT, at 60 ticks a second

	var _offset := 0  # the client's tick minus this machine's
	var _heard := 0  # the client's tick in the last message
	var _direction := Vector2.ZERO
	var _held := 0

	## The client held `direction` and `held` at its tick `tick`; the colonist's next step here is that one.
	## While it walks on the same way it does not matter when a message comes in, so that says nothing about the offset.
	func hear(tick: int, direction: Vector2, held: int) -> void:
		var offset := tick - 1 - Engine.get_physics_frames()
		if Prediction.is_turn(_direction, direction) or held != _held or absi(offset - _offset) > SLACK_TICKS:
			_offset = offset
		_heard = tick
		_direction = direction
		_held = held

	## The client's tick that the colonist's position belongs to now.
	func tick() -> int:
		return mini(_offset + Engine.get_physics_frames(), _heard + LIVE_TICKS)

	## True until a moment after the client's last message.
	func is_live() -> bool:
		return _offset + Engine.get_physics_frames() < _heard + LIVE_TICKS


## Is going from direction `from` to `to` a start, a stop or a real turn?
static func is_turn(from: Vector2, to: Vector2) -> bool:
	return (from == Vector2.ZERO) != (to == Vector2.ZERO) or from.distance_to(to) > TURN


## Remembers where `colonist` is after this physics tick; `is_steering`: its player walked or aimed in it.
func note(colonist: Player, is_steering: bool) -> void:
	_colonist = colonist
	_ticks.append(Engine.get_physics_frames())
	_spots.append(colonist.global_position + _owed)
	if _ticks.size() > KEPT_TICKS:
		_ticks.pop_front()
		_spots.pop_front()
	if is_steering:
		_steered = _ticks.back()


## Has the host seen everything the player steered? Then the way it has the colonist facing is the right one.
func is_caught_up(tick: int) -> bool:
	return tick > _steered


## The host had the colonist at `at` after this side's tick `tick`.
func correct(tick: int, at: Vector2) -> void:
	if _spots.is_empty():
		return
	var gap := at - _spot_at(tick)
	if gap.length() < IGNORED_PX:
		return
	for i in _spots.size():
		_spots[i] += gap
	_owed += gap
	_owed_seconds = EASE_SECONDS
	if _owed.length() >= SNAP_PX:
		settle(EASE_SECONDS)


## Moves the colonist by the share of the correction that belongs to the next `delta` seconds.
func settle(delta: float) -> void:
	if _owed_seconds <= 0.0 or not is_instance_valid(_colonist):
		return
	var step := _owed * minf(delta / _owed_seconds, 1.0)
	_owed -= step
	_owed_seconds -= delta
	# At rest a correction may cross a corner, and a wide one is a jump. Walking, it must not push into what stops the walk.
	if _colonist.velocity == Vector2.ZERO or step.length() >= SNAP_PX:
		_colonist.global_position += step
		return
	var hit := _colonist.move_and_collide(step)
	if hit != null:
		for i in _spots.size():
			_spots[i] -= hit.get_remainder()  # or the next message would take the blocked part for applied


## The predicted position for `tick`: the newest one that is not later, else the oldest there is.
func _spot_at(tick: int) -> Vector2:
	for i in range(_ticks.size() - 1, -1, -1):
		if _ticks[i] <= tick:
			return _spots[i]
	return _spots[0]
