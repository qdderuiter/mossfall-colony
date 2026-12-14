class_name PlacePulse
extends Node3D
## A short green flash over the footprint of a building that was just placed or restored: the cells glow
## and rise a little, then fade out. Frees itself. No audio, purely visual.

const LIFETIME := 0.45  # seconds
const COLOR := Color(0.55, 1.0, 0.6)
const LIFT := 0.1  # metres above the terrain at the start
const RISE := 0.25  # metres it climbs while fading
const CELL_FILL := 1.0  # quad size as a fraction of a cell
const START_ALPHA := 0.6

var _mat := StandardMaterial3D.new()
var _age := 0.0
var _quads: Array[MeshInstance3D] = []


## Adds a pulse over `b` under the terrain view (nothing happens without a 3D view, or on a paused game, where
## it could not fade and would sit on the building as a stuck highlight).
static func spawn(world: World, b: Building) -> void:
	if world == null or world.terrain_view == null or not world.terrain_view.is_inside_tree() or GameClock.is_paused():
		return
	var pulse := PlacePulse.new()
	world.terrain_view.add_child(pulse)
	pulse._build(world, b)


func _build(world: World, b: Building) -> void:
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(COLOR, START_ALPHA)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * Space.CELL_M * CELL_FILL
	for c in b.cells():
		var px := world.center_of(c)
		var y := world.terrain_view.height_at_px(px) + LIFT
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.top_level = true
		mi.global_position = Space.to_3d(px, y)
		_quads.append(mi)


func _process(delta: float) -> void:
	if GameClock.is_paused():
		return
	_age += delta
	var t := clampf(_age / LIFETIME, 0.0, 1.0)
	_mat.albedo_color = Color(COLOR, START_ALPHA * (1.0 - t))
	for mi in _quads:
		mi.global_position.y += RISE * delta / LIFETIME
	if t >= 1.0:
		queue_free()
