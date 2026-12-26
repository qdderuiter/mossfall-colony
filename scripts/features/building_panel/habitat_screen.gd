class_name HabitatScreen
extends BuildingScreen
## The open panel of a home (#1125): sleeping, the pantry and the next tier. On a co-op client the pantry and upgrade
## presses go to the host.

var habitat: Habitat


func _init(owner: Player, h: Habitat) -> void:
	super(owner, h)
	habitat = h


static func open(player: Player, h: Habitat) -> void:
	if not player.show_on_client(Requests.View.HABITAT, h.cell):
		player.screen = HabitatScreen.new(player, h)


func make_page() -> BuildingPage:
	return HabitatPage.new(self)


## The Sleep button. Only the host gets one, so nothing goes over the network.
func sleep() -> void:
	var said := habitat.world.sleep.try_sleep(player, habitat)
	if said != "":
		player.message.emit(said)
		close()


func use_stack(slot: int) -> void:
	var stack = player.inventory.slots[slot]
	if stack != null and stack.id == Habitat.FOOD:
		press_key("load")


func shortcut(frame: PlayerInput) -> void:
	for key: String in ["prev", "load"]:
		if frame.pressed.has(key):
			press_key(key)
