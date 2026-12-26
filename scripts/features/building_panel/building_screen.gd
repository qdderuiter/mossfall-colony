class_name BuildingScreen
extends Player.Screen
## The open panel of a building as its player's screen. A kind of building extends it: with the page BuildingPanel shows,
## what a press on a bag stack does, and which keys still act directly. The buddy bot's panel extends it without a building.

const PAUSED := "The game is paused"  # why taking and loading wait

var building: Building
var view := ""  # which of its pages shows; the panel builds the page again when it changes
var offered := ""  # Building.next_upgrade as the panel last showed it: what an upgrade press here buys


func _init(owner: Player, b: Building) -> void:
	super(owner)
	building = b


## The use key in front of `b`, which makes things: `take` what is ready, or `open_panel` when that says there was nothing.
## Just after a take it opens the panel even when new output has arrived, and does `after_take` instead of taking.
static func take_or_open(player: Player, b: Building, take: Callable, after_take: Callable, open_panel: Callable) -> void:
	var had_taken := player.has_just_taken(b)
	var had_output := b.has_output()
	var said: String = after_take.call() if had_taken else take.call()
	if said != "":
		player.message.emit(said)
	if had_taken or said == "":
		open_panel.call()
	elif had_output:
		player.note_take(b)


## Is what the panel is about no longer there?
func is_gone() -> bool:
	return not is_instance_valid(building) or building.world == null


## The name and the icon (an item or building id) in the panel's header.
func title() -> String:
	return building.tag_name()


func icon_id() -> String:
	return building.id


## The remove key, while the panel is open.
func press_demolish() -> void:
	player.request_removal(building.cell)


## The page for `view`, new.
func make_page() -> BuildingPage:
	return null


## Bag slot `slot` was pressed while the panel is open.
func use_stack(_slot: int) -> void:
	pass


## What the `key` action does to the building while the panel is open, as when the player stands in front of it.
func press_key(key: String, shift := false) -> void:
	var text := PAUSED if GameClock.is_paused() \
		else player.buy_upgrade(building, offered) if key == "prev" and offered != "" \
		else player.press_on(building, key, shift)
	if text != "":
		player.message.emit(text)


## Keys that act without a button being focused.
func shortcut(_frame: PlayerInput) -> void:
	pass


## The direction keys move the focus and use presses what has it. The build key closes, as cancel does.
func process(frame: PlayerInput) -> void:
	if is_gone() or frame.pressed.has("build"):
		close()
		return
	var panel := player.building_panel
	var step := Vector2i(int(frame.pressed.has("right")) - int(frame.pressed.has("left")),
		int(frame.pressed.has("down")) - int(frame.pressed.has("up")))
	if panel != null and step != Vector2i.ZERO:
		panel.move_focus(step)
	elif panel != null and frame.pressed.has("use"):
		panel.press_focused()
	elif frame.pressed.has("demolish"):
		press_demolish()
	else:
		shortcut(frame)
