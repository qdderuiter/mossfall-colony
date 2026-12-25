class_name MachineScreen
extends BuildingScreen
## The open panel of a machine: a MachinePage, or the RecipePage behind its Change button. Its static methods are what
## the buttons and keys do; on a co-op client each asks the host.

const RECIPES := "recipes"  # the `view` with the recipe screen
const QUEUE_MANY := 10  # batches that "Queue 10" adds at once
const NO_ROOM := "Your bag is full"

var machine: Machine:
	get:
		return building as Machine
var picked := ""  # the recipe whose details the recipe screen shows


## Opens the panel of `m` for `player`, on their own machine when they play from another one.
static func open(player: Player, m: Machine) -> void:
	if not player.show_on_client(Requests.View.RECIPES, m.cell):
		player.screen = MachineScreen.new(player, m)


## The use key in front of `m`: taps its sparkle and takes its output, or opens the panel when there is no output. Just
## after a take it opens the panel even when new output has arrived.
static func use(player: Player, m: Machine) -> void:
	var had_taken := player.has_just_taken(m)
	var had_output := m.has_output()
	var said := m.tap_sparkle() if had_taken else m.interact(player)
	if said != "":
		player.message.emit(said)
	if had_taken or said == "":
		open(player, m)
	elif had_output:
		player.note_take(m)


static func take(player: Player, m: Machine) -> void:
	player.note_take(m)
	if player.ask_host(Requests.Act.TAKE, [m.cell]):
		return
	var took := m.take_output(player)
	player.message.emit(took if took != "" else NO_ROOM if m.has_output() else MachinePage.NOTHING_READY)


## Loads bag slot `slot` into `m`, or slots it when it is a crystal.
static func load_stack(player: Player, m: Machine, slot: int) -> void:
	if not player.ask_host(Requests.Act.LOAD_STACK, [slot, player.inventory.slots[slot].id, m.cell]):
		player.message.emit(m.load_stack(player.inventory, slot))


static func pick_recipe(player: Player, m: Machine, recipe: String) -> void:
	if player.ask_host(Requests.Act.RECIPE, [m.cell, recipe]):
		return
	m.set_recipe(recipe, player)
	player.message.emit("%s: %s" % [m.display_name(), Recipes.recipe_name(recipe)])


## Adds one batch of `recipe` to the queue of `m`, or QUEUE_MANY.
static func queue_recipe(player: Player, m: Machine, recipe: String, many: bool) -> void:
	if player.ask_host(Requests.Act.QUEUE, [m.cell, recipe, many]):
		return
	var problem := m.queue_problem(recipe)
	if problem != "":
		player.message.emit(problem)
		return
	var before := m.queued_batches(recipe)
	m.queue_recipe(recipe, QUEUE_MANY if many else 1)
	player.message.emit("Queued %d %s" % [m.queued_batches(recipe) - before, Recipes.recipe_name(recipe)])


## Empties the queue of `m`, or without one only hands back what is left in it from an earlier recipe.
static func clear_queue(player: Player, m: Machine) -> void:
	if player.ask_host(Requests.Act.CLEAR_QUEUE, [m.cell]):
		return
	var had_queue := not m.queue.is_empty()
	m.cancel_queue(player)
	if not m.unused_inputs().is_empty():
		player.message.emit(NO_ROOM)
	else:
		player.message.emit("Queue cleared" if had_queue else "The leftovers are in your bag")


## Slots the player's first held tuning crystal into `m`, or removes the slotted one (#243).
static func toggle_crystal(player: Player, m: Machine) -> void:
	if player.ask_host(Requests.Act.CRYSTAL, [m.cell]):
		return
	if m.crystal != "":
		var taken := m.remove_crystal(player.inventory)
		player.message.emit("Removed %s" % Items.item_name(taken) if taken != "" else NO_ROOM)
		return
	var held := held_crystal(player)
	if held != "" and m.slot_crystal(held, player.inventory):
		player.message.emit("Slotted %s (%s)" % [Items.item_name(held), Items.crystal_effect(held)])
	else:
		player.message.emit(MachinePage.NO_CRYSTAL)


## The crystal `player` would slot, "" when they carry none.
static func held_crystal(player: Player) -> String:
	for c: String in Items.TUNING_CRYSTALS:
		if player.inventory.count(c) > 0:
			return c
	return ""


func make_page() -> BuildingPage:
	return RecipePage.new(self) if view == RECIPES else MachinePage.new(self)


func use_stack(slot: int) -> void:
	if player.inventory.slots[slot] == null:
		return
	if GameClock.is_paused():
		player.message.emit(PAUSED)
	else:
		load_stack(player, machine, slot)


## What the `key` action does to the machine while the panel is open, as when the player stands in front of it.
func press_key(key: String, shift := false) -> void:
	var text := PAUSED if GameClock.is_paused() else player.press_on(machine, key, shift)
	if text != "":
		player.message.emit(text)


func shortcut(frame: PlayerInput) -> void:
	for key: String in ["load", "prev"]:
		if frame.pressed.has(key):
			press_key(key, frame.shift)
			return
	if frame.pressed.has("fish"):
		toggle_crystal(player, machine)
