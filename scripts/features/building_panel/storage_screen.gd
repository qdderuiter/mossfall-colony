class_name StorageScreen
extends BuildingScreen
## The open panel of a crate, silo or the crash pod (#1119, #1179). Its static methods are what the buttons do; on a
## co-op client each asks the host.

const CRATE := preload("res://scripts/buildings/crate.gd")
const IDS: Array[String] = ["crate", "silo", "crash_pod"]  # the truck stop keeps use as take

var crate: CRATE:
	get:
		return building as CRATE


## Does use on `b` open this panel?
static func opens(b: Building) -> bool:
	return b != null and b.id in IDS


static func open(player: Player, b: CRATE) -> void:
	if not player.show_on_client(Requests.View.STORAGE, b.cell):
		player.screen = StorageScreen.new(player, b)


static func take_all(player: Player, b: CRATE) -> void:
	if not player.ask_host(Requests.Act.TAKE_ALL, [b.cell]):
		player.message.emit(b.interact(player))


static func store_matching(player: Player, b: CRATE) -> void:
	if player.ask_host(Requests.Act.STORE_MATCHING, [b.cell]):
		return
	var moved := b.quick_stack_from(player.inventory)
	player.message.emit("Stored %d matching items" % moved if moved > 0 else "Nothing in your bag matches what fits here")


## Moves the whole stack in slot `slot` from the storage (also a rover's trunk) to the bag (`is_take`) or back. What does not fit stays.
static func move_stack(player: Player, b: Building, slot: int, is_take: bool) -> void:
	var from := b.storage if is_take else player.inventory
	var stack: Variant = from.slots[slot]
	if stack == null:
		return
	var item: String = stack.id
	if player.ask_host(Requests.Act.CRATE_STACK, [slot, item, b.cell, is_take]):
		return
	var moved := from.move_stack(slot, int(stack.count), player.inventory if is_take else b.storage)
	if moved > 0:
		player.message.emit("%s %d %s" % ["Took" if is_take else "Stored", moved, Items.item_name(item)])
	else:
		player.message.emit("Your bag is full" if is_take else "No room for %s here" % Items.item_name(item).to_lower())


static func set_priority(player: Player, b: CRATE, priority: int) -> void:
	if not player.ask_host(Requests.Act.CRATE_PRIORITY, [b.cell, priority]):
		b.priority = priority


static func toggle_filter(player: Player, b: CRATE, item: String) -> void:
	if not player.ask_host(Requests.Act.CRATE_FILTER, [b.cell, item]):
		player.message.emit(b.toggle_filter(item))


static func set_label(player: Player, b: CRATE, label: String) -> void:
	if not player.ask_host(Requests.Act.CRATE_LABEL, [b.cell, label]):
		b.label = label


func make_page() -> BuildingPage:
	return StoragePage.new(self)


func use_stack(slot: int) -> void:
	if GameClock.is_paused():
		player.message.emit(PAUSED)
	else:
		move_stack(player, crate, slot, false)


func shortcut(frame: PlayerInput) -> void:
	for key: String in ["load", "prev", "next"]:
		if frame.pressed.has(key):
			press_key(key, frame.shift)
			return
	if frame.pressed.has("quick_stack"):
		if GameClock.is_paused():
			player.message.emit(PAUSED)
		else:
			store_matching(player, crate)
