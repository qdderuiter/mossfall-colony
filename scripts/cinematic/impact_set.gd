@tool
class_name ImpactSet
extends CinematicSet
## The meadow at grass level. The pod flies along +X through z = 0, brushes a palm, touches down, bounces and
## ploughs to a stop. Everything here follows `action`, which the Timeline slows down at the end of the crash.

const GROUND_SHADER := preload("res://scripts/cinematic/crash_ground.gdshader")
const PALM_FILES: Array[String] = [
	"res://assets/models/trees/palm_tall.glb",
	"res://assets/models/trees/palm_leaning.glb",
]
const FINE_CELL := 0.14  # Metres between two corners of the ground where the pod ploughs.
const FINE_REACH := Vector2(16.0, 2.4)  # Half the size of that part.
const CELL_GROWTH := 1.22  # Every row further out is this much wider than the last.
const GROUND_REACH := Vector2(420.0, 420.0)
const LANE := 1.25  # Metres either side of the flight line where the pod takes the grass with it.
const LANE_PLANTS := 160  # Of each kind.
const MEADOW_PLANTS := 14000
const MEADOW_AREA := Rect2(-34.0, -46.0, 66.0, 62.0)  # x and z in metres.
const PLANT_MIX: Array[String] = [
	"grass", "grass", "grass", "grass", "grass", "grass", "grass", "grass", "grass", "tuft", "lime", "lime", "lime", "rosette", "blossom",
]
const SUNNY := 0.55  # The least share of sun in a plant's tint. The shaded tint turns blue in this low light.
const SHELTER := Color(0.86, 0.80, 0.74)  # The morning sun is stronger here than over the colony, so the leaves start darker.
const PALMS := 60
const PALM_AREA := Rect2(-60.0, -150.0, 120.0, 136.0)
const PALM_SCALE := Vector2(0.95, 1.5)
const POD_FRONT := 0.55  # Metres from the middle of the pod to where it bites into the ground.
const WHIP_DEGREES := 15.0  # How far the grazed palm is knocked over.
const WHIP_SPEED := 9.0
const WHIP_CALM := 2.2

@export var action := 0.0  ## Timeline seconds as the crash lives them, slower than the clock at the end.
@export var graze_at := 12.9  ## Second the pod brushes the palm.
@export var touch_at := 13.5  ## Second it first hits the ground.
@export var first_touch := Vector2(-8.0, -4.9)  ## Where along x that furrow starts and stops.
@export var slide := Vector2(0.0, 6.5)  ## The same for the furrow after the bounce.

var _ground := ShaderMaterial.new()
var _lane: Array[MultiMeshInstance3D] = []
var _lane_spots: Dictionary[MultiMeshInstance3D, PackedFloat32Array] = {}  # x of every plant, falling

@onready var _sun: DirectionalLight3D = $Sun
@onready var _palm: Node3D = $GrazedPalm
@onready var _bursts: Array[Node] = $Bursts.get_children()
@onready var _tufts: Burst = $Bursts/Tufts


func _ready() -> void:
	_add_ground()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	_add_meadow(rng)
	_add_lane(rng)
	_add_palms(rng)
	_tufts.multimesh.mesh = _model_mesh(MeadowScatter.KIT_DIR + "tuft.glb")


func show_at(_clock: float, pod: IntroPod) -> void:
	var head := pod.global_position.x + POD_FRONT if action >= touch_at else -INF
	_ground.set_shader_parameter("head", maxf(head, -GROUND_REACH.x))
	var sliding := smoothstep(slide.x, slide.x + 2.0, head)
	_ground.set_shader_parameter("push", sliding)
	for plants in _lane:
		plants.multimesh.visible_instance_count = _standing(_lane_spots[plants], head)
	var since := action - graze_at
	var whip := exp(-WHIP_CALM * since) * sin(WHIP_SPEED * since) if since > 0.0 else 0.0
	_palm.rotation.z = -deg_to_rad(WHIP_DEGREES) * whip
	for burst: Burst in _bursts:
		burst.show_at(action)
		var puff := burst.material_override as ShaderMaterial
		if puff:
			puff.set_shader_parameter("sunlight", _sun.global_basis.z.normalized())


## How many plants the pod has not reached yet. They are sorted, so those come first.
func _standing(spots: PackedFloat32Array, head: float) -> int:
	var count := 0
	while count < spots.size() and spots[count] > head:
		count += 1
	return count


## The pod is in the air before the first touch and during the bounce, so the grass there survives.
func _in_furrow(spot: Vector2) -> bool:
	var ploughed := (spot.x > first_touch.x and spot.x < first_touch.y) or (spot.x > slide.x and spot.x < slide.y + LANE)
	return ploughed and absf(spot.y) < LANE


