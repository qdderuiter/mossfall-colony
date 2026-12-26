class_name BuildPicking
extends RefCounted
## One player's picking of what to build again: the recent buildings behind the hotbar, and the copy key that takes a
## building from the world (the pipette). Both end in Player.start_placing.

var player: Player
var recent: Array[String] = []  # building ids placed, newest first, no duplicates, at most Player.HOTBAR_SIZE


func _init(owner: Player) -> void:
	player = owner


## Moves `id` to the front of the recent buildings, dropping the oldest past HOTBAR_SIZE.
func remember(id: String) -> void:
	recent.erase(id)
	recent.push_front(id)
	if recent.size() > Player.HOTBAR_SIZE:
		recent.pop_back()


## Starts placing the building in hotbar slot `slot` (0-based). One the player can't pay for still
## starts placing, as in the build dock, and says what is missing. A client starts when the host answers.
func use_hotbar(slot: int) -> void:
	if GameSession.menu_open or player.log_open or player.screen is BuildingScreen or slot >= recent.size():
		return
	if player.ask_host(Requests.Act.HOTBAR, [slot]):
		return
	var id := recent[slot]
	player.start_placing(id)
	var missing := Buildings.missing_text(id, player.inventory, player.count_sources())
	if missing != "":
		player.message.emit(missing)


## The building the copy key picks, null when there is none: the one under the mouse if it moved since this player
## last walked, else, while placing or pasting, the one under the placement cursor.
func pipette_target() -> Building:
	var world := player.world
	var state := player.build_state
	if world == null or state == Player.BuildState.MENU or state == Player.BuildState.PAINTING:
		return null
	var cam := player.get_viewport().get_camera_3d()
	var cell := Player.NO_CELL
	if player._pointer_at != Player.NO_POINTER and cam != null:
		cell = CameraRig.mouse_cell(cam, world, player._pointer_at, player.global_position)
	if cell == Player.NO_CELL and state != Player.BuildState.NONE:
		# while placing, what is aimed at (mouse or faced cell), not the middle of a footprint shifted ahead of it
		cell = player.pick_cursor(player._input_frame.cursor_cell) if state == Player.BuildState.PLACING else player.cursor_cell
	return world.building_at(cell) if cell != Player.NO_CELL else null


## Starts placing another `b`, turned the same way. A drill or home tier gives the building it grows from.
func pipette(b: Building) -> void:
	var id := Blueprint.base_id(b.id)
	if not Buildings.menu_ids().has(id):
		player.message.emit("The %s can't be built" % Buildings.def(b.id).name.to_lower())
		return
	player.start_placing(id)
	player.placing_rot = b.rot if Buildings.is_rotatable(id) else 0
	if id != b.id:
		player.message.emit("Placing a %s: %s is an upgrade" % [Buildings.def(id).name, Buildings.def(b.id).name])
