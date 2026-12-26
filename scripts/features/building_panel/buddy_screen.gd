class_name BuddyScreen
extends BuildingScreen
## The open panel of a player's buddy bot (#1129): follow or wait, and its bag. The bot keeps still while it is open. It is
## no Building, so it has no Remove. `press` is what the buttons and keys do; on a co-op client it asks the host.

## What a press does. RELEASE is no press: a client's panel closed, so the host's bot may move again.
enum Do { FOLLOW, WAIT, TAKE_ALL, GIVE_ALL, TO_CRATE, TAKE_STACK, GIVE_STACK, RELEASE }

const NO_SLOT := -1

var bot: BuddyBot


func _init(owner: Player, p_bot: BuddyBot) -> void:
	super(owner, null)
	bot = p_bot


static func open(player: Player, p_bot: BuddyBot) -> void:
	if not player.show_on_client(Requests.View.BUDDY):
		player.screen = BuddyScreen.new(player, p_bot)
	p_bot.is_held = true


## `slot` is the stack of TAKE_STACK (in the bot's bag) or GIVE_STACK (in the player's).
static func press(player: Player, what: Do, slot := NO_SLOT) -> void:
	var target := player.buddy
	if target == null:
		return
	if GameClock.is_paused():
		player.message.emit(PAUSED)
		return
	var from := target.bag if what == Do.TAKE_STACK else player.inventory
	var item := ""
	if what == Do.TAKE_STACK or what == Do.GIVE_STACK:
		if from.slots[slot] == null:
			return
		item = from.slots[slot].id
	if player.ask_host(Requests.Act.BUDDY, [what, slot, item]):
		return
	var text := ""
	match what:
		Do.FOLLOW:
			text = target.set_mode(BuddyBot.Mode.FETCH)
		Do.WAIT:
			text = target.set_mode(BuddyBot.Mode.HOLD)
		Do.TAKE_ALL:
			text = target.use_bag(player)
		Do.GIVE_ALL:
			text = target.load_bag(player)
		Do.TO_CRATE:
			text = target.empty_into_crate()
		Do.TAKE_STACK, Do.GIVE_STACK:
			var is_take := what == Do.TAKE_STACK
			var moved := from.move_stack(slot, int(from.slots[slot].count), player.inventory if is_take else target.bag)
			if moved > 0:
				text = "%s %d %s" % ["Took" if is_take else "Gave", moved, Items.item_name(item)]
			else:
				text = "Your bag is full" if is_take else "No room for %s here" % Items.item_name(item).to_lower()
	if text != "":
		player.message.emit(text)


func dropped() -> void:
	if not player.ask_host(Requests.Act.BUDDY, [Do.RELEASE, NO_SLOT, ""]) and is_instance_valid(bot):
		bot.is_held = false


func is_gone() -> bool:
	return not is_instance_valid(bot) or bot.is_queued_for_deletion() or bot != player.buddy


func title() -> String:
	return bot.buddy_name


func icon_id() -> String:
	return BuddyBot.KIT_ITEM


func press_demolish() -> void:
	pass


func make_page() -> BuildingPage:
	return BuddyPage.new(self)


func use_stack(slot: int) -> void:
	press(player, Do.GIVE_STACK, slot)


func shortcut(frame: PlayerInput) -> void:
	if frame.pressed.has("next"):
		press(player, Do.WAIT if bot.mode == BuddyBot.Mode.FETCH else Do.FOLLOW)
	elif frame.pressed.has("prev"):
		press(player, Do.TO_CRATE)
	elif frame.pressed.has("load"):
		press(player, Do.GIVE_ALL)
