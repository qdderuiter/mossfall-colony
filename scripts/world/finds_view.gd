class_name FindsView
extends Node3D
## Draws the hidden finds of Finds: a stone, a bottle or a crystal in the ground, with a faint sparkle
## that shows only while a player stands within Finds.SPARKLE_CELLS. Stop-gap art until find models exist.

const GLINT := preload("res://scripts/world/forage_glint.gdshader")
## Kind id -> the body's mesh size in metres (box or prism), its colour and how deep it sits in the ground.
const LOOKS := {
	"glyph_stone": {"size": Vector3(0.22, 0.26, 0.16), "color": Color(0.52, 0.56, 0.64), "sink": 0.0},
	"message_bottle": {"size": Vector3(0.10, 0.24, 0.10), "color": Color(0.35, 0.72, 0.60), "sink": 0.0},
	"buried_crystal": {"size": Vector3(0.12, 0.22, 0.12), "color": Color(1.00, 0.70, 0.30), "sink": 0.08},
}
const SPARKLE_SIZE_M := 0.5  # width of the sparkle quad
const SPARKLE_LIFT_M := 0.3  # sparkle height above the ground
const GROUND_SINK_M := 0.02  # metres the bodies sit below the ground, so they never float

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i cell -> {"body": MeshInstance3D, "sparkle": MeshInstance3D}
var _sparkle_mesh: QuadMesh
var _walker_cells: Array[Vector2i] = []  # where the players stood when the sparkles were last updated
var _sparkles_stale := true  # a find was collected, covered or uncovered since then


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "FindsView"
	_sparkle_mesh = QuadMesh.new()
	_sparkle_mesh.size = Vector2.ONE * SPARKLE_SIZE_M
	var glint := ShaderMaterial.new()
	glint.shader = GLINT
	_sparkle_mesh.material = glint
	for cell: Vector2i in world.finds.spots:
		_add_find(cell, world.finds.spots[cell])
		_refresh(cell)
	world.finds.changed.connect(_refresh)
	world.building_placed.connect(_refresh_building)
	world.building_removed.connect(_refresh_building)
	world.building_upgraded.connect(_refresh_building)


## True if the body of the find at `cell` is on screen (for tests).
func shows_find(cell: Vector2i) -> bool:
	return _nodes.has(cell) and (_nodes[cell].body as MeshInstance3D).visible


## True if the sparkle of the find at `cell` is on screen (for tests).
func shows_sparkle(cell: Vector2i) -> bool:
	return _nodes.has(cell) and (_nodes[cell].sparkle as MeshInstance3D).visible


## Shows the sparkle of each visible find that a walker on one of `from_cells` is close to; hides the rest.
func update_sparkles(from_cells: Array[Vector2i]) -> void:
	for cell: Vector2i in _nodes:
		var near := false
		for at: Vector2i in from_cells:
			near = near or Finds.in_sparkle_range(cell, at)
		(_nodes[cell].sparkle as MeshInstance3D).visible = world.finds.is_visible_at(cell) and near


func _process(_delta: float) -> void:
	var cells: Array[Vector2i] = []
	for p: Node in get_tree().get_nodes_in_group("players"):
		cells.append(world.cell_of((p as Player).global_position))
	if _sparkles_stale or cells != _walker_cells:
		_sparkles_stale = false
		_walker_cells = cells
		update_sparkles(cells)


func _add_find(cell: Vector2i, kind: String) -> void:
	var look: Dictionary = LOOKS[kind]
	var px := world.center_of(cell)
	var root := Node3D.new()
	root.position = Space.to_3d(px, terrain.height_at_px(px) - GROUND_SINK_M - float(look.sink))
	add_child(root)
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh(kind)
	body.position.y = float(look.size.y) * 0.5
	root.add_child(body)
	var sparkle := MeshInstance3D.new()
	sparkle.mesh = _sparkle_mesh
	sparkle.position.y = SPARKLE_LIFT_M
	sparkle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparkle.visible = false
	root.add_child(sparkle)
	_nodes[cell] = {"body": body, "sparkle": sparkle}


func _refresh(cell: Vector2i) -> void:
	if not _nodes.has(cell):
		return
	_sparkles_stale = true
	var shown := world.finds.is_visible_at(cell)
	(_nodes[cell].body as MeshInstance3D).visible = shown
	(_nodes[cell].sparkle as MeshInstance3D).visible = shown and (_nodes[cell].sparkle as MeshInstance3D).visible


## A building can cover or uncover a find, and an upgrade grows its footprint.
func _refresh_building(b: Building) -> void:
	for cell in b.cells():
		_refresh(cell)


## Each kind has its own silhouette: a block of stone, a bottle, a crystal point.
func _body_mesh(kind: String) -> Mesh:
	var look: Dictionary = LOOKS[kind]
	var size: Vector3 = look.size
	var mesh: Mesh
	if kind == "message_bottle":
		var bottle := CylinderMesh.new()
		bottle.top_radius = size.x * 0.5
		bottle.bottom_radius = size.x * 0.5
		bottle.height = size.y
		mesh = bottle
	elif kind == "buried_crystal":
		var prism := PrismMesh.new()
		prism.size = size
		mesh = prism
	else:
		var box := BoxMesh.new()
		box.size = size
		mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = look.color
	mesh.surface_set_material(0, mat)
	return mesh
