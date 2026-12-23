@tool
class_name DescentSet
extends CinematicSet
## The land the pod falls toward, seen from the air: one strip with the sea, the highlands, the jungle, the red
## plains and the meadow behind each other, under a cloud layer. landscape.gdshaderinc draws the map.

const LAND_SHADER := preload("res://scripts/cinematic/landscape.gdshader")
const PLANT_SHADER := preload("res://scripts/cinematic/landscape_plant.gdshader")
const STRIP := Rect2(-800.0, -1650.0, 1600.0, 1950.0)  # The part the pod flies over: x and z, metres.
const STRIP_CELL := 5.0  # Metres per facet there.
const COUNTRY := Rect2(-3600.0, -4200.0, 7200.0, 5400.0)  # Everything up to the haze on the horizon.
const COUNTRY_CELL := 30.0
const COUNTRY_SINK := 4.0  # The coarse land lies this far under the fine strip, so the two never fight.
const STRIP_EDGE_SINK := 14.0  # The border of the strip dips under the coarse land instead of ending in a step.
const CROWNS := 5200
const CROWN_AREA := Rect2(-430.0, -760.0, 900.0, 640.0)
const PALMS := 420
const PALM_AREA := Rect2(-300.0, -1500.0, 640.0, 640.0)
const PALM_SCALE := Vector2(1.6, 2.6)  # Larger than life, so they still read from the air.
const CROWN_SCALE := Vector2(4.5, 9.0)

var _materials: Array[ShaderMaterial] = []

@onready var _sun: DirectionalLight3D = $Sun
@onready var _clouds: MeshInstance3D = $Clouds


func _ready() -> void:
	_add_land("Country", COUNTRY, COUNTRY_CELL, 0.0).position.y = -COUNTRY_SINK
	_add_land("Strip", STRIP, STRIP_CELL, STRIP_EDGE_SINK)
	_add_plants("Crowns", _crown_mesh(), CROWNS, CROWN_AREA, CROWN_SCALE, 1.0)
	var palm := (load("res://assets/models/trees/palm_tall_lod.glb") as PackedScene).instantiate() as Node3D
	_add_plants("Palms", ModelLoader.mesh_instances(palm)[0].mesh, PALMS, PALM_AREA, PALM_SCALE, 0.0)
	palm.free()
	var clouds := _clouds.material_override as ShaderMaterial
	_materials.append(clouds)
	for material in _materials:
		material.set_shader_parameter("cloud_noise", VolumeNoise.texture())


func show_at(clock: float, _pod: IntroPod) -> void:
	for material in _materials:
		material.set_shader_parameter("clock", clock)
		material.set_shader_parameter("sunlight", _sun.global_basis.z.normalized())


func _add_land(title: String, area: Rect2, cell: float, edge_sink: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = area.size
	plane.subdivide_width = int(area.size.x / cell) - 1
	plane.subdivide_depth = int(area.size.y / cell) - 1
	var material := ShaderMaterial.new()
	material.shader = LAND_SHADER
	material.set_shader_parameter("facet_size", cell)
	material.set_shader_parameter("edge_sink", edge_sink)
	material.set_shader_parameter("half_size", area.size / 2.0)
	_materials.append(material)
	var land := MeshInstance3D.new()
	land.name = title
	land.mesh = plane
	land.material_override = material
	land.position = Vector3(area.get_center().x, 0.0, area.get_center().y)
	land.extra_cull_margin = 400.0  # The shader raises the hills after culling.
	add_child(land)
	return land


## Scatters plants over an area. The shader sets them on the ground and drops those outside their region.
func _add_plants(title: String, mesh: Mesh, count: int, area: Rect2, sizes: Vector2, wants_jungle: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title)
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.mesh = mesh
	plants.instance_count = count
	for i in count:
		var spot := area.position + area.size * Vector2(rng.randf(), rng.randf())
		var pose := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(sizes.x, sizes.y))
		plants.set_instance_transform(i, Transform3D(pose, Vector3(spot.x, 0.0, spot.y)))
	var material := ShaderMaterial.new()
	material.shader = PLANT_SHADER
	material.set_shader_parameter("wants_jungle", wants_jungle)
	_materials.append(material)
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = plants
	node.material_override = material
	node.custom_aabb = AABB(Vector3(area.position.x, -20.0, area.position.y), Vector3(area.size.x, 200.0, area.size.y))
	add_child(node)


## A lumpy faceted dome: one tree crown of the jungle canopy, a metre wide.
func _crown_mesh() -> Mesh:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 0.85
	ball.radial_segments = 7
	ball.rings = 3
	var tool := SurfaceTool.new()
	tool.create_from(ball, 0)
	return tool.commit()
