class_name LayoutCopy
extends RefCounted
## One player's copying and pasting of a group of buildings (#195): the Shift-drag selection, the layout that follows the
## cursor, and paying for and placing it. The layout itself is Blueprint, its ghosts are PasteGhost.

var player: Player
var pieces: Array[Dictionary] = []  # the copied layout being pasted, turned as the player turned it (see Blueprint)
var select_from := Player.NO_CELL  # where the Shift-drag selection started, NO_CELL when none is going on
var select_to := Player.NO_CELL


func _init(owner: Player) -> void:
	player = owner


## Shift-drag copying and the middle-click pipette. True when the frame belonged to one of them.
func process_mouse(frame: PlayerInput) -> bool:
	if select_from != Player.NO_CELL:
		if (frame.mouse_moved or frame.mouse_left_released) and frame.cursor_cell != Player.NO_CELL:
			select_to = frame.cursor_cell
		var let_go := not (frame.mouse_left or frame.mouse_left_pressed or frame.mouse_moved)
		if frame.mouse_right_pressed or frame.pressed.has("cancel"):
			select_from = Player.NO_CELL
		elif frame.mouse_left_released or let_go:  # let go: the release itself may have gone to a panel
			_copy_selection()
		return true
	if player.world == null or player.build_state == Player.BuildState.PAINTING or (player.build_state == Player.BuildState.MENU and not frame.mouse_middle_pressed):
		return false
	if frame.mouse_left_pressed and frame.shift and frame.cursor_cell != Player.NO_CELL:
		player.drop_stroke()
		select_from = frame.cursor_cell
		select_to = frame.cursor_cell
		return true
	if frame.mouse_middle_pressed:
		var b := player.world.building_at(frame.cursor_cell)
		if b != null:
			player.picking.pipette(b)
		return true
	return false


## Keeps the selected buildings as the copy to paste. It is saved with the settings, so it survives a restart.
func _copy_selection() -> void:
	var found := Blueprint.copy(player.world, Blueprint.rect_between(select_from, select_to))
	select_from = Player.NO_CELL
	var copied: Array[Dictionary] = found.pieces
	var skipped: Array[String] = found.skipped
	var lines: Array[String] = []
	if not copied.is_empty():
		GameSettings.copied_layout = copied
		GameSettings.save()
		lines.append(InputSetup.with_keys("Copied %d buildings, {paste_layout} pastes them" % copied.size()))
	if found.left_out > 0:
		lines.append("%d more did not fit in one copy" % found.left_out)
	if not skipped.is_empty():
		lines.append("Skipped %s: one of a kind or tied to its spot" % ", ".join(skipped))
	player.message.emit("No buildings there to copy" if lines.is_empty() else "\n".join(lines))


## Ghosts of the copied layout follow the cursor until it is placed or cancelled.
func start_paste() -> void:
	if GameSession.menu_open or player.log_open or player.screen is BuildingScreen or player.rover.is_driving():
		return
	var layout := Blueprint.sanitize(GameSettings.copied_layout)
	if layout.is_empty():
		player.message.emit("Nothing copied yet: Shift-drag over buildings to copy them")
		return
	player.close_build()
	pieces = layout
	player.cable.start = Player.NO_CELL
	player.build_state = Player.BuildState.PASTING
	player.mine_progress = 0.0


## Top-left cell of the pasted layout, so the cursor sits in the middle of it.
func paste_origin() -> Vector2i:
	return player.cursor_cell - (Blueprint.bounds(pieces) - Vector2i.ONE) / 2


## One frame of pasting: the layout follows the cursor, rotate turns it, use or a click places it.
func process(frame: PlayerInput) -> void:
	player.cursor_cell = player.pick_cursor(frame.cursor_cell)
	if player.cursor_cell != frame.cursor_cell:  # keyboard or pad: the cursor is the faced cell, not the mouse's
		player.cursor_cell += player.placing.cursor_lead(Blueprint.bounds(pieces))
	if frame.pressed.has("rotate"):
		pieces = Blueprint.rotated(pieces)
	if frame.pressed.has("use") or frame.mouse_left_pressed:
		paste_here()


## Places every piece of the pasted layout that fits and can be paid for, as one undo step, and says what the
## layout costs, what is missing and what is in the way.
func paste_here() -> void:
	if player.world == null or pieces.is_empty() or player.ask_host(Requests.Act.PASTE, [pieces, player.cursor_cell]):
		return
	var cost := Blueprint.layout_cost(pieces)
	var missing := Blueprint.missing(cost, player.count_sources())  # before anything is paid
	var entries: Array[Dictionary] = []
	var blocked := 0
	var reason := ""
	for piece in Blueprint.plan(player.world, pieces, paste_origin(), player.count_sources()):
		var error: String = piece.error
		if error == "":
			error = _build_piece(piece)
		if error == "":
			entries.append({"id": piece.id, "anchor": piece.cell, "rot": piece.rot})
		elif error != Blueprint.SHORT:
			blocked += 1
			reason = error
	if not entries.is_empty():
		player.undo.record(BuildUndo.Kind.PLACE, entries)
		player.world.power.update(player.world.buildings.values(), 0.0)  # so the new buildings count in the load
	var lines: Array[String] = ["Pasted %d of %d. Total cost: %s" % [entries.size(), pieces.size(), Buildings.list_text(cost)]]
	if not missing.is_empty():
		lines.append("Missing: %s" % Buildings.list_text(missing))
	if blocked > 0:
		lines.append("%d blocked: %s" % [blocked, reason])
	player.message.emit("\n".join(lines))


## Pays for and places one planned piece; "" when done, else why not.
func _build_piece(piece: Dictionary) -> String:
	var error := player.world.placement_error(piece.id, piece.cell, piece.rot)
	if error != "":
		return error
	var storages := Logistics.build_storages(player.world, Buildings.footprint(piece.id, piece.cell, piece.rot))
	var cost := Blueprint.piece_cost(piece.id)
	if BuildPayment.short_text(cost, player.payment.pay_sources(storages)) != "":
		return Blueprint.SHORT
	var shares := player.payment.take_cost(cost, storages)
	var b := player.world.place_building(piece.id, piece.cell, piece.rot)
	BuildPayment.note_drawn(b, shares)
	player.remember_building(Blueprint.base_id(piece.id))  # the hotbar places what the menu places, never a tier
	GameSettings.buildings_placed += 1
	PlacePulse.spawn(player.world, b)
	return ""


## Host: the paste a co-op client asked for, its pieces already checked.
func paste_for_client(layout: Array[Dictionary], cell: Vector2i) -> void:
	pieces = layout
	player.cursor_cell = cell
	paste_here()
	pieces = []
