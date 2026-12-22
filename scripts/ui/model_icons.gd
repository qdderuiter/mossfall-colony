class_name ModelIcons
extends Node
## Small pictures of the building models for the build menu. Each model is rendered once, at the game's
## camera pitch and with the game's sun direction, into a transparent SubViewport and cached as a texture.
## A few render per frame so the menu never hitches. Where rendering is unavailable (headless) or the
## picture is not ready yet, `icon_for` returns a swatch of the building's colour.

const SIZE := 128  # px, square
const MARGIN := 0.04  # empty border around the model, as a fraction of its framed size
const WARMUP_FRAMES := 2  # rendered frames before the picture is read back
const PER_FRAME := 1  # new renders started per frame
const SWATCH_SIZE := 64
const SWATCH_RADIUS := 10
const KEY_ENERGY := WorldLight.SUN_ENERGY
const FILL_ENERGY := 0.3  # soft light from the opposite side so the shaded faces keep their shape
const FILL_YAW := 45.0
const FILL_PITCH := -30.0
const CAMERA_DISTANCE := 40.0  # metres back from the model; orthographic, only clipping matters

var _cache := {}  # id -> rendered Texture2D
var _swatches := {}  # id -> placeholder Texture2D
var _queue: Array[String] = []
var _jobs: Array[Dictionary] = []  # {id, viewport, frames}


## The icon of a building: its rendered picture, or a colour swatch while that is pending or impossible.
func icon_for(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	if not _can_render():
		return _swatch(id)
	request(id)
	return _swatch(id)


## Queues the render of one building (no-op when done, queued or impossible).
func request(id: String) -> void:
	if not _can_render() or _cache.has(id) or id in _queue or _jobs.any(func(j: Dictionary) -> bool: return j.id == id):
		return
	_queue.append(id)
	set_process(true)


## Queues every building the menu offers.
func request_all() -> void:
	for id in Buildings.menu_ids():
		request(id)


func is_ready(id: String) -> bool:
	return _cache.has(id)


func _can_render() -> bool:
	return DisplayServer.get_name() != "headless"


func _process(_delta: float) -> void:
	for job in _jobs.duplicate():
		job.frames += 1
		if job.frames >= WARMUP_FRAMES:
			_finish(job)
	var started := 0
	while started < PER_FRAME and not _queue.is_empty():
		_start(_queue.pop_front())
		started += 1
	set_process(not _jobs.is_empty() or not _queue.is_empty())


func _swatch(id: String) -> Texture2D:
	if not _swatches.has(id):
		var img := Image.create(SWATCH_SIZE, SWATCH_SIZE, false, Image.FORMAT_RGBA8)
		var col: Color = Buildings.def(id).color
		for y in SWATCH_SIZE:
			for x in SWATCH_SIZE:
				var inside := _in_rounded_square(x, y)
				img.set_pixel(x, y, col.lightened(0.15 * (1.0 - y / float(SWATCH_SIZE))) if inside else Color(0, 0, 0, 0))
		_swatches[id] = ImageTexture.create_from_image(img)
	return _swatches[id]


func _in_rounded_square(x: int, y: int) -> bool:
	var cx := clampf(x, SWATCH_RADIUS, SWATCH_SIZE - 1 - SWATCH_RADIUS)
	var cy := clampf(y, SWATCH_RADIUS, SWATCH_SIZE - 1 - SWATCH_RADIUS)
	return Vector2(x, y).distance_to(Vector2(cx, cy)) <= SWATCH_RADIUS


func _start(id: String) -> void:
	var path: String = Buildings.def(id).get("model", "")
	if path == "":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	var model := ModelLoader.instance(path)
	if Buildings.def(id).has("tint"):
		StopgapViews.tint_model(model, Buildings.def(id).tint)
	vp.add_child(model)
	var key := DirectionalLight3D.new()
	key.light_energy = KEY_ENERGY
	key.light_color = WorldLight.DAY_SUN
	key.rotation_degrees = Vector3(WorldLight.SUN_PITCH_DAY, WorldLight.SUN_YAW, 0.0)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = FILL_ENERGY
	fill.rotation_degrees = Vector3(FILL_PITCH, WorldLight.SUN_YAW + 180.0 + FILL_YAW, 0.0)
	vp.add_child(fill)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = WorldLight.DAY_AMBIENT
	env.ambient_light_energy = WorldLight.DAY_AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 1.0
	cam.far = CAMERA_DISTANCE * 3.0
	cam.rotation_degrees = Vector3(-CameraRig.PITCH_DEG, 0.0, 0.0)
	vp.add_child(cam)
	add_child(vp)
	_frame(cam, model)
	_jobs.append({"id": id, "viewport": vp, "frames": 0})


## Aims the camera at the model's bounding box and sizes the view so the whole box fits with a margin.
func _frame(cam: Camera3D, model: Node3D) -> void:
	var box := AABB()
	var first := true
	for mi in ModelLoader.mesh_instances(model):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	var basis := Basis.from_euler(cam.rotation)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var local := basis.inverse() * box.get_endpoint(i)
		lo = lo.min(Vector2(local.x, local.y))
		hi = hi.max(Vector2(local.x, local.y))
	var centre2 := (lo + hi) / 2.0
	cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * (1.0 + 2.0 * MARGIN)
	cam.position = basis * Vector3(centre2.x, centre2.y, CAMERA_DISTANCE)


func _finish(job: Dictionary) -> void:
	var vp: SubViewport = job.viewport
	var img := vp.get_texture().get_image()
	_cache[job.id] = ImageTexture.create_from_image(img) if img != null and not img.is_empty() else _swatch(job.id)
	vp.queue_free()
	_jobs.erase(job)
