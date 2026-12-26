class_name BurnerScreen
extends BuildingScreen
## The open panel of a burner generator (#1127): its fuel, and a button per fuel that loads it. On a co-op client a
## press goes to the host.

var burner: BurnerGen


func _init(owner: Player, b: BurnerGen) -> void:
	super(owner, b)
	burner = b


static func open(player: Player, b: BurnerGen) -> void:
	if not player.show_on_client(Requests.View.BURNER, b.cell):
		player.screen = BurnerScreen.new(player, b)


## A fuel button: as much of `item` from the bag as fits.
static func load_fuel(player: Player, b: BurnerGen, item: String) -> void:
	if GameClock.is_paused():
		player.message.emit(PAUSED)
	elif not player.ask_host(Requests.Act.LOAD_FUEL, [b.cell, item]):
		var n := b.load_fuel(player, item)
		if n > 0:
			player.message.emit("Loaded %d %s" % [n, Items.item_name(item)])


func make_page() -> BuildingPage:
	return BurnerPage.new(self)


func use_stack(slot: int) -> void:
	var stack = player.inventory.slots[slot]
	if stack != null and BurnerGen.FUELS.has(stack.id):
		load_fuel(player, burner, stack.id)


func shortcut(frame: PlayerInput) -> void:
	if frame.pressed.has("load"):
		press_key("load")
