class_name VeinSparkle
extends MultiMeshInstance3D
## Twinkling stars over the map's rare veins (WorldGen.rare_veins), all in one draw call. A vein that is mined out
## or built over stops sparkling.

const GLINT := preload("res://scripts/world/vein_sparkle.gdshader")
const GLINT_SIZE_M := 1.1  # width of one star
## Where the stars hang round a deposit's ground point, in metres. The shader makes them flash in turn.
const GLINT_OFFSETS: Array[Vector3] = [Vector3(-0.42, 0.75, 0.15), Vector3(0.38, 1.0, -0.05), Vector3(0.12, 0.6, 0.5)]

var world: World
var terrain: TerrainView
var _stale := true


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "VeinSparkle"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var star := QuadMesh.new()
	star.size = Vector2.ONE * GLINT_SIZE_M
	var glint := ShaderMaterial.new()
	glint.shader = GLINT
	star.material = glint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = star
	world.deposit_depleted.connect(_on_deposit_changed)
	world.deposit_restored.connect(_on_deposit_changed)
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)
	world.building_upgraded.connect(_on_building_changed)


## Loading a save changes many cells at once, so the stars are laid out at most once a frame.
func _process(_delta: float) -> void:
	if _stale:
		_stale = false
		_lay_out()


func _on_deposit_changed(cell: Vector2i) -> void:
	_stale = _stale or world.gen.rare_veins.has(cell)


func _on_building_changed(_b: Building) -> void:
	_stale = true


func _lay_out() -> void:
	var veins := world.gen.rare_veins.keys().filter(world.is_rare_vein)
	multimesh.instance_count = veins.size() * GLINT_OFFSETS.size()
	var index := 0
	for cell: Vector2i in veins:
		var px: Vector2 = world.center_of(cell) + world.sprite_info(cell).jitter
		var ground := Space.to_3d(px, terrain.height_at_px(px))
		for offset in GLINT_OFFSETS:
			multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, ground + offset))
			index += 1
