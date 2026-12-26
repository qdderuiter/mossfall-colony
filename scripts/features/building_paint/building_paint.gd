class_name BuildingPaint
extends RefCounted
## One player's painting of buildings (#244): the active swatch, and recolouring one building or every one of its type.

var player: Player
var swatch := ""  # hex without '#', or "" to reset a building to its own colour


func _init(owner: Player) -> void:
	player = owner


## Starts painting with swatch `hex` (or "" to reset buildings back to their default accent).
func start(hex: String) -> void:
	swatch = ModelLoader.normalize_paint_hex(hex)
	player.placing_id = ""
	player.build_state = Player.BuildState.PAINTING
	player.mine_progress = 0.0
	player.placing.update_zone_hint()


## One frame of painting: the cursor follows the mouse or the faced cell, and use or a click paints there.
func process(frame: PlayerInput) -> void:
	player.cursor_cell = player.pick_cursor(frame.cursor_cell)
	if frame.pressed.has("use") or frame.mouse_left_pressed:
		paint_at(player.cursor_cell, frame.shift)


## Paints the building at `cell` (or every building of its type when `all_of_type` is true).
## No cost, no gameplay effect, and supports one-step undo. Returns buildings changed.
func paint_at(cell: Vector2i, all_of_type: bool) -> int:
	var world := player.world
	if world == null:
		return 0
	var target := world.building_at(cell)
	if target == null or player.ask_host(Requests.Act.PAINT, [cell, swatch, all_of_type]):
		return 0
	if not target.can_paint():
		player.message.emit("%s can't be painted" % Buildings.def(target.id).name)
		return 0
	var next_hex := ModelLoader.normalize_paint_hex(swatch)
	var targets: Array[Building] = []
	if all_of_type:
		for b: Building in world.buildings.values():
			if b.id == target.id and not targets.has(b):
				targets.append(b)
	else:
		targets.append(target)
	var entries: Array[Dictionary] = []
	for b: Building in targets:
		if b.paint_color == next_hex:
			continue
		entries.append({"cell": b.cell, "id": b.id, "old": b.paint_color, "new": next_hex})
		b.set_paint(next_hex)
	if entries.is_empty():
		return 0
	player.undo.record(BuildUndo.Kind.PAINT, entries)
	var label: String = Buildings.def(target.id).name
	var count_text := " x%d" % entries.size() if entries.size() > 1 else ""
	if next_hex == "":
		player.message.emit("Reset paint on %s%s" % [label, count_text])
	else:
		player.message.emit("Painted %s %s%s" % [label, ModelLoader.paint_name(next_hex), count_text])
	return entries.size()
