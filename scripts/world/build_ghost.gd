class_name BuildGhost
extends Node3D
## The translucent copy of the building a player is placing: it snaps to the cursor cell, turns green when
## the spot is valid and affordable and red when not, and outlines the footprint cells on the ground.
## Drone hubs also show their range, and producers an arrow to the neighbour they would push output into.
## One ghost per player; it only reads the player. PasteGhost uses more of them, one per piece of a pasted layout,
## which show what they are told instead (`show_piece`).

const ALPHA := 0.45  # model opacity
const VALID := Color(0.45, 1.0, 0.55)
const INVALID := Color(1.0, 0.4, 0.35)
const BLOCKED_CELL := Color(1.0, 0.25, 0.2)  # a footprint cell that is in the way
const WAITING_CELL := Color(1.0, 0.75, 0.3)  # a free cell while something else (cost, rule) says no
const EMISSION := 0.3  # keeps the ghost readable at night
const CELL_FILL := 0.94  # footprint quad size as a fraction of a cell
const CELL_LIFT := 0.08  # metres above the terrain
const OUTLINE_TEX := 32  # footprint outline texture size in px
const OUTLINE_BORDER := 2
const FILL_ALPHA := 0.28
const BORDER_ALPHA := 0.95
const RING_WIDTH := 0.07  # metres
const RING_LIFT := 0.15
const RING_COLOR := Color(0.4, 0.9, 1.0, 0.55)
const LINK_WIDTH := 0.05  # metres, thin line to each building the ghost would join
const LINK_LIFT := 1.2  # metres above the ground, about pole-top height
const LINK_COLOR := Color(1.0, 0.85, 0.4, 0.8)
const BONUS_LINK_COLOR := Color(0.5, 1.0, 0.4, 0.95)  # green, apart from the yellow power lines
const BONUS_LINK_WIDTH := 4.0  # times a power line, so the pairing reads over it
const LINK_MIN := 0.01  # metres, shorter links are not drawn
const LINK_POOL := 16  # most link lines drawn at once
const TAG_LIFT := 0.6  # metres between the model top and the tag
const DEFAULT_TOP := 2.0  # tag height when a model has no meshes
const ARROW_SIZE := Vector3(0.6, 0.55, 0.08)  # metres: width, length, thickness of the hand-off arrow
const ARROW_LIFT := 0.5  # metres above the terrain
const ARROW_COLOR := Color(0.1, 0.45, 1.0, 0.95)  # blue, apart from the yellow link lines and the green ghost
const COST_MISSING := Color(1.0, 0.45, 0.4)  # readable red/coral for unaffordable ingredients
const COST_OK := Color(0.94, 0.98, 1.0)  # neutral/bright for affordable ingredients
const DEPOSIT_LEAD := "On:"
const NO_DEPOSIT_TEXT := "No deposit here"
const HINT_TEXT := "{use} place, {rotate} rotate"  # key names filled in by InputSetup.with_keys
const UPGRADE_HINT := "Upgrade: keeps drones and settings"
const HINT_LIMIT := 3  # show placement controls hint only for the first 3 placements

const HUB := preload("res://scripts/buildings/drone_hub.gd")

var player: Player
var world: World
var terrain: TerrainView
var _model: Node3D
var _model_id := ""
var _top := DEFAULT_TOP
var _cells: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _model_mat := StandardMaterial3D.new()
var _cell_mat := StandardMaterial3D.new()
var _ring_mat := StandardMaterial3D.new()
var _centre_px := Vector2.ZERO
var _links: Array[MeshInstance3D] = []
var _link_mat := StandardMaterial3D.new()
var _link_hint := ""
var _bonus_links: Array[MeshInstance3D] = []  # to the buildings this one would pair with
var _bonus_mat := StandardMaterial3D.new()
var _bonus_hint := ""
var _link_unit := BoxMesh.new()  # one metre long, scaled to each link
var _arrow := MeshInstance3D.new()  # on the edge the output would leave by
var _is_piece := false


