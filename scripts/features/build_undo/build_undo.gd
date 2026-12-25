class_name BuildUndo
extends RefCounted
## One player's last build step and the way back from it, one step deep. A step is a kind, its entries and the
## world.restore_count it was made in: a loaded save ends it. No entries means there is nothing to undo.

## PLACE entries are {id, anchor, rot}, and a road's also has `money`, the shares it was paid with.
## REMOVE has one entry {id, anchor, rot, money}, and a building's also has `state`, its save data.
## PAINT entries are {cell, id, old, new}, the colours as hex.
enum Kind { PLACE, REMOVE, PAINT }

var player: Player
var _kind := Kind.PLACE
var _entries: Array[Dictionary] = []
var _epoch := 0


func _init(owner: Player) -> void:
	player = owner


## Makes `entries` the step to undo, in place of the one before.
func record(kind: Kind, entries: Array) -> void:
	_kind = kind
	_entries.assign(entries)
	_epoch = player.world.restore_count


## Adds a placed piece to the last step, so a drag is one step. It starts a step of its own when `new_step` is set or
## the last step is not a placement.
func add_placed(entry: Dictionary, new_step: bool) -> void:
	if new_step or _kind != Kind.PLACE or not can_undo():
		record(Kind.PLACE, [entry])
	else:
		_entries.append(entry)


## The entries of the last step when it was a placement, else [].
func placed() -> Array[Dictionary]:
	if _kind != Kind.PLACE:
		return []
	return _entries


## Is there a step to take back?
func can_undo() -> bool:
	return not _entries.is_empty() and player.world != null and _epoch == player.world.restore_count


## Takes back the last step. Returns true when something was undone.
func undo_last() -> bool:
	if player.ask_host(Requests.Act.UNDO):
		return false
	if not can_undo():
		player.message.emit("Nothing to undo")
		return false
	match _kind:
		Kind.PLACE:
			return _undo_place()
		Kind.PAINT:
			return _undo_paint()
	return _undo_remove()


## Removes what the step placed and gives the exact cost back to where it came from. What a building held comes to the
## player when it fits.
func _undo_place() -> bool:
	var world := player.world
	var payment := player.payment
	var count := 0
	var lost := false
	var name := ""
	for i in range(_entries.size() - 1, -1, -1):
		var e := _entries[i]
		if e.id == Roads.ID:
			if not world.roads.has(e.anchor):
				continue
			world.roads.lift(e.anchor)
			lost = payment.give_back(e.money).lost or lost
			name = "Road" if count == 0 or name == "Road" else "buildings"
			count += 1
			continue
		var b := world.building_at(e.anchor)
		if b == null or b.id != e.id or b.cell != e.anchor:
			continue  # changed since: leave it alone
		if b is Machine:
			lost = payment.give_back(BuildPayment.held_shares(b)).lost or lost
		elif b.storage != null:
			b.storage.transfer_all_to(player.inventory)
			lost = lost or b.storage.stacks().any(func(s): return s != null)
		var paid := BuildPayment.paid_for(b)
		world.remove_building(e.anchor)
		lost = payment.give_back(paid).lost or lost
		var label: String = Buildings.def(e.id).name
		name = label if count == 0 or name == label else "buildings"  # a pasted layout mixes them
		count += 1
	_entries.clear()
	if count == 0:
		player.message.emit("Nothing left to undo")
		return false
	player.message.emit("Undid %s%s%s" % [name, " x%d" % count if count > 1 else "", " (some items lost, inventory full)" if lost else ""])
	return true


## Gives every building the step painted its old colour again.
func _undo_paint() -> bool:
	var count := 0
	var name := ""
	for e in _entries:
		var b := player.world.building_at(e.cell)
		if b == null or b.id != e.id or b.cell != e.cell:
			continue
		b.set_paint(str(e.old))
		name = Buildings.def(e.id).name
		count += 1
	_entries.clear()
	if count == 0:
		player.message.emit("Nothing left to undo")
		return false
	player.message.emit("Undid paint on %s%s" % [name, " x%d" % count if count > 1 else ""])
	return true


## Builds what was removed again with its contents, and takes back exactly what the removal gave. When that cannot be
## done the step stays, to try again.
func _undo_remove() -> bool:
	var world := player.world
	var e := _entries[0]
	var err := world.placement_error(e.id, e.anchor, e.rot)
	if err == "":
		err = player.payment.reclaim(e.money)
	if err != "":
		player.message.emit("Can't undo: " + err)
		return false
	if e.id == Roads.ID:
		world.roads.lay(e.anchor)
	else:
		var b := world.place_building(e.id, e.anchor, e.rot)
		b.from_save(e.state)
		if b is Machine:
			(b as Machine).sparkle_left = 0.0  # another machine may sparkle by now, and only one does
		PlacePulse.spawn(world, b)
	_entries.clear()
	player.message.emit("Restored %s" % Buildings.def(e.id).name)
	return true
