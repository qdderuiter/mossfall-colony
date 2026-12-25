class_name LogScreen
extends Player.Screen
## The colony log panel as the player's open screen. It shows the log or the bulletin board (#220), whose keys pick a
## task and claim it. It shows on the HUD of the screen's own colonist only.

var is_board := false  # shows the bulletin board, not the log
var index := 0  # the task picked on the board


static func open_log(player: Player) -> void:
	player.mine_progress = 0.0
	player.screen = LogScreen.new(player)


## Shows the bulletin board, on the first reward that can be claimed, on the player's own machine when they play from
## another one.
static func open_board(player: Player) -> void:
	if player.show_on_client(Requests.View.BOARD):
		return
	open_log(player)
	var board: LogScreen = player.screen
	board.is_board = true
	var tasks := player.world.daily.tasks
	board.index = maxi(0, tasks.find_custom(DailyTasks.is_claimable))


## The rewards are the colony's, so it does not matter whose board is open, if any.
static func claim_task(player: Player, task: int) -> void:
	var world := player.world
	if world.requests != null:
		world.requests.ask(Requests.Act.CLAIM_TASK, [task])
		return
	var thanks := world.daily.claim(task)
	if thanks != "":
		player.message.emit(thanks)


## On the board up and down pick a task, use claims it; build or remove closes. The log leaves these keys alone.
func process(frame: PlayerInput) -> void:
	var n := player.world.daily.tasks.size() if is_board else 0
	if n == 0:
		return
	if frame.pressed.has("down"):
		index = (index + 1) % n
	if frame.pressed.has("up"):
		index = (index - 1 + n) % n
	if frame.pressed.has("use"):
		claim_task(player, index)
	elif frame.pressed.has("build") or frame.pressed.has("demolish"):
		close()
