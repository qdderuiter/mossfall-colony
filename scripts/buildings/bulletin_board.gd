class_name BulletinBoard
extends Building
## The wooden board by the crash pod that posts the daily tasks (see DailyTasks). Using it opens the
## task list in the colony log panel; player 2, who has no panel, claims what is done on the spot.

func info_text() -> String:
	var done := world.daily.tasks.filter(DailyTasks.is_done).size()
	return "Bulletin board: %d of %d tasks done" % [done, world.daily.tasks.size()]


func use_hint(_player: Player) -> String:
	var ready := world.daily.tasks.filter(DailyTasks.is_claimable).size()
	return "Space: claim %d rewards" % ready if ready > 0 else "Space: read the board"


func interact(player: Player) -> String:
	if player.player_index == 1:
		player.open_board()
		return "Bulletin board: pick a task to claim, Esc closes"
	var thanks: PackedStringArray = []
	for i in world.daily.tasks.size():
		var message := world.daily.claim(i)
		if message != "":
			thanks.append(message)
	return "\n".join(thanks) if not thanks.is_empty() else info_text()
