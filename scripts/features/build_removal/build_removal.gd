class_name BuildRemoval
extends RefCounted
## One player's removing of buildings, roads and saplings, and the question that comes first when
## GameSettings.confirm_remove is on (#743). RemoveDialog shows the question.


## A removal that waits for an answer.
class Question extends RefCounted:
	var cell: Vector2i
	var target: String  # what stood there when asked, so an answer never removes something else

	func _init(at: Vector2i, standing: String) -> void:
		cell = at
		target = standing


var player: Player
var _question: Question  # null when nothing is asked


func _init(owner: Player) -> void:
	player = owner


func is_asking() -> bool:
	return _question != null


## The cell the question is about, NO_CELL when nothing is asked.
func asked_cell() -> Vector2i:
	return _question.cell if is_asking() else Player.NO_CELL


## A player's remove key: asks first when GameSettings.confirm_remove is on, else removes at once. A co-op client asks
## here too, so nothing is sent to the host before the answer.
func request(cell: Vector2i) -> void:
	var target := _target_at(cell)
	var b := player.world.building_at(cell)
	if target == "" or not GameSettings.confirm_remove or (b != null and Buildings.is_fixed(b.id)):
		demolish_at(cell)  # nothing to lose: demolish_at does nothing, or says the building stays
		return
	player._end_stroke()
	_question = Question.new(cell, target)
	player.mine_progress = 0.0


## "" when there is nothing to remove on `cell`, else text that changes when something else stands there.
func _target_at(cell: Vector2i) -> String:
	var world := player.world
	var b := world.building_at(cell)
	if b != null:
		return "%s@%s" % [b.id, b.cell]
	if world.forestry.saplings.has(cell):
		return Forestry.SAPLING_ITEM
	return Roads.ID if world.roads.has(cell) else ""


## The name of the structure the question is about.
func asked_name() -> String:
	var world := player.world
	var b := world.building_at(asked_cell())
	if b != null:
		return b.display_name()
	if world.forestry.saplings.has(asked_cell()):
		return Items.item_name(Forestry.SAPLING_ITEM)
	return Buildings.def(Roads.ID).name


func confirm() -> void:
	if not is_asking():
		return
	var answered := _question
	_question = null
	if _target_at(answered.cell) == answered.target:
		demolish_at(answered.cell)


func cancel() -> void:
	_question = null


## One frame with the question up: use confirms; cancel, build or remove again keeps the structure.
func process(frame: PlayerInput) -> void:
	var pressed := frame.pressed
	# An event popup takes Space and Enter for its OK button, which must not also delete.
	if _target_at(_question.cell) != _question.target or GameClock.is_event_paused() \
			or pressed.has("cancel") or pressed.has("build") or pressed.has("demolish"):
		cancel()
	elif pressed.has("use"):
		confirm()


## Removes the building covering `cell` and refunds its cost to where it came from, as far as it fits
## (the crash pod stays). What a machine holds comes to the player too. One undo step.
func demolish_at(cell: Vector2i) -> void:
	var world := player.world
	var b := world.building_at(cell)
	var sapling := b == null and world.forestry.saplings.has(cell)
	var road := b == null and not sapling and world.roads.has(cell)
	if (b != null or sapling or road) and player.ask_host(Requests.Act.DEMOLISH, [cell]):
		return
	if sapling:
		player._take_sapling(cell)
	elif road:
		_take_road(cell)
	elif b and Buildings.is_fixed(b.id):
		player.message.emit("The %s stays" % b.display_name().to_lower())
	elif b:
		var state := b.to_save()
		var paid := BuildPayment.paid_for(b)
		paid.append_array(BuildPayment.held_shares(b))
		world.remove_building(cell)  # first, so a removed crate is not refunded into itself
		var refund := player.payment.give_back(paid)
		player.undo.record(BuildUndo.Kind.REMOVE, [{"id": b.id, "anchor": b.cell, "rot": b.rot, "state": state, "money": refund.given}])
		player.message.emit("Removed %s%s" % [b.display_name(), " (some items lost, inventory full)" if refund.lost else ""])


## Lifts the road on `cell`, giving its cost back to the player. One undo step.
func _take_road(cell: Vector2i) -> void:
	var shares: Array[Dictionary] = []
	var cost := Buildings.cost_of(Roads.ID)
	for item: String in cost:
		shares.append({"cell": Player.NO_CELL, "item": item, "count": cost[item]})
	player.world.roads.lift(cell)
	var refund := player.payment.give_back(shares)
	player.undo.record(BuildUndo.Kind.REMOVE, [{"id": Roads.ID, "anchor": cell, "rot": 0, "money": refund.given}])
	player.message.emit("Removed Road%s" % (" (some refund lost, inventory full)" if refund.lost else ""))