func setup(p_player: Player, p_world: World, p_terrain: TerrainView, is_piece := false) -> void:
	player = p_player
	world = p_world
	terrain = p_terrain
	_is_piece = is_piece
	if is_piece:
		set_process(false)
	else:
		name = "BuildGhost%d" % player.player_index
		add_to_group("build_ghosts")
	_model_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_model_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS  # one clean shell, no inner parts showing through
	_model_mat.emission_enabled = true
	_model_mat.emission_energy_multiplier = EMISSION
	_cell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cell_mat.albedo_texture = _outline_texture()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true  # rings stay visible over hills
	_ring_mat.albedo_color = RING_COLOR
	_link_unit.size = Vector3(LINK_WIDTH, LINK_WIDTH, 1.0)
	_link_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_link_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_link_mat.no_depth_test = true
	_link_mat.albedo_color = LINK_COLOR
	_bonus_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bonus_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bonus_mat.no_depth_test = true
	_bonus_mat.albedo_color = BONUS_LINK_COLOR
	_build_arrow()
	visible = false


## A flat triangle lying on the ground, pointing north until `_update_arrow` turns it.
func _build_arrow() -> void:
	var prism := PrismMesh.new()
	prism.size = ARROW_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = ARROW_COLOR
	_arrow.mesh = prism
	_arrow.material_override = mat
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)
	_arrow.top_level = true
	_arrow.visible = false


## Fill with a bright border, tinted by the material colour.
func _outline_texture() -> ImageTexture:
	var img := Image.create(OUTLINE_TEX, OUTLINE_TEX, false, Image.FORMAT_RGBA8)
	for y in OUTLINE_TEX:
		for x in OUTLINE_TEX:
			var edge := mini(mini(x, y), mini(OUTLINE_TEX - 1 - x, OUTLINE_TEX - 1 - y)) < OUTLINE_BORDER
			img.set_pixel(x, y, Color(1, 1, 1, BORDER_ALPHA if edge else FILL_ALPHA))
	return ImageTexture.create_from_image(img)


## PowerGrid.NO_POWER_HINT while the ghost is a powered building with nothing to connect to, else "".
func link_hint() -> String:
	return _link_hint


## Formats a building cost dictionary into compact `have/need` tag segments.
static func format_cost_parts(cost: Dictionary, have_fn: Callable) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	for item: String in cost:
		var need: int = cost[item]
		var have: int = int(have_fn.call(item))
		var missing := have < need
		parts.append({
			"item": item,
			"icon": item,
			"have": have,
			"need": need,
			"missing": missing,
			"text": "%s %d/%d" % [Items.item_name(item), have, need],
			"color": COST_MISSING if missing else COST_OK,
		})
	return parts


## Formats the deposit line for a drill ghost using the real item name from Items.DEPOSITS and purity key.
static func format_deposit_part(deposit_type: String, purity: String, show_name := true, show_icon := true) -> Dictionary:
	if deposit_type == "" or Items.is_tree(deposit_type) or not Items.DEPOSITS.has(deposit_type):
		return {
			"item": "",
			"have": 0,
			"need": 0,
			"missing": true,
			"text": NO_DEPOSIT_TEXT,
			"color": COST_MISSING,
			"own_row": true,
		}
	if not show_name and not show_icon:
		return {}
	var item_id: String = Items.DEPOSITS[deposit_type].item
	var part := {
		"item": item_id,
		"have": 0,
		"need": 0,
		"missing": false,
		"lead": DEPOSIT_LEAD,
		"text": "%s (%s)" % [Items.item_name(item_id), purity] if show_name else "",
		"color": COST_OK,
		"own_row": true,
	}
	if show_icon:
		part["icon"] = item_id  # the HUD draws this item's inventory icon
	return part


## Deposit label for drill-style ghosts at the current cursor cell, or {} for other buildings.
func deposit_part() -> Dictionary:
	if player == null or world == null or player.placing_id == "":
		return {}
	if Buildings.place_rule(player.placing_id) != "deposit":
		return {}
	var anchor := player.ghost_anchor()
	var dep: Dictionary = world.gen.deposits.get(anchor, {})
	var dep_type := str(dep.get("type", ""))
	var purity := world.gen.purity_at(anchor) if dep_type != "" and not Items.is_tree(dep_type) else ""
	return format_deposit_part(dep_type, purity, GameSettings.drill_deposit_name, GameSettings.drill_deposit_icon)


## Cost breakdown for the currently selected building at the ghost's anchor, counting player + storage.
## Drill ghosts start with the deposit and purity label, which the HUD puts on its own row above the cost.
func cost_parts() -> Array[Dictionary]:
	if player == null or world == null or player.placing_id == "":
		return []
	var sources := player.count_sources()
	var parts := format_cost_parts(player.placing_cost(),
		func(item: String) -> int: return Recipes.in_stock(item, sources))
	var dep := deposit_part()
	if not dep.is_empty():
		parts.insert(0, dep)
	return parts


