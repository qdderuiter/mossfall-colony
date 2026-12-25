class_name PasteGhost
extends Node3D
## The multi ghost of a layout being pasted (#195): one BuildGhost per piece, green where it would be placed and red
## where not. Also marks the cells of a Shift-drag selection. One per player; it only reads the player.

const TAG_LIFT := 2.6  # metres above the ground under the cursor, clear of most models
const SELECTION_COLOR := Color(0.4, 0.9, 1.0, 0.35)

var player: Player
var world: World
var terrain: TerrainView
var plan: Array[Dictionary] = []  # this frame's Blueprint.plan while pasting, else empty; the HUD reads it
var _pieces: Array[BuildGhost] = []  # one per piece of the layout, by the piece's index
var _selection := MultiMeshInstance3D.new()
var _selected := Rect2i()  # the cells `_selection` covers now


func setup(p_player: Player, p_world: World, p_terrain: TerrainView) -> void:
	player = p_player
	world = p_world
	terrain = p_terrain
	name = "PasteGhost%d" % player.player_index
	add_to_group("paste_ghosts")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * Space.CELL_M * BuildGhost.CELL_FILL
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = SELECTION_COLOR
	plane.material = mat
	_selection.multimesh = MultiMesh.new()
	_selection.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_selection.multimesh.mesh = plane
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_selection)


## Where the player's tag over the pasted layout should hang (3D).
func tag_position() -> Vector3:
	var px := world.center_of(player.cursor_cell)
	return Space.to_3d(px, terrain.height_at_px(px) + TAG_LIFT)


func _process(_delta: float) -> void:
	var alive := player != null and is_instance_valid(player)
	visible = alive and not GameSession.photo_open
	_update_pieces(alive and player.build_state == Player.BuildState.PASTING)
	_update_selection(alive and player.layouts.select_from != Player.NO_CELL)


func _update_pieces(pasting: bool) -> void:
	plan.clear()
	if pasting:
		plan = Blueprint.plan(world, player.layouts.pieces, player.layouts.paste_origin(), player.count_sources())
	while _pieces.size() < plan.size():
		var ghost := BuildGhost.new()
		add_child(ghost)
		ghost.setup(player, world, terrain, true)
		_pieces.append(ghost)
	for i in range(plan.size(), _pieces.size()):
		_pieces[i].visible = false
	for piece in plan:
		_pieces[piece.index].show_piece(piece.id, piece.cell, piece.rot, piece.error == "")


func _update_selection(selecting: bool) -> void:
	_selection.visible = selecting
	if not selecting:
		return
	var area := Blueprint.rect_between(player.layouts.select_from, player.layouts.select_to)
	if area == _selected:
		return
	_selected = area
	_selection.multimesh.instance_count = area.get_area()
	for i in area.get_area():
		var cell := area.position + Vector2i(i % area.size.x, i / area.size.x)
		var px := world.center_of(cell)
		var at := Space.to_3d(px, terrain.height_at_px(px) + BuildGhost.CELL_LIFT)
		_selection.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
