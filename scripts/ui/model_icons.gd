class_name ModelIcons
extends Node
## The one source of icons: `icon_for` takes any item or building id, and every place that draws one asks it.
## Items come from the shared atlas (StatusLamps.item_icon). Each building model is rendered once, at the game's
## camera pitch and with the game's sun direction, into a transparent SubViewport and cached as a texture.
## A few render per frame and a worker thread paints their rims, so the game never hitches. Where rendering is
## unavailable (headless) or the picture is not ready yet, `icon_for` returns a swatch of the building's colour.

const SIZE := 128  # px, square
const MARGIN := 0.04  # empty border around the model, as a fraction of its framed size
const WARMUP_FRAMES := 2  # rendered frames before the picture is read back
const PER_FRAME := 1  # new renders started per frame
const SWATCH_SIZE := 64
const SWATCH_RADIUS := 10
const SLOT_ICON_SHARE := 40.0 / 52.0  # icon width over slot width, the same in the hotbar and inventory bar
const RIM_ALPHA_CUT := 0.5  # pixels at least this opaque count as the model when the rim is measured
const DIAGONAL_STEP := 1.41421356  # distance to a diagonal neighbour, in px
const KEY_ENERGY := WorldLight.SUN_ENERGY
const FILL_ENERGY := 0.3  # soft light from the opposite side so the shaded faces keep their shape
const FILL_YAW := 45.0
const FILL_PITCH := -30.0
const SATURATION := 0.7  # building icons are toned down a little
const PAVING := Color(0.56, 0.52, 0.46)  # ROAD_STONE in terrain3d.gdshader
const PAVING_TILES: Array[Rect2] = [Rect2(-0.5, -0.5, 0.56, 0.46), Rect2(0.1, -0.5, 0.4, 0.46), Rect2(-0.5, 0.0, 0.36, 0.5), Rect2(-0.1, 0.0, 0.6, 0.5)]  # metres
const CAMERA_DISTANCE := 40.0  # metres back from the model; orthographic, only clipping matters

var _cache := {}  # id -> rendered Texture2D
var _swatches := {}  # id -> placeholder Texture2D
var _queue: Array[String] = []
var _grays := {}  # colour texture -> its greyscale copy
var _jobs: Array[Dictionary] = []  # {id, viewport, frames}
var _rims: Array[Dictionary] = []  # {id, image, task}: rendered pictures whose rim a worker thread is painting


func _init() -> void:
	# Also while the run stands still behind the loading screen and the intro: the pictures are then done when the
	# game shows, where they used to take 30 ms and more out of each of its first frames.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Every task has to be waited for once, also the ones whose picture nobody will see.
func _exit_tree() -> void:
	for rim in _rims:
		WorkerThreadPool.wait_for_task_completion(rim.task)
	_rims.clear()


## The icon of an item or building. A building's is its rendered picture, or a colour swatch while that is
## pending or impossible.
func icon_for(id: String) -> Texture2D:
	if StatusLamps.icon_tile(id) >= 0:  # items, and the base gear
		return StatusLamps.item_icon(id)
	if _cache.has(id):
		return _cache[id]
	if not _can_render():
		return _swatch(id)
	request(id)
	return _swatch(id)


## `icon_for` without its colour, for what the colony cannot pay for. Keyed by the colour texture, so a swatch
## that has since been replaced by the render is greyed again.
func gray_icon_for(id: String) -> Texture2D:
	var colored := icon_for(id)
	if not _grays.has(colored):
		var img := colored.get_image()
		img.convert(Image.FORMAT_LA8)  # luminance + alpha
		_grays[colored] = ImageTexture.create_from_image(img)
	return _grays[colored]


## The square an icon fills inside a square `slot`.
static func icon_rect(slot: Rect2) -> Rect2:
	return slot.grow(-slot.size.x * (1.0 - SLOT_ICON_SHARE) * 0.5)


