class_name TradePad
extends Building
## Where the trade ship lands (#199). Use while the ship is down opens its offers (see Trade).


func info_text() -> String:
	if world.trade.is_visiting():
		return "Trade pad: the ship is here"
	return "Trade pad: the ship lands on day %d" % world.trade.next_visit_day()


func use_hint(player: Player) -> String:
	return InputSetup.with_keys("{use}: trade", player) if world.trade.is_visiting() else info_text()


func interact(player: Player) -> String:
	if not world.trade.is_visiting():
		return info_text()
	if _other_is_trading(player):  # there is one trade screen, and an unseen one must not take their keys
		return "The other player is trading"
	player.open_trade()
	return InputSetup.with_keys("Trading: {use} accepts, {cancel} closes", player)


## A co-op client's screen is its own, so only players of this screen count.
func _other_is_trading(player: Player) -> bool:
	return not player.remote and player.get_tree().get_nodes_in_group("players").any(
		func(p: Player) -> bool: return p != player and p.trade_open and not p.remote)
