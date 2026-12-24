class_name VentView
extends Node3D
## Draws the vents of Vents: a ring of dark rocks round a glowing crack, gently steaming. Hidden under a building
## (the tap). Code-built: the bare vent has no model file.

const RING_ROCKS := 9
const RING_RADIUS_M := 1.0
const ROCK_SIZE_M := 0.42
const CRACK_RADIUS_M := 0.55
const CRACK_LIFT_M := 0.04  # above the ground, so the two never flicker
const STEAM_PUFFS := 16
const ROCK := Color(0.24, 0.21, 0.25)
const GLOW := Color(0.98, 0.56, 0.22)
const GLOW_ENERGY := 1.4

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i anchor -> Node3D


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "VentView"
	var rock := _rock_mesh()
	var crack := _crack_mesh()
	for anchor: Vector2i in world.vents.spots:
		var px := world.center_of(anchor) + Vector2.ONE * (Vents.SIZE_CELLS - 1) * World.TILE / 2.0
		var root := Node3D.new()
		root.position = Space.to_3d(px, terrain.height_at_px(px))
		add_child(root)
		for i in RING_ROCKS:
			var angle := TAU * i / RING_ROCKS
			var stone := MeshInstance3D.new()
			stone.mesh = rock
			stone.position = Vector3(cos(angle), 0.0, sin(angle)) * RING_RADIUS_M
			stone.rotation = Vector3(0.0, angle * 2.0, 0.0)
			stone.scale = Vector3.ONE * (1.0 + 0.25 * (i % 3))
			root.add_child(stone)
		var glow := MeshInstance3D.new()
		glow.mesh = crack
		glow.position.y = CRACK_LIFT_M
		root.add_child(glow)
		root.add_child(Steam.make(CRACK_RADIUS_M, STEAM_PUFFS))
		_nodes[anchor] = root
	_refresh_all()
	world.vents.changed.connect(_refresh_all)
	world.building_placed.connect(func(_b: Building) -> void: _refresh_all())
	world.building_removed.connect(func(_b: Building) -> void: _refresh_all())


## True if the vent at `anchor` is drawn (for tests).
func shows(anchor: Vector2i) -> bool:
	return _nodes.has(anchor) and (_nodes[anchor] as Node3D).visible


func _refresh_all() -> void:
	for anchor: Vector2i in _nodes:
		var covered := Vents.cells_of(anchor).any(func(c: Vector2i) -> bool: return world.building_at(c) != null)
		(_nodes[anchor] as Node3D).visible = world.vents.is_vent(anchor) and not covered


func _rock_mesh() -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(ROCK_SIZE_M, ROCK_SIZE_M * 0.7, ROCK_SIZE_M)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROCK
	mesh.material = mat
	return mesh


func _crack_mesh() -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = CRACK_RADIUS_M
	mesh.bottom_radius = CRACK_RADIUS_M
	mesh.height = CRACK_LIFT_M
	mesh.radial_segments = 7  # an irregular-looking mouth rather than a round disc
	mesh.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GLOW
	mat.emission_enabled = true
	mat.emission = GLOW
	mat.emission_energy_multiplier = GLOW_ENERGY
	mesh.material = mat
	return mesh