## Puts the glyphs' dark rim, `radius` px wide, behind everything opaque in an RGBA8 `img`.
static func add_rim(img: Image, radius: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var dist := PackedFloat32Array()  # px from each pixel to the nearest opaque one (two-pass chamfer)
	dist.resize(w * h)
	for y in h:
		for x in w:
			dist[y * w + x] = 0.0 if img.get_pixel(x, y).a >= RIM_ALPHA_CUT else INF
	for step: int in [1, -1]:  # forward, then backward
		for j in h:
			var y := j if step > 0 else h - 1 - j
			for i in w:
				var x := i if step > 0 else w - 1 - i
				var d := dist[y * w + x]
				var px := x - step
				var py := y - step
				if px >= 0 and px < w:
					d = minf(d, dist[y * w + px] + 1.0)
				if py >= 0 and py < h:
					d = minf(d, dist[py * w + x] + 1.0)
					if px >= 0 and px < w:
						d = minf(d, dist[py * w + px] + DIAGONAL_STEP)
					if x + step >= 0 and x + step < w:
						d = minf(d, dist[py * w + x + step] + DIAGONAL_STEP)
				dist[y * w + x] = d
	var rim := StatusLamps.RIM_COLOR
	for y in h:
		for x in w:
			var cover := clampf(radius + 0.5 - dist[y * w + x], 0.0, 1.0)
			if cover > 0.0:
				img.set_pixel(x, y, Color(rim.r, rim.g, rim.b, cover).blend(img.get_pixel(x, y)))


## Queues the render of one building (no-op when done, queued or impossible).
func request(id: String) -> void:
	if not _can_render() or _cache.has(id) or id in _queue or (_jobs + _rims).any(func(j: Dictionary) -> bool: return j.id == id):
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
	for rim in _rims.duplicate():
		if WorkerThreadPool.is_task_completed(rim.task):
			WorkerThreadPool.wait_for_task_completion(rim.task)
			_cache[rim.id] = ImageTexture.create_from_image(rim.image)
			_rims.erase(rim)
	var started := 0
	while started < PER_FRAME and not _queue.is_empty():
		_start(_queue.pop_front())
		started += 1
	set_process(not _jobs.is_empty() or not _queue.is_empty() or not _rims.is_empty())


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
	var model := ModelLoader.instance(path) if path != "" else _stand_in(id)
	if model == null:
		return
	if Buildings.def(id).has("tint"):
		BuildingView.tint_model(model, Buildings.def(id).tint)
	_jobs.append({"id": id, "viewport": open_studio(model, SATURATION), "frames": 0})


## The code-built look of a building without a model file, as BuildingView shows it in the world, or null.
static func _stand_in(id: String) -> Node3D:
	if id == Roads.ID:
		return _paving()
	if id == "wind_turbine":
		return BuildingView.make_turbine()
	var script: String = Buildings.def(id).get("script", "")
	if script == "":
		return null
	var building: Building = (load(script) as GDScript).new()
	building.id = id
	var model := building.stopgap_model()
	building.free()
	return model


## A few flat stones: a road is drawn in the terrain shader and has no mesh.
static func _paving() -> Node3D:
	var root := Node3D.new()
	for i in PAVING_TILES.size():
		var tile := PAVING_TILES[i]
		var mesh := BoxMesh.new()
		mesh.size = Vector3(tile.size.x, 0.1, tile.size.y)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = PAVING.lightened(0.08 * (i % 2))
		mesh.material = mat
		var stone := MeshInstance3D.new()
		stone.mesh = mesh
		stone.position = Vector3(tile.get_center().x, 0.05, tile.get_center().y)
		root.add_child(stone)
	return root


## A transparent viewport, added as a child, that renders `model` lit and framed as an icon.
## The caller reads its texture after WARMUP_FRAMES and frees it.
func open_studio(model: Node3D, saturation: float) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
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
	env.adjustment_saturation = saturation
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
	return vp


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
	if img == null or img.is_empty():
		_cache[job.id] = _swatch(job.id)
	else:
		_take_picture(job.id, img)
	vp.queue_free()
	_jobs.erase(job)


## Takes the rendered picture of `id`. Its rim is painted pixel by pixel, 30 ms and more a picture, so a worker
## thread does that and `_process` makes the texture once it is done.
func _take_picture(id: String, img: Image) -> void:
	img.convert(Image.FORMAT_RGBA8)
	var paint := func() -> void: add_rim(img, StatusLamps.ICON_OUTLINE * SIZE * 0.5)  # the same rim as item icons
	_rims.append({"id": id, "image": img, "task": WorkerThreadPool.add_task(paint)})
	set_process(true)