## Short placement controls hint for the first HINT_LIMIT placements, else "". An upgrade card always says what it does.
func placement_hint() -> String:
	if player != null and player.placing_id != "" and Buildings.upgrade_from(player.placing_id) != "":
		return UPGRADE_HINT
	return InputSetup.with_keys(HINT_TEXT, player) if GameSettings.buildings_placed < HINT_LIMIT else ""


## Where the player's tag over the ghost should hang (3D).
func tag_position() -> Vector3:
	return Space.to_3d(_centre_px, terrain.height_at_px(_centre_px) + _top + TAG_LIFT)


func _process(_delta: float) -> void:
	var active := player != null and is_instance_valid(player) and player.build_state == Player.BuildState.PLACING
	visible = active and not GameSession.photo_open
	if not active:
		return
	var id := player.placing_id
	var rot := player.placing_rot
	var anchor := player.ghost_anchor()
	var valid := player.ghost_valid()
	_pose(id, anchor, rot, VALID if valid else INVALID, player.ghost_cells(),
		func(c: Vector2i) -> Color: return VALID if valid else (WAITING_CELL if player.ghost_cell_ok(c) else BLOCKED_CELL))
	_update_links(id, anchor, rot)
	_update_bonus_links(id, anchor, rot)
	_update_arrow(id, anchor, Buildings.size_of(id, rot))


## A piece of a pasted layout: `id` on `anchor`, green when it would be placed and red when not.
func show_piece(id: String, anchor: Vector2i, rot: int, ok: bool) -> void:
	visible = true
	var tint := VALID if ok else INVALID
	_pose(id, anchor, rot, tint, Buildings.footprint(id, anchor, rot), func(_c: Vector2i) -> Color: return tint)


## Puts the model of `id` on `anchor` in `tint`, and a footprint square on each of `cells` in `cell_tint` of it.
func _pose(id: String, anchor: Vector2i, rot: int, tint: Color, cells: Array[Vector2i], cell_tint: Callable) -> void:
	if id != _model_id:
		_rebuild(id)
	var size := Buildings.size_of(id, rot)
	_centre_px = world.center_of(anchor) + Vector2(size - Vector2i.ONE) * World.TILE / 2.0
	position = Space.to_3d(_centre_px, terrain.height_at_px(_centre_px))
	_model.rotation.y = rot * -PI / 2.0
	_model_mat.albedo_color = Color(tint, ALPHA)
	_model_mat.emission = tint
	for i in _cells.size():
		var on := i < cells.size()
		_cells[i].visible = on
		if on:
			(_cells[i].material_override as StandardMaterial3D).albedo_color = cell_tint.call(cells[i])
			var px := world.center_of(cells[i])
			_cells[i].global_position = Space.to_3d(px, terrain.height_at_px(px) + CELL_LIFT)


## Shows the arrow where the placed building would hand its output off, if anywhere.
func _update_arrow(id: String, anchor: Vector2i, size: Vector2i) -> void:
	var target := {}
	if GameSettings.adjacent_handoff:
		var items := Logistics.preview_outputs(world, id, anchor)
		target = world.logistics.adjacent_target(world, anchor, size, items)
	_arrow.visible = not target.is_empty()
	if target.is_empty():
		return
	var side: Vector2i = target.side
	var px := world.center_of(target.cell) - Vector2(side) * World.TILE / 2.0  # middle of the shared edge
	_arrow.position = Space.to_3d(px, terrain.height_at_px(px) + ARROW_LIFT)
	_arrow.rotation = Vector3(-PI / 2.0, atan2(-side.x, -side.y), 0.0)  # tip flat, then yawed from north


## Is the hand-off arrow showing?
func has_push_arrow() -> bool:
	return _arrow.visible


## What placing here would gain from the building beside it, "" for nothing.
func bonus_hint() -> String:
	return _bonus_hint


## Thin lines from the ghost to every building it would join, and the missing-link hint.
func _update_links(id: String, anchor: Vector2i, rot: int) -> void:
	var preview := world.power.preview(id, anchor, rot)
	_link_hint = preview.hint
	var links: Array = preview.links
	for i in LINK_POOL:
		var on := i < links.size()
		_links[i].visible = on
		if on:
			_stretch_link(_links[i], links[i], 1.0)


