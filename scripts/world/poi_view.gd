class_name PoiView
extends Node3D
## Draws the points of interest of Poi from a few primitive meshes each, with a glint while one is unopened.
## Stop-gap art until the site models exist (#332, #333).

const GLINT := preload("res://scripts/world/forage_glint.gdshader")
const GROUND_SINK_M := 0.03  # metres the sites sit below the ground, so they never float
const GLINT_SIZE_M := 0.7
const RING_STONES := 7  # standing stones of the ruin ring
const RING_RADIUS_M := 0.75
const RING_GAP_RAD := 0.4  # turns the ring so its opening does not face the camera
const GLOW_ENERGY := 1.6
## Colour key -> albedo; "glow" is also lit from within.
const COLORS := {
	"hull": Color(0.86, 0.84, 0.76),
	"dark": Color(0.20, 0.22, 0.26),
	"orange": Color(0.93, 0.48, 0.18),
	"stone": Color(0.56, 0.55, 0.62),
	"rock": Color(0.38, 0.30, 0.30),
	"glow": Color(0.35, 0.92, 0.95),
}
## Kind id -> parts as [shape, size in metres, position, rotation in degrees, colour key]. A cylinder's size is
## (diameter, length, diameter); the ruin ring's stones are added by `_ring_parts`.
const LOOKS := {
	"wrecked_pod": [
		["cylinder", Vector3(0.75, 1.30, 0.75), Vector3(0.0, 0.26, 0.0), Vector3(0.0, 25.0, 78.0), "hull"],
		["cylinder", Vector3(0.80, 0.16, 0.80), Vector3(-0.22, 0.32, 0.10), Vector3(0.0, 25.0, 78.0), "orange"],
		["prism", Vector3(0.42, 0.55, 0.08), Vector3(0.45, 0.62, -0.20), Vector3(0.0, 25.0, -18.0), "orange"],
		["box", Vector3(0.40, 0.06, 0.30), Vector3(-0.55, 0.06, 0.45), Vector3(12.0, -30.0, 8.0), "dark"],
	],
	"survey_station": [
		["box", Vector3(0.80, 0.50, 0.65), Vector3(-0.15, 0.25, 0.0), Vector3(0.0, 15.0, 0.0), "hull"],
		["box", Vector3(0.90, 0.08, 0.75), Vector3(-0.15, 0.54, 0.0), Vector3(0.0, 15.0, 6.0), "dark"],
		["cylinder", Vector3(0.07, 1.60, 0.07), Vector3(0.48, 0.80, -0.20), Vector3(0.0, 0.0, -7.0), "dark"],
		["cylinder", Vector3(0.50, 0.07, 0.50), Vector3(0.60, 1.58, -0.20), Vector3(55.0, 0.0, -25.0), "orange"],
		["box", Vector3(0.24, 0.22, 0.04), Vector3(-0.08, 0.24, 0.35), Vector3(0.0, 15.0, 0.0), "dark"],
	],
	"ruin_ring": [
		["box", Vector3(0.42, 0.14, 0.30), Vector3(0.0, 0.07, 0.0), Vector3(0.0, 35.0, 0.0), "stone"],
	],
	"glowing_grotto": [
		["box", Vector3(0.40, 1.00, 0.70), Vector3(-0.52, 0.45, 0.0), Vector3(0.0, 8.0, -14.0), "rock"],
		["box", Vector3(0.40, 0.90, 0.70), Vector3(0.52, 0.40, 0.0), Vector3(0.0, -8.0, 16.0), "rock"],
		["box", Vector3(1.20, 0.40, 0.75), Vector3(0.0, 1.02, -0.02), Vector3(0.0, 0.0, 6.0), "rock"],
		["box", Vector3(0.70, 0.85, 0.10), Vector3(0.0, 0.42, -0.18), Vector3.ZERO, "glow"],
		["prism", Vector3(0.14, 0.38, 0.14), Vector3(-0.22, 0.19, 0.30), Vector3(0.0, 0.0, 10.0), "glow"],
		["prism", Vector3(0.12, 0.26, 0.12), Vector3(0.26, 0.13, 0.42), Vector3(0.0, 0.0, -14.0), "glow"],
	],
}
const GLINT_LIFT_M := {"wrecked_pod": 1.0, "survey_station": 1.9, "ruin_ring": 0.7, "glowing_grotto": 1.45}

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i cell -> {"root": Node3D, "glint": MeshInstance3D}
var _materials := {}  # colour key -> StandardMaterial3D, shared by every site
var _meshes := {}  # "shape size colour" -> Mesh, shared by every site
var _glint_mesh: QuadMesh


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "PoiView"
	_glint_mesh = QuadMesh.new()
	_glint_mesh.size = Vector2.ONE * GLINT_SIZE_M
	var glint := ShaderMaterial.new()
	glint.shader = GLINT
	_glint_mesh.material = glint
	for cell: Vector2i in world.poi.spots:
		_add_site(cell, world.poi.spots[cell])
		_refresh(cell)
	world.poi.changed.connect(_refresh)
	world.building_placed.connect(_refresh_building)
	world.building_removed.connect(_refresh_building)


