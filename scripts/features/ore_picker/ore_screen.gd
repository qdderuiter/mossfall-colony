class_name OreScreen
extends Player.Screen
## The open ore picker (#1009) as its player's screen: what it lists, what has the focus and what a press does. OrePicker
## draws it. Index 0 is "Automatic" (no choice), then the minerals in two columns, then Close.

const AUTOMATIC := ""
const ORDER: Array[String] = ["iron", "copper", "coal", "bauxite", "sulfur", "crystal", "gold", "titanium", "salt", "lithium", "uranium"]
const COLUMNS := 2

var options: Array[String] = [AUTOMATIC]  # AUTOMATIC, then each mineral the map has
var focus := 0  # into `options`; `options.size()` is Close


func _init(owner: Player) -> void:
	super(owner)
	options.append_array(minerals_of(owner.world))
	focus = maxi(0, options.find(owner.scanner.choice))


## The toggle key and a click on the scanner slot: opens the list, or closes it when open.
static func toggle(player: Player) -> void:
	if player.screen is OreScreen:
		player.screen.close()
		return
	if player.screen != null or player.world == null or player.build_state != Player.BuildState.NONE \
			or player.is_sitting() or player.is_sleeping() or player.travel.is_active():
		return
	if player.inventory.count(Scanner.ITEM) <= 0:
		player.message.emit("You need a scanner")
		return
	player.screen = OreScreen.new(player)


## The mineral deposits still on `world`'s map, in the list's order.
static func minerals_of(world: World) -> Array[String]:
	var found := {}
	for c: Vector2i in world.gen.deposits:
		var type: String = world.gen.deposits[c].type
		if Scanner.is_mineral(type):
			found[type] = true
	var out: Array[String] = []
	for type: String in ORDER + Array(found.keys(), TYPE_STRING, &"", null):
		if found.has(type) and not out.has(type):
			out.append(type)
	return out


## "Iron", "Coal": the deposit's name without the word for the deposit.
static func ore_name(type: String) -> String:
	return Items.deposit_name(type).trim_suffix(" deposit").trim_suffix(" seam")


func choose(index: int) -> void:
	if index < options.size():
		player.scanner.choice = options[index]
	Sfx.trigger("ui_click")
	close()


## Moves the focus one place towards `step`, or keeps it when there is nothing that way.
func move(step: Vector2i) -> void:
	var last := options.size() - 1  # the last mineral; one past it is Close
	var to := focus
	if focus == 0:
		to = 1 if step.y > 0 else 0
	elif focus > last:
		to = last if step.y < 0 or step.x < 0 else focus
	elif step.x != 0:
		var column := (focus - 1) % COLUMNS + step.x
		if column >= 0 and column < COLUMNS and focus + step.x <= last:
			to = focus + step.x
	elif step.y < 0:
		to = maxi(0, focus - COLUMNS)
	elif step.y > 0:
		var row_below_exists := (focus - 1) / COLUMNS < (last - 1) / COLUMNS
		to = mini(focus + COLUMNS, last) if row_below_exists else last + 1
	focus = to


func process(frame: PlayerInput) -> void:
	if player.inventory.count(Scanner.ITEM) <= 0 or frame.pressed.has("build"):
		close()
		return
	var step := Vector2i(int(frame.pressed.has("right")) - int(frame.pressed.has("left")),
		int(frame.pressed.has("down")) - int(frame.pressed.has("up")))
	if step != Vector2i.ZERO:
		move(step)
	elif frame.pressed.has("use"):
		choose(focus)
	elif frame.pressed.has("scan"):
		close()
		player.press_scan()
