class_name MachineScreen
extends Player.Screen
## The recipe panel of a machine as the player's open screen: the keys pick, queue and clear recipes and slot a crystal.
## The HUD draws it from `Player.panel_machine` and `Player.panel_index`.

const QUEUE_MANY := 10  # batches that Shift adds to a machine's queue at once

var machine: Machine
var index := 0  # the highlighted recipe


## Opens the panel of `m` for `player`, on its current recipe, on their own machine when they play from another one.
static func open(player: Player, m: Machine) -> void:
	if player.show_on_client(Requests.View.RECIPES, m.cell):
		return
	var panel := MachineScreen.new(player)
	panel.machine = m
	panel.index = maxi(0, m.available_recipes().find(m.recipe))
	player.screen = panel


static func pick_recipe(player: Player, m: Machine, recipe: String) -> void:
	if player.ask_host(Requests.Act.RECIPE, [m.cell, recipe]):
		return
	m.set_recipe(recipe, player)
	player.message.emit("%s: %s" % [m.display_name(), Recipes.recipe_name(recipe)])


## Adds one batch of `recipe` to the queue of `m`, or QUEUE_MANY.
static func queue_recipe(player: Player, m: Machine, recipe: String, many: bool) -> void:
	if player.ask_host(Requests.Act.QUEUE, [m.cell, recipe, many]):
		return
	var batches := QUEUE_MANY if many else 1
	if m.queue_recipe(recipe, batches):
		player.message.emit("Queued %d %s" % [batches, Recipes.recipe_name(recipe)])
	else:
		player.message.emit("Queue full (%d max)" % Machine.MAX_QUEUE)


static func clear_queue(player: Player, m: Machine) -> void:
	if player.ask_host(Requests.Act.CLEAR_QUEUE, [m.cell]):
		return
	m.cancel_queue(player)
	player.message.emit("Queue cleared")


## Slots the player's first held tuning crystal into `m`, or removes the slotted one (#243).
static func toggle_crystal(player: Player, m: Machine) -> void:
	if player.ask_host(Requests.Act.CRYSTAL, [m.cell]):
		return
	if m.crystal != "":
		var taken := m.remove_crystal(player.inventory)
		if taken != "":
			player.message.emit("Removed %s" % Items.item_name(taken))
		else:
			player.message.emit("Inventory full")
		return
	for c: String in Items.TUNING_CRYSTALS:
		if player.inventory.count(c) > 0 and m.slot_crystal(c, player.inventory):
			player.message.emit("Slotted %s (%s)" % [Items.item_name(c), Items.crystal_effect(c)])
			return
	player.message.emit("No tuning crystal in inventory")


## Use picks the highlighted recipe and closes; build closes, and so do remove with an empty queue and the machine going.
func process(frame: PlayerInput) -> void:
	if not is_instance_valid(machine) or machine.world == null:
		close()
		return
	var list := machine.available_recipes()
	var n := list.size()
	var next := frame.pressed.has("next")  # E is "next" and "use" for player 1: the move wins
	if next or frame.pressed.has("down"):
		index = (index + 1) % n
	if frame.pressed.has("prev") or frame.pressed.has("up"):
		index = (index - 1 + n) % n
	if frame.pressed.has("use") and not next:
		pick_recipe(player, machine, list[index])
		close()
	elif frame.pressed.has("load"):
		queue_recipe(player, machine, list[index], frame.shift)
	elif frame.pressed.has("fish"):
		toggle_crystal(player, machine)
	elif frame.pressed.has("demolish") and not machine.queue.is_empty():
		clear_queue(player, machine)
	elif frame.pressed.has("build") or frame.pressed.has("demolish"):
		close()
