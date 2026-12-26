class_name DroneView
extends Node3D
## The flying drones with what they carry, and the reach of the hub a player looks at. Reads the 2D logic and never
## changes it.

const DRONE_ALT_M := 2.4  # height (m) drones fly above the ground
const DRONE_ROTOR_SPEED := 2.5 * TAU  # radians per game second, slow enough to read cleanly
const CARGO_R_M := 0.12  # radius (m) of the cargo ball under a drone
const RING_Y_M := 0.15  # height (m) of the hub range outline above the ground
const RING_W_M := 0.1  # line width (m) of the range outline

var world: World
var terrain: TerrainView
var _drones := {}  # Drone -> {node, rotors, ball, cargo_id}
var _rings := {}  # hub Building -> Node3D (range outline)
var _tuned := Tuning.revision  # the reach the outlines were drawn with


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "DroneView"
	world.building_removed.connect(_drop_ring)
	world.building_upgrading.connect(_drop_ring)  # the next tier may reach further


func _process(delta: float) -> void:
	_sync_drones(delta)
	_sync_rings()


func _drop_ring(hub: Building) -> void:
	if _rings.has(hub):
		(_rings[hub] as Node3D).queue_free()
		_rings.erase(hub)


## One flying model per drone, with a coloured ball for what it carries.
func _sync_drones(delta: float) -> void:
	var turn := DRONE_ROTOR_SPEED * GameClock.scaled(delta)
	for d in _drones.keys():  # untyped: a freed drone can't be assigned to a typed variable
		if not is_instance_valid(d):
			(_drones[d].node as Node3D).queue_free()
			_drones.erase(d)
	for d: Drone in get_tree().get_nodes_in_group("drones"):  # a co-op client also has some without a hub
		if not _drones.has(d):
			var m := ModelLoader.instance(Buildings.DRONE_MODEL)
			m.name = "Drone"
			add_child(m)
			var ball := ModelLoader.ball(CARGO_R_M, Color.WHITE)  # takes the cargo's colour below
			ball.position = Vector3(0, -0.3, 0)
			m.add_child(ball)
			var rotors := m.find_children("anim_rotor_*", "Node3D", true, false)
			_drones[d] = {"node": m, "rotors": rotors, "ball": ball, "cargo_id": "-"}
		var v: Dictionary = _drones[d]
		for rotor: Node3D in v.rotors:
			rotor.rotate_y(turn)
		var n: Node3D = v.node
		n.position = Space.to_3d(d.global_position, terrain.height_at_px(d.global_position) + DRONE_ALT_M)
		var ball: MeshInstance3D = v.ball
		ball.visible = d.cargo > 0
		if d.cargo > 0 and v.cargo_id != d.cargo_id:
			v.cargo_id = d.cargo_id
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Items.item_color(d.cargo_id)
			ball.material_override = mat


## A square outline on the ground while a player targets a drone hub, showing how far its drones reach.
func _sync_rings() -> void:
	if _tuned != Tuning.revision:  # the reach may have changed: draw the outlines again
		_tuned = Tuning.revision
		for ring: Node3D in _rings.values():
			ring.queue_free()
		_rings.clear()
	var targeted := {}
	for p: Player in get_tree().get_nodes_in_group("players"):
		var b := world.building_at(p.target_cell)
		if b != null and "drones" in b:
			targeted[b] = true
	for b: Building in targeted:
		if not _rings.has(b):
			_rings[b] = _make_ring(b)
	for b: Building in _rings:
		(_rings[b] as Node3D).visible = targeted.has(b) and not GameSession.photo_open


func _make_ring(hub: Building) -> Node3D:
	var root := Node3D.new()
	root.name = "HubRange"
	add_child(root)
	var half: float = (hub.RADIUS + 0.5) * World.TILE * Space.PX_TO_M
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.9, 1.0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var centre := Space.to_3d(hub.global_position, terrain.height_at_px(hub.global_position) + RING_Y_M)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var along: bool = side.x == 0.0
		bm.size = Vector3(half * 2.0 if along else RING_W_M, RING_W_M, RING_W_M if along else half * 2.0)
		strip.mesh = bm
		strip.material_override = mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.position = centre + side * half
		root.add_child(strip)
	return root
