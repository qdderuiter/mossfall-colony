class_name BuildGhost
extends Node3D
## The translucent copy of the building a player is placing: it snaps to the cursor cell, turns green when
## the spot is valid and affordable and red when not, and outlines the footprint cells on the ground.
## Drone hubs also show their range. One ghost per player; it only reads the player.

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
const TAG_LIFT := 0.6  # metres between the model top and the tag
const DEFAULT_TOP := 2.0  # tag height when a model has no meshes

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


func setup(p_player: Player, p_world: World, p_terrain: TerrainView) -> void:
	player = p_player
	world = p_world
	terrain = p_terrain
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
	visible = false


## Fill with a bright border, tinted by the material colour.
func _outline_texture() -> ImageTexture:
	var img := Image.create(OUTLINE_TEX, OUTLINE_TEX, false, Image.FORMAT_RGBA8)
	for y in OUTLINE_TEX:
		for x in OUTLINE_TEX:
			var edge := mini(mini(x, y), mini(OUTLINE_TEX - 1 - x, OUTLINE_TEX - 1 - y)) < OUTLINE_BORDER
			img.set_pixel(x, y, Color(1, 1, 1, BORDER_ALPHA if edge else FILL_ALPHA))
	return ImageTexture.create_from_image(img)


## Where the player's tag over the ghost should hang (3D).
func tag_position() -> Vector3:
	return Space.to_3d(_centre_px, terrain.height_at_px(_centre_px) + _top + TAG_LIFT)


func _process(_delta: float) -> void:
	var active := player != null and is_instance_valid(player) and player.build_state == Player.BuildState.PLACING
	visible = active
	if not active:
		return
	var id := player.placing_id
	if id != _model_id:
		_rebuild(id)
	var rot := player.placing_rot
	var anchor := player.ghost_anchor()
	var size := Buildings.size_of(id, rot)
	_centre_px = world.center_of(anchor) + Vector2(size - Vector2i.ONE) * World.TILE / 2.0
	position = Space.to_3d(_centre_px, terrain.height_at_px(_centre_px))
	_model.rotation.y = rot * -PI / 2.0
	var tint := VALID if player.ghost_valid() else INVALID
	_model_mat.albedo_color = Color(tint, ALPHA)
	_model_mat.emission = tint
	var valid := player.ghost_valid()
	var cells := Buildings.footprint(id, anchor, rot)
	for i in _cells.size():
		var on := i < cells.size()
		_cells[i].visible = on
		if on:
			var cell_tint := VALID if valid else (WAITING_CELL if player.ghost_cell_ok(cells[i]) else BLOCKED_CELL)
			(_cells[i].material_override as StandardMaterial3D).albedo_color = cell_tint
			var px := world.center_of(cells[i])
			_cells[i].global_position = Space.to_3d(px, terrain.height_at_px(px) + CELL_LIFT)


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
	var cell_count := Buildings.size_of(id, 0).x * Buildings.size_of(id, 0).y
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
	_build_rings(id)


## Range rings: a square for the drone hub.
func _build_rings(id: String) -> void:
	var tile := float(World.TILE)
	if id == "drone_hub":
		var half := (HUB.RADIUS + 0.5) * tile * Space.PX_TO_M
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
