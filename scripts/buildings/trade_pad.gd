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
	player.open_trade()
	return InputSetup.with_keys("Trading: {use} accepts, {cancel} closes", player)
