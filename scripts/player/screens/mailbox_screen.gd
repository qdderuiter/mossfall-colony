class_name MailboxScreen
extends Player.Screen
## The postcard reader as the player's open screen (#247): the keys turn the letters and claim their gifts.
## It shows on the first player's HUD only.

var index := 0  # into world.letters.delivered


## Opens the first unread letter for `player` (or the given one), on their own machine when they play from another one.
static func open(player: Player, letter := -1) -> void:
	if player.show_on_client(Requests.View.MAILBOX):
		return
	player.log_open = false
	player.board_open = false
	player.mine_progress = 0.0
	var mailbox := MailboxScreen.new(player)
	player.screen = mailbox
	var letters := player.world.letters
	var delivered := letters.delivered
	if delivered.is_empty():
		return
	if letter >= 0 and letter < delivered.size():
		mailbox.index = letter
	else:
		var unread := letters.unread_ids()
		mailbox.index = delivered.find(unread[0]) if not unread.is_empty() else delivered.size() - 1
	mailbox._read_letter(delivered[mailbox.index])


## The gift is the colony's, so it does not matter whose mailbox is open, if any.
static func claim_letter_gift(player: Player, id: String) -> void:
	var world := player.world
	if world.requests != null:
		world.requests.ask(Requests.Act.CLAIM_GIFT, [id])
		return
	var gift := world.letters.claim_gift(id)
	if not gift.is_empty():
		player.message.emit("Parcel claimed: %s" % Letters.gift_text(gift))


func step(dir: int) -> void:
	var delivered := player.world.letters.delivered
	if delivered.is_empty():
		return
	index = posmod(index + dir, delivered.size())
	_read_letter(delivered[index])


## The direction keys turn the letters, use claims the gift; build or remove closes.
func process(frame: PlayerInput) -> void:
	var delivered := player.world.letters.delivered
	if frame.pressed.has("right") or frame.pressed.has("down"):
		step(1)
	elif frame.pressed.has("left") or frame.pressed.has("up"):
		step(-1)
	elif frame.pressed.has("use") and not delivered.is_empty():
		claim_letter_gift(player, delivered[clampi(index, 0, delivered.size() - 1)])
	elif frame.pressed.has("build") or frame.pressed.has("demolish"):
		close()


func _read_letter(id: String) -> void:
	var letters := player.world.letters
	if not letters.read.has(id) and not player.ask_host(Requests.Act.READ_LETTER, [id]):
		letters.mark_read(id)
