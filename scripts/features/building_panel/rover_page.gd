class_name RoverPage
extends BuildingPage
## The page of a parked rover's panel: Drive in the header, then the trunk with Store all and Take all under it.

const NOTHING_INSIDE := "The trunk is empty"
const NOTHING_CARRIED := "Nothing to store"

var rover: Rover
var drive_button := PanelButton.new("Drive", PanelButton.Kind.MAIN)
var store_button := PanelButton.new("Store all")
var take_button := PanelButton.new("Take all")
var slot_tiles: Array[ItemTile] = []
var count_label := MenuTheme.label("", DETAIL, MenuTheme.DIM, 0, 0.3)


func _init(p_screen: RoverScreen) -> void:
	super(p_screen)
	rover = p_screen.rover
	bind(drive_button, RoverScreen.drive.bind(player, rover))
	var trunk := add_section()
	var head := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	var heading := line(HEADING)
	heading.text = "Trunk"
	head.add_child(heading)
	head.add_child(count_label)
	trunk.add_child(head)
	var slots := StoragePage.grid()
	for i in rover.storage.slots.size():
		var tile := ItemTile.new()
		bind(tile, StorageScreen.move_stack.bind(player, rover, i, true))
		slots.add_child(tile)
		slot_tiles.append(tile)
	trunk.add_child(slots)
	var buttons := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	for button: PanelButton in [bind(store_button, p_screen.press_key.bind("load")), bind(take_button, p_screen.press_key.bind("prev"))]:
		buttons.add_child(button)
	trunk.add_child(buttons)


func header_extra() -> Control:
	drive_button.size_flags_vertical = SIZE_SHRINK_CENTER
	return drive_button


func refresh() -> void:
	var paused := BuildingScreen.PAUSED if GameClock.is_paused() else ""
	var used := 0
	for i in slot_tiles.size():
		var stack: Variant = rover.storage.slots[i]
		used += 0 if stack == null else 1
		slot_tiles[i].show_item(stack.id if stack != null else "", icons, int(stack.count) if stack != null else 0)
		slot_tiles[i].why = paused
	count_label.text = "%d / %d" % [used, slot_tiles.size()]
	var carries := player.inventory.slots.any(func(s: Variant) -> bool: return s != null)
	drive_button.why = paused
	store_button.why = paused if paused != "" else "" if carries else NOTHING_CARRIED
	take_button.why = paused if paused != "" else "" if used > 0 else NOTHING_INSIDE


func state_text() -> String:
	return "%d times faster than walking" % int(RoverDrive.SPEED_MULT)


## Drive, so that use twice drives off.
func first_focus(_left_view: Variant) -> PanelButton:
	return drive_button
