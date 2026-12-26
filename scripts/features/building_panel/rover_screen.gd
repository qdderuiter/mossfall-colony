class_name RoverScreen
extends BuildingScreen
## The open panel of a parked rover (#1128): Drive and its trunk. Drive asks the host on a co-op client; single stacks,
## Store all and Take all go the way a crate's stacks and the load and Q keys do.

var rover: Rover


func _init(owner: Player, b: Rover) -> void:
	super(owner, b)
	rover = b


static func open(player: Player, b: Rover) -> void:
	if not player.show_on_client(Requests.View.ROVER, b.cell):
		player.screen = RoverScreen.new(player, b)


static func drive(player: Player, b: Rover) -> void:
	if GameClock.is_paused():
		player.message.emit(PAUSED)
		return
	if player.screen != null:
		player.screen.close()  # the driver's seat has the keys
	if not player.ask_host(Requests.Act.DRIVE, [b.cell]):
		player.message.emit(b.interact(player))


func make_page() -> BuildingPage:
	return RoverPage.new(self)


func use_stack(slot: int) -> void:
	if GameClock.is_paused():
		player.message.emit(PAUSED)
	else:
		StorageScreen.move_stack(player, rover, slot, false)


func shortcut(frame: PlayerInput) -> void:
	for key: String in ["load", "prev"]:
		if frame.pressed.has(key):
			press_key(key)
			return