## A thick line to each building the ghost would pair with, before it is placed.
func _update_bonus_links(id: String, anchor: Vector2i, rot: int) -> void:
	var partners := Logistics.neighbour_partners(world, id, anchor, Buildings.size_of(id, rot))
	_bonus_hint = Logistics.pairing_text(id, partners)
	for i in _bonus_links.size():
		_bonus_links[i].visible = i < partners.size()
		if i < partners.size():
			_stretch_link(_bonus_links[i], partners[i], BONUS_LINK_WIDTH)


## Is a pairing line showing?
func has_bonus_link() -> bool:
	return _bonus_links.any(func(l: MeshInstance3D) -> bool: return l.visible)


func _stretch_link(line: MeshInstance3D, to: Building, width: float) -> void:
	var target: Vector3 = Space.to_3d(to.global_position, 0.0)
	var from := Space.to_3d(_centre_px, 0.0)
	from.y = terrain.height_at_px(_centre_px) + LINK_LIFT
	target.y = terrain.height_at_px(to.global_position) + LINK_LIFT
	var length := from.distance_to(target)
	if length < LINK_MIN:
		line.visible = false
		return
	line.look_at_from_position((from + target) * 0.5, target)
	line.scale = Vector3(width, width, length)


func _rebuild(id: String) -> void:
	_model_id = id
	if _model != null:
		_model.queue_free()
	for c in _cells:
		c.queue_free()
	for r in _rings:
		r.queue_free()
	_cells.clear()
	_rings.clear()
	for l in _links:
		l.queue_free()
	_links.clear()
	for l in _bonus_links:
		l.queue_free()
	_bonus_links.clear()
	for i in 0 if _is_piece else Logistics.NEIGHBOUR_BONUS.size() * 2:  # a ghost rarely touches more partners
		var bonus_line := MeshInstance3D.new()
		bonus_line.mesh = _link_unit
		bonus_line.material_override = _bonus_mat
		bonus_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bonus_line)
		bonus_line.top_level = true
		bonus_line.visible = false
		_bonus_links.append(bonus_line)
	for i in 0 if _is_piece else LINK_POOL:
		var line := MeshInstance3D.new()
		line.mesh = _link_unit
		line.material_override = _link_mat
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
		line.top_level = true
		line.visible = false
		_links.append(line)
	var path: String = Buildings.def(id).get("model", "")
	_model = ModelLoader.instance(path) if path != "" else Node3D.new()
	add_child(_model)
	var box := AABB()
	var first := true
	for mi in ModelLoader.mesh_instances(_model):
		mi.material_override = _model_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		box = mi.global_transform * mi.get_aabb() if first else box.merge(mi.global_transform * mi.get_aabb())
		first = false
	_top = box.end.y if not first else DEFAULT_TOP
	var cell_count := CableRoute.MAX_CELLS if id == Buildings.CABLE and not _is_piece \
		else Buildings.size_of(id, 0).x * Buildings.size_of(id, 0).y
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * Space.CELL_M * CELL_FILL
	for i in cell_count:
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = _cell_mat.duplicate()  # one each, so a blocked cell can be red alone
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.top_level = true
		_cells.append(mi)
	if not _is_piece:  # a layout full of range rings would hide the layout
		_build_rings(id)


## Range rings: a square for the drone hub and for what a power pole reaches.
func _build_rings(id: String) -> void:
	var tile := float(World.TILE)
	var cells := 0.0
	if Buildings.counts_as(id, "drone_hub"):
		cells = HUB.RADIUS
	elif id == "power_pole":
		cells = Buildings.POLE_REACH
	if cells > 0.0:
		var half := (cells + 0.5) * tile * Space.PX_TO_M
		for side in 4:
			var length := half * 2.0 + RING_WIDTH
			var box := BoxMesh.new()
			box.size = Vector3(length, RING_WIDTH * 0.3, RING_WIDTH) if side < 2 else Vector3(RING_WIDTH, RING_WIDTH * 0.3, length)
			var offset := Vector3(0, 0, half * (1.0 if side % 2 == 0 else -1.0)) if side < 2 \
				else Vector3(half * (1.0 if side % 2 == 0 else -1.0), 0, 0)
			_add_ring(box, offset)


func _add_ring(mesh: Mesh, offset: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _ring_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = offset + Vector3(0.0, RING_LIFT, 0.0)
	_rings.append(mi)