## One sheet with small cells under the pod and ever larger ones toward the horizon.
func _add_ground() -> void:
	var xs := _spacing(FINE_REACH.x, GROUND_REACH.x)
	var zs := _spacing(FINE_REACH.y, GROUND_REACH.y)
	var points := PackedVector3Array()
	for z in zs:
		for x in xs:
			points.append(Vector3(x, 0.0, z))
	var corners := PackedInt32Array()
	for row in zs.size() - 1:
		for column in xs.size() - 1:
			var at := row * xs.size() + column
			var below := at + xs.size()
			corners.append_array([at, at + 1, below, at + 1, below + 1, below])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_ground.shader = GROUND_SHADER
	_ground.set_shader_parameter("detail", MeadowDetail.texture())
	_ground.set_shader_parameter("cuts", Vector4(first_touch.x, first_touch.y, slide.x, slide.y))
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = _ground
	ground.extra_cull_margin = 60.0  # The shader raises the hills after culling.
	add_child(ground)


func _spacing(fine: float, reach: float) -> PackedFloat32Array:
	var half := PackedFloat32Array([0.0])
	var step := FINE_CELL
	while half[-1] < reach:
		if half[-1] > fine:
			step *= CELL_GROWTH
		half.append(half[-1] + step)
	var line := PackedFloat32Array()
	for i in range(half.size() - 1, 0, -1):
		line.append(-half[i])
	line.append_array(half)
	return line


func _add_meadow(rng: RandomNumberGenerator) -> void:
	var spots: Dictionary[String, Array] = {}
	for i in MEADOW_PLANTS:
		var spot := MEADOW_AREA.position + MEADOW_AREA.size * Vector2(rng.randf(), rng.randf())
		if not _in_furrow(spot):
			var kind := PLANT_MIX[rng.randi() % PLANT_MIX.size()]
			spots.get_or_add(kind, []).append(spot)
	for kind in spots:
		_add_plants(kind, spots[kind], rng)


## The plants the pod ploughs under stand apart, sorted along its way.
func _add_lane(rng: RandomNumberGenerator) -> void:
	for kind: String in ["grass", "tuft"]:
		var spots := []
		while spots.size() < LANE_PLANTS:
			var spot := Vector2(rng.randf_range(first_touch.x, slide.y + LANE), rng.randf_range(-LANE, LANE))
			if _in_furrow(spot):
				spots.append(spot)
		spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
		var plants := _add_plants(kind, spots, rng)
		_lane.append(plants)
		_lane_spots[plants] = PackedFloat32Array(spots.map(func(spot: Vector2) -> float: return spot.x))


## Plants from the meadow kit, in the sizes and tints they have in the game.
func _add_plants(kind: String, spots: Array, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var look: Dictionary = MeadowScatter.KIT[kind]
	var sizes: Vector2 = look.scale
	var height: float = look.height
	var hue: Color = look.hue
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.use_colors = true
	plants.mesh = _model_mesh(MeadowScatter.KIT_DIR + kind + ".glb")
	plants.instance_count = spots.size()
	for i in spots.size():
		var spot: Vector2 = spots[i]
		var size := rng.randf_range(sizes.x, sizes.y)
		var pose := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * height, size))
		plants.set_instance_transform(i, Transform3D(pose, Vector3(spot.x, -MeadowScatter.SINK_M, spot.y)))
		var tint := MeadowScatter.TINT_SHADE.lerp(MeadowScatter.TINT_SUN, rng.randf_range(SUNNY, 1.0))
		plants.set_instance_color(i, hue * SHELTER * tint * rng.randf_range(MeadowScatter.TINT_VALUE.x, MeadowScatter.TINT_VALUE.y))
	var node := MultiMeshInstance3D.new()
	node.multimesh = plants
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _add_palms(rng: RandomNumberGenerator) -> void:
	for i in PALMS:
		var palm := MeshInstance3D.new()
		palm.mesh = _model_mesh(PALM_FILES[i % PALM_FILES.size()])
		var spot := PALM_AREA.position + PALM_AREA.size * Vector2(rng.randf(), rng.randf())
		palm.position = Vector3(spot.x, 0.0, spot.y)
		palm.rotation.y = rng.randf() * TAU
		palm.scale = Vector3.ONE * rng.randf_range(PALM_SCALE.x, PALM_SCALE.y)
		add_child(palm)


func _model_mesh(path: String) -> Mesh:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	var mesh := ModelLoader.mesh_instances(model)[0].mesh
	model.free()
	return mesh
