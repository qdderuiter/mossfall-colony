class_name ForageView
extends Node3D
## Draws the wild plants of Forage: leaves from the meadow kit (assets/models/meadow) with berries,
## buds or petals made in code on top, and a twinkling glint above what is ripe. A picked plant keeps
## only its smaller, bare leaves. Stop-gap art until plant models exist.

const SHIMMER := preload("res://scripts/world/forage_shimmer.gdshader")
const GLINT := preload("res://scripts/world/forage_glint.gdshader")
## Plant id -> its look: kit leaves and their scale, then the ripe parts (count, radius and height in
## metres, ring radius, squash = height relative to width) and their colour.
const LOOKS := {
	"moss_berry": {"leaves": "rosette", "scale": 1.6, "count": 6, "radius": 0.085, "ring": 0.17,
		"height": 0.34, "squash": 1.0, "color": Color(0.46, 0.27, 0.78)},
	"sun_herb": {"leaves": "lime", "scale": 1.5, "count": 5, "radius": 0.065, "ring": 0.14,
		"height": 0.45, "squash": 1.7, "color": Color(1.0, 0.76, 0.16)},
	"glow_petal": {"leaves": "tuft", "scale": 1.4, "count": 5, "radius": 0.11, "ring": 0.13,
		"height": 0.40, "squash": 0.45, "color": Color(1.0, 0.47, 0.72)},
}
const BARE_SCALE := 0.75  # leaves of a picked plant, relative to the ripe ones
const HEIGHT_STEP_M := 0.05  # every other ripe part sits this much higher, so they don't line up
const SEGMENTS := 8  # sphere detail: the parts are a few pixels wide
const GLINT_SIZE_M := 0.62  # width of the glint quad
const GLINT_LIFT_M := 0.36  # glint height above the ripe parts
const LEAF_SINK_M := 0.02  # metres the roots sit below the ground

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i cell -> {"leaves": MeshInstance3D, "ripe": Node3D}
var _leaf_meshes := {}  # kit id -> Mesh
var _ripe_meshes := {}  # plant id -> ArrayMesh
var _glint_mesh: QuadMesh


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "ForageView"
	_glint_mesh = QuadMesh.new()
	_glint_mesh.size = Vector2.ONE * GLINT_SIZE_M
	var glint := ShaderMaterial.new()
	glint.shader = GLINT
	_glint_mesh.material = glint
	for cell: Vector2i in world.forage.plants:
		_add_plant(cell, world.forage.plants[cell])
		_refresh(cell)
	world.forage.changed.connect(_refresh)
	world.building_placed.connect(_refresh_building)
	world.building_removed.connect(_refresh_building)
	world.building_upgraded.connect(_refresh_building)
	world.deposit_depleted.connect(_refresh)
	world.deposit_restored.connect(_refresh)


## True if the ripe parts of the plant at `cell` are on screen (for tests).
func shows_ripe(cell: Vector2i) -> bool:
	return _nodes.has(cell) and (_nodes[cell].ripe as Node3D).visible


## How many of the drawn ripe parts of the plant at `cell` shimmer (for tests).
func shimmer_count(cell: Vector2i) -> int:
	if not shows_ripe(cell):
		return 0
	var total := 0
	for part: MeshInstance3D in (_nodes[cell].ripe as Node3D).get_children():
		var mat := part.mesh.surface_get_material(0) as ShaderMaterial
		if mat != null and (mat.shader == SHIMMER or mat.shader == GLINT):
			total += 1
	return total


## True if any part of the plant at `cell` is drawn (for tests).
func shows_plant(cell: Vector2i) -> bool:
	return _nodes.has(cell) and (_nodes[cell].leaves as Node3D).visible


func _add_plant(cell: Vector2i, id: String) -> void:
	var look: Dictionary = LOOKS[id]
	var px := world.center_of(cell)
	var at := Space.to_3d(px, terrain.height_at_px(px) - LEAF_SINK_M)
	var leaves := MeshInstance3D.new()
	leaves.mesh = _leaf_mesh(look.leaves)
	leaves.position = at
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(leaves)
	var ripe := Node3D.new()
	ripe.position = at
	add_child(ripe)
	var fruit := MeshInstance3D.new()
	fruit.mesh = _ripe_mesh(id)
	ripe.add_child(fruit)
	var glint := MeshInstance3D.new()
	glint.mesh = _glint_mesh
	glint.position.y = float(look.height) + GLINT_LIFT_M
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ripe.add_child(glint)
	_nodes[cell] = {"leaves": leaves, "ripe": ripe}


func _refresh(cell: Vector2i) -> void:
	if not _nodes.has(cell):
		return
	var id: String = world.forage.plants[cell]
	var shown := world.forage.is_visible_at(cell)
	var picked := world.forage.is_picked(cell)
	var leaves: MeshInstance3D = _nodes[cell].leaves
	leaves.visible = shown
	leaves.scale = Vector3.ONE * float(LOOKS[id].scale) * (BARE_SCALE if picked else 1.0)
	(_nodes[cell].ripe as Node3D).visible = shown and not picked


## A building can cover or uncover several plants, and an upgrade grows its footprint.
func _refresh_building(b: Building) -> void:
	for cell in b.cells():
		_refresh(cell)


func _leaf_mesh(kit_id: String) -> Mesh:
	if not _leaf_meshes.has(kit_id):
		var model := ModelLoader.instance(MeadowScatter.KIT_DIR + kit_id + ".glb")
		var found := ModelLoader.mesh_instances(model)
		_leaf_meshes[kit_id] = found[0].mesh if not found.is_empty() else null
		model.free()
	return _leaf_meshes[kit_id]


## One mesh holding the ring of berries, buds or petals of a plant.
func _ripe_mesh(id: String) -> ArrayMesh:
	if _ripe_meshes.has(id):
		return _ripe_meshes[id]
	var look: Dictionary = LOOKS[id]
	var ball := SphereMesh.new()
	ball.radius = look.radius
	ball.height = float(look.radius) * 2.0
	ball.radial_segments = SEGMENTS
	ball.rings = SEGMENTS / 2
	var st := SurfaceTool.new()
	var count: int = look.count
	for i in count:
		var angle := TAU * i / count
		var offset := Vector3(cos(angle) * float(look.ring), float(look.height) + (i % 2) * HEIGHT_STEP_M,
			sin(angle) * float(look.ring))
		st.append_from(ball, 0, Transform3D(Basis.from_scale(Vector3(1.0, look.squash, 1.0)), offset))
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = SHIMMER
	mat.set_shader_parameter("tint", look.color)
	mesh.surface_set_material(0, mat)
	_ripe_meshes[id] = mesh
	return mesh
