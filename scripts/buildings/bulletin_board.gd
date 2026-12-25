class_name BulletinBoard
extends Building
## The wooden board by the crash pod that posts the daily tasks (see DailyTasks). Using it opens the
## task list in the colony log panel.

func info_text() -> String:
	var done := world.daily.tasks.filter(DailyTasks.is_done).size()
	return "Bulletin board: %d of %d tasks done" % [done, world.daily.tasks.size()]


func use_hint(player: Player) -> String:
	var ready := world.daily.tasks.filter(DailyTasks.is_claimable).size()
	return InputSetup.with_keys("{use}: claim %d rewards" % ready if ready > 0 else "{use}: read the board")


func interact(player: Player) -> String:
	LogScreen.open_board(player)
	return InputSetup.with_keys("Bulletin board: pick a task to claim, {cancel} closes")
