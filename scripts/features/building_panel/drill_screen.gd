class_name DrillScreen
extends BuildingScreen
## The open panel of a drill (#1120). Its static methods are what use and its Take button do; on a co-op client each
## asks the host.

var drill: Drill:
	get:
		return building as Drill


static func open(player: Player, d: Drill) -> void:
	if not player.show_on_client(Requests.View.DRILL, d.cell):
		player.screen = DrillScreen.new(player, d)


## The use key in front of `d`: takes its ore, or opens the panel.
static func use(player: Player, d: Drill) -> void:
	take_or_open(player, d, func() -> String: return d.interact(player) if d.has_output() else "",
		func() -> String: return "", open.bind(player, d))


static func take(player: Player, d: Drill) -> void:
	player.note_take(d)
	if not player.ask_host(Requests.Act.TAKE, [d.cell]):
		player.message.emit(d.interact(player))


func make_page() -> BuildingPage:
	return DrillPage.new(self)


func shortcut(frame: PlayerInput) -> void:
	if frame.pressed.has("prev"):
		press_key("prev")
