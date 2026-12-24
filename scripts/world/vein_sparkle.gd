class_name VeinSparkle
extends Node3D
## The glimmer on the map's rare veins (WorldGen.rare_veins): flecks twinkling on the deposit's own surface and a
## warm rim that pulses round its outline. A vein that is mined out or built over stops glimmering.

const FLECKS := preload("res://scripts/world/vein_sparkle.gdshader")
const RIM := preload("res://scripts/world/vein_rim.gdshader")
const FLECK_COUNT := 14  # about half face the camera; must equal the array size in vein_sparkle.gdshader
const FACET_UP := 0.35  # least upward normal of a facet that carries a fleck, so the camera can see it
const SPOT_SEED := 827  # fixed, so a model's flecks sit in the same places every run
## The rim in bands from the inside out: how far each reaches past the outline, how strong it is, and its stencil
## value. A band only draws where the stencil is lower than its value, so no pixel is blended twice. The deposit
## itself is stamped 6 by vein_sparkle.gdshader.
const RIM_BANDS: Array[Dictionary] = [
	{"width_m": 0.035, "strength": 0.85, "stencil": 5},
	{"width_m": 0.065, "strength": 0.65, "stencil": 4},
	{"width_m": 0.1, "strength": 0.43, "stencil": 3},
	{"width_m": 0.135, "strength": 0.25, "stencil": 2},
	{"width_m": 0.17, "strength": 0.11, "stencil": 1},
]

var world: World
var props: PropView
var _glints := {}  # Vector2i -> MeshInstance3D: the second copy of the deposit model that glimmers
var _materials := {}  # mesh resource path -> ShaderMaterial; by path, so a far mesh PropView drops is not kept alive
var _rim_shaders := {}  # stencil value -> Shader
var _stale := true


func setup(p_world: World, p_props: PropView) -> void:
	world = p_world
	props = p_props
	name = "VeinSparkle"
	props.props_changed.connect(mark_stale)


## Loading a save changes many cells at once, so the glimmer is laid out at most once a frame.
func _process(_delta: float) -> void:
	if _stale:
		lay_out()


func mark_stale() -> void:
	_stale = true


## True if the deposit in `cell` glimmers (for tests).
func has_glint(cell: Vector2i) -> bool:
	return _glints.has(cell)


## The mesh that glimmers in `cell`, or null (for tests).
func glint_mesh(cell: Vector2i) -> Mesh:
	return (_glints[cell] as MeshInstance3D).mesh if _glints.has(cell) else null


## Follows the deposit models: a far LOD mesh, a mined-out cell or a building over it all change the copy. Runs
## by itself in the next frame; main.gd calls it behind the loading screen, because the first time builds every
## material.
func lay_out() -> void:
	_stale = false
	for cell: Vector2i in world.gen.rare_veins:
		var mesh := props.model_mesh(cell) if world.is_rare_vein(cell) else null
		if mesh == null:
			if _glints.has(cell):
				(_glints[cell] as MeshInstance3D).queue_free()
				_glints.erase(cell)
			continue
		var glint: MeshInstance3D = _glints.get(cell)
		if glint == null:
			glint = MeshInstance3D.new()
			glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(glint)
			_glints[cell] = glint
		glint.mesh = mesh
		glint.material_override = _material_for(mesh)
		glint.transform = props.model_transform(cell)


## The fleck material of one deposit model, with the rim bands as its next passes.
func _material_for(mesh: Mesh) -> ShaderMaterial:
	var key := mesh.resource_path
	if not _materials.has(key):
		var box := mesh.get_aabb()
		var flecks := ShaderMaterial.new()
		flecks.shader = FLECKS
		flecks.set_shader_parameter("spots", _fleck_spots(mesh))
		flecks.render_priority = -RIM_BANDS.size() - 1  # the stone is stamped before any rim draws
		var last := flecks
		for i in RIM_BANDS.size():
			var band: Dictionary = RIM_BANDS[i]
			var rim := ShaderMaterial.new()
			rim.shader = _rim_shader(band.stencil)
			rim.set_shader_parameter("centre", box.get_center())
			rim.set_shader_parameter("reach_m", maxf(box.size.x, box.size.z) / 2.0)
			rim.set_shader_parameter("width_m", band.width_m)
			rim.set_shader_parameter("strength", band.strength)
			rim.render_priority = i - RIM_BANDS.size()
			last.next_pass = rim
			last = rim
		_materials[key] = flecks
	return _materials[key]


## The rim shader that draws where the stencil is below `stencil`: Godot takes that value only as a literal.
## Every vein shares the one of its band, because the graphics card compiles each new Shader again.
func _rim_shader(stencil: int) -> Shader:
	if not _rim_shaders.has(stencil):
		var shader := Shader.new()
		shader.code = RIM.code.replace("compare_greater, 1;", "compare_greater, %d;" % stencil)
		_rim_shaders[stencil] = shader
	return _rim_shaders[stencil]


## FLECK_COUNT points on the model's upward facets, spread as far apart as they go.
func _fleck_spots(mesh: Mesh) -> PackedVector3Array:
	var faces := mesh.get_faces()
	var candidates := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()  # clockwise front faces
		if normal.y >= FACET_UP:
			candidates.append((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0)
	var spots := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = SPOT_SEED
	var next := candidates[rng.randi() % candidates.size()]
	var gap := PackedFloat32Array()
	gap.resize(candidates.size())
	gap.fill(INF)
	while spots.size() < FLECK_COUNT:
		spots.append(next)
		var widest := -1.0
		for i in candidates.size():
			gap[i] = minf(gap[i], candidates[i].distance_squared_to(spots[-1]))
			if gap[i] > widest:
				widest = gap[i]
				next = candidates[i]
	return spots