## True if the site at `cell` is on screen (for tests).
func shows_site(cell: Vector2i) -> bool:
	return _nodes.has(cell) and (_nodes[cell].root as Node3D).visible


func shows_glint(cell: Vector2i) -> bool:
	return shows_site(cell) and (_nodes[cell].glint as MeshInstance3D).visible


## How many meshes the site at `cell` draws, its glint included (for the frame cost).
func mesh_count(cell: Vector2i) -> int:
	return (_nodes[cell].root as Node3D).get_child_count()


func _add_site(cell: Vector2i, kind: String) -> void:
	var px := world.center_of(cell)
	var root := Node3D.new()
	root.position = Space.to_3d(px, terrain.height_at_px(px) - GROUND_SINK_M)
	add_child(root)
	var parts: Array = LOOKS[kind]
	if kind == "ruin_ring":
		parts = parts + _ring_parts()
	for part: Array in parts:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _mesh(part[0], part[1], part[4])
		mesh.position = part[2]
		mesh.rotation_degrees = part[3]
		root.add_child(mesh)
	var glint := MeshInstance3D.new()
	glint.mesh = _glint_mesh
	glint.position.y = GLINT_LIFT_M[kind]
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glint)
	_nodes[cell] = {"root": root, "glint": glint}


## Standing stones of uneven height round a fallen centre stone, with one gap in the ring.
func _ring_parts() -> Array:
	var out := []
	for i in RING_STONES:
		var angle := RING_GAP_RAD + TAU * i / (RING_STONES + 1)
		var height := 0.55 + 0.2 * (i % 3)
		var at := Vector3(cos(angle) * RING_RADIUS_M, height * 0.5, sin(angle) * RING_RADIUS_M)
		out.append(["box", Vector3(0.22, height, 0.16), at, Vector3(0.0, -rad_to_deg(angle) + 90.0, (i % 2) * 8.0 - 4.0), "stone"])
	return out


func _mesh(shape: String, size: Vector3, color: String) -> Mesh:
	var key := "%s %s %s" % [shape, size, color]
	if _meshes.has(key):
		return _meshes[key]
	var mesh: PrimitiveMesh
	if shape == "cylinder":
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = size.x * 0.5
		cylinder.bottom_radius = size.x * 0.5
		cylinder.height = size.y
		cylinder.radial_segments = 12  # low-poly like the other stop-gap shapes
		cylinder.rings = 1
		mesh = cylinder
	elif shape == "prism":
		var prism := PrismMesh.new()
		prism.size = size
		mesh = prism
	else:
		var box := BoxMesh.new()
		box.size = size
		mesh = box
	mesh.material = _material(color)
	_meshes[key] = mesh
	return mesh


func _material(key: String) -> StandardMaterial3D:
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = COLORS[key]
		if key == "glow":
			mat.emission_enabled = true
			mat.emission = COLORS[key]
			mat.emission_energy_multiplier = GLOW_ENERGY
		_materials[key] = mat
	return _materials[key]


## A building from an old save can cover a site; opening one puts its glint out.
func _refresh(cell: Vector2i) -> void:
	if not _nodes.has(cell):
		return
	(_nodes[cell].root as Node3D).visible = world.poi.is_uncovered(cell)
	(_nodes[cell].glint as MeshInstance3D).visible = not world.poi.is_opened(cell)


func _refresh_building(b: Building) -> void:
	for cell in b.cells():
		_refresh(cell)

# Temporary line for the measurement in #1092; the next commit removes it.
