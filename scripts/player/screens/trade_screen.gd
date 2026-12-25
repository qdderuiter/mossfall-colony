class_name TradeScreen
extends Player.Screen
## The trade ship's offers as the player's open screen (#199): the keys pick and accept an offer.

var index := 0  # the highlighted offer


## Opens the offers for `player`, on their own machine when they play from another one.
static func open(player: Player) -> void:
	if player.show_on_client(Requests.View.TRADE):
		return
	player.log_open = false
	player.board_open = false
	player.mailbox_open = false
	player.mine_progress = 0.0
	player.screen = TradeScreen.new(player)


func accept_offer(offer: int) -> void:
	if not player.ask_host(Requests.Act.TRADE, [offer]):
		player.message.emit(player.world.trade.accept(offer, player.inventory))


## Up and down pick an offer, use accepts it; build or remove closes, and so does the ship leaving.
func process(frame: PlayerInput) -> void:
	var trade := player.world.trade
	if not trade.is_visiting():
		close()
		return
	var n := trade.offers().size()
	if frame.pressed.has("down") or frame.pressed.has("right"):
		index = posmod(index + 1, n)
	elif frame.pressed.has("up") or frame.pressed.has("left"):
		index = posmod(index - 1, n)
	elif frame.pressed.has("use"):
		accept_offer(index)
	elif frame.pressed.has("build") or frame.pressed.has("demolish"):
		close()
