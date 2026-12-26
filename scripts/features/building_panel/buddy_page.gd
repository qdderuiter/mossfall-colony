class_name BuddyPage
extends BuildingPage
## The page of a buddy bot's panel: Follow me or Wait here, then its slots with Send to crate, Give all and Take all.

const NOTHING_INSIDE := "The bag is empty"
const NOTHING_CARRIED := "Nothing to give"

var bot: BuddyBot
var follow_button := PanelChoice.new("Follow me")
var wait_button := PanelChoice.new("Wait here")
var crate_button := PanelButton.new("Send to crate")
var give_button := PanelButton.new("Give all")
var take_button := PanelButton.new("Take all")
var slot_tiles: Array[ItemTile] = []
var count_label := MenuTheme.label("", DETAIL, MenuTheme.DIM, 0, 0.3)
var bag_label := line(HEADING)


func _init(p_screen: BuddyScreen) -> void:
	super(p_screen)
	bot = p_screen.bot
	var modes := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
	for button: PanelChoice in [follow_button, wait_button]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		modes.add_child(button)
	bind(follow_button, BuddyScreen.press.bind(player, BuddyScreen.Do.FOLLOW))
	bind(wait_button, BuddyScreen.press.bind(player, BuddyScreen.Do.WAIT))
	add_section().add_child(modes)

	var bag := add_section()
	var head := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	head.add_child(bag_label)
	head.add_child(count_label)
	bag.add_child(head)
	var slots := StoragePage.grid()
	for i in bot.bag.slots.size():
		var tile := ItemTile.new()
		bind(tile, BuddyScreen.press.bind(player, BuddyScreen.Do.TAKE_STACK, i))
		slots.add_child(tile)
		slot_tiles.append(tile)
	bag.add_child(slots)
	var buttons := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	for button: PanelButton in [bind(crate_button, BuddyScreen.press.bind(player, BuddyScreen.Do.TO_CRATE)),
			bind(give_button, BuddyScreen.press.bind(player, BuddyScreen.Do.GIVE_ALL)),
			bind(take_button, BuddyScreen.press.bind(player, BuddyScreen.Do.TAKE_ALL))]:
		buttons.add_child(button)
	bag.add_child(buttons)


func footer() -> Array[PanelButton]:
	return []


func refresh() -> void:
	var paused := BuildingScreen.PAUSED if GameClock.is_paused() else ""
	var used := 0
	for i in slot_tiles.size():
		var stack: Variant = bot.bag.slots[i]
		used += 0 if stack == null else 1
		slot_tiles[i].show_item(stack.id if stack != null else "", icons, int(stack.count) if stack != null else 0)
		slot_tiles[i].why = paused
	bag_label.text = "%s's bag" % bot.buddy_name
	count_label.text = "%d / %d" % [used, slot_tiles.size()]
	follow_button.is_on = bot.mode == BuddyBot.Mode.FETCH
	wait_button.is_on = bot.mode == BuddyBot.Mode.HOLD
	follow_button.why = paused
	wait_button.why = paused
	var empty := paused if paused != "" else "" if used > 0 else NOTHING_INSIDE
	crate_button.why = empty
	take_button.why = empty
	take_button.kind = PanelButton.Kind.MAIN if used > 0 else PanelButton.Kind.PLAIN
	give_button.why = paused if paused != "" else "" if _carries() else NOTHING_CARRIED


func state_text() -> String:
	return "Carries what does not fit in your bag" if bot.mode == BuddyBot.Mode.FETCH else "Waits at this spot"


## "Take all", else "Give all" when you carry something, else Close.
func first_focus(_left_view: Variant) -> PanelButton:
	if bot.bag.slots.any(func(s: Variant) -> bool: return s != null):
		return take_button
	return give_button if _carries() else null


func _carries() -> bool:
	return player.inventory.slots.any(func(s: Variant) -> bool: return s != null)
