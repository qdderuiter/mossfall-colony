class_name Minimap
extends Control
## Builds a one-pixel-per-cell terrain ImageTexture from WorldGen off the main thread (#370),
## ready for the corner minimap (#371) and full world map (#372).

signal map_ready(tex: ImageTexture)
signal jump_requested(cell: Vector2i)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "Minimap", "when": "start", "order": 1400, "anchor": Control.PRESET_BOTTOM_RIGHT,
	"at": Vector2(-FRAME_PX - MARGIN_PX, -FRAME_PX - MARGIN_PX), "first_player": "bind",
}
const REGION_COLORS := {
	WorldGen.Region.OCEAN: Color8(26, 68, 108),
	WorldGen.Region.LAKE: Color8(56, 134, 178),
	WorldGen.Region.SHORE: Color8(216, 198, 148),
	WorldGen.Region.RED_PLAINS: Color8(96, 152, 78),
	WorldGen.Region.JUNGLE: Color8(48, 108, 66),
	WorldGen.Region.HIGHLANDS: Color8(148, 128, 98),
}
const FALLBACK_COLOR := Color8(80, 80, 80)
const MAP_PX := 160.0  # inner map texture draw size in corner HUD
const BORDER_PX := 4.0
const FRAME_PX := MAP_PX + BORDER_PX * 2.0
const MARGIN_PX := float(UiSpace.M)
const REDRAW_INTERVAL := 0.1  # 10 Hz overlay refresh keeps frame cost negligible
const FRAME_BG := Color(0.05, 0.08, 0.13, 0.88)
const FRAME_BORDER := Color(0.32, 0.50, 0.68, 0.80)
const BUILDING_COLOR := Color(0.92, 0.68, 0.30)
const STORAGE_NEARLY_FULL_COLOR := Color(0.98, 0.78, 0.28)
const STORAGE_FULL_COLOR := Color(0.98, 0.36, 0.28)
const POD_COLOR := Color(1.0, 0.44, 0.18)
const SKY_CRATE_COLOR := Color(1.0, 0.62, 0.28)
const SKY_STAR_COLOR := Color(1.0, 0.95, 0.62)
const SKY_PULSE_SECONDS := 1.2  # the ring round a sky marker widens and fades this often
const VENT_COLOR := Color(1.0, 0.56, 0.2)  # the pin of a seen geothermal vent
const SITE_COLOR := Color(0.78, 0.56, 1.0)  # an unopened point of interest
const SITE_OPENED_COLOR := Color(0.58, 0.58, 0.66)
const PLAYER_COLOR := Color(0.96, 0.99, 1.0)
const PLAYER_RING := Color(0.08, 0.16, 0.24)
const DEFAULT_PIN_COLOR := Color(0.36, 0.88, 1.0)
const PIN_HIT_PX := 8.0  # click tolerance around a drawn pin marker

var texture: ImageTexture = null
var build_ms: float = 0.0
var is_building: bool = false
var world: World = null
var player: Player = null
var pins: Array[Dictionary] = []  # [{"cell": Vector2i, "color": Color}]

var _thread: Thread = null
var _start_usec: int = 0
var _redraw_timer: float = 0.0
var _base: Control  # frame, terrain and buildings, under the markers: drawn again only when one of those changes
var _storages: Array[Building] = []  # the buildings that can wear a fullness badge
var _buildings_stale := true  # one was placed or removed since `_gather_buildings`


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(FRAME_PX, FRAME_PX)
	size = Vector2(FRAME_PX, FRAME_PX)
	_base = Control.new()
	_base.show_behind_parent = true
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.draw.connect(_draw_base)
	add_child(_base)


func _exit_tree() -> void:
	_join_thread()


func _process(delta: float) -> void:
	if is_building:
		poll()
	if visible and (world != null or player != null):
		_redraw_timer += delta
		if _redraw_timer >= REDRAW_INTERVAL:
			_redraw_timer = 0.0
			queue_redraw()


## Connects the minimap to the live world and player and starts building the terrain texture.
func bind(p_world: World, p_player: Player) -> void:
	if p_world != null and not p_world.building_placed.is_connected(_on_buildings_changed):
		p_world.building_placed.connect(_on_buildings_changed)
		p_world.building_removed.connect(_on_buildings_changed)
		p_world.survey_map.changed.connect(_show_if_found)
	world = p_world
	player = p_player
	_on_buildings_changed()
	_show_if_found()
	if world != null and world.gen != null and texture == null and not is_building:
		start_build(world.gen)
	queue_redraw()


## No minimap before the colony has its survey map (#476).
func _show_if_found() -> void:
	visible = world == null or world.survey_map.has_map()


func _on_buildings_changed(_b: Building = null) -> void:
	_buildings_stale = true


## Brings `_storages` and the base up to date. Every `_draw` starts here, so a removed building is never asked for its state.
func _gather_buildings() -> void:
	_buildings_stale = false
	_storages.clear()
	for b: Building in world.buildings.values():
		if b.is_storage() and b.id != "crash_pod":
			_storages.append(b)
	_base.queue_redraw()


## Adds or updates a map pin marker (`{"cell": Vector2i, "color": Color}`).
func set_pins(p_pins: Array[Dictionary]) -> void:
	pins = p_pins
	queue_redraw()


## Cells a side of the shown world's grid.
func _grid() -> int:
	return world.gen.grid if world != null and world.gen != null else WorldGen.BASE_GRID


## Converts a map cell coordinate to local pixel coordinates inside this minimap control.
func cell_to_local(cell: Vector2i) -> Vector2:
	var inv := MAP_PX / float(_grid())
	return Vector2(
		BORDER_PX + clampf(float(cell.x) + 0.5, 0.0, float(_grid())) * inv,
		BORDER_PX + clampf(float(cell.y) + 0.5, 0.0, float(_grid())) * inv
	)


## Converts a local pixel coordinate inside this minimap control to a WorldGen cell.
func local_to_cell(local_pos: Vector2) -> Vector2i:
	var u := clampf((local_pos.x - BORDER_PX) / MAP_PX, 0.0, 0.9999)
	var v := clampf((local_pos.y - BORDER_PX) / MAP_PX, 0.0, 0.9999)
	return Vector2i(int(u * _grid()), int(v * _grid()))


## Returns the cell of the closest pin within PIN_HIT_PX, or the clicked map cell.
func pick_cell_at(local_pos: Vector2) -> Vector2i:
	var best_dist := PIN_HIT_PX
	var best_cell := local_to_cell(local_pos)
	for pin: Dictionary in pins:
		if not pin.has("cell"):
			continue
		var p_cell: Vector2i = pin.cell as Vector2i
		var d := cell_to_local(p_cell).distance_to(local_pos)
		if d <= best_dist:
			best_dist = d
			best_cell = p_cell
	return best_cell


## Centres the active CameraRig on `cell` and emits `jump_requested`.
func jump_to_cell(cell: Vector2i) -> void:
	if world == null:
		return
	var clamped := Vector2i(
		clampi(cell.x, 0, _grid() - 1),
		clampi(cell.y, 0, _grid() - 1)
	)
	var cam := get_viewport().get_camera_3d() as CameraRig if is_inside_tree() else null
	if cam != null:
		cam.centre_on(world.center_of(clamped), true)
	Sfx.trigger("ui_click")
	jump_requested.emit(clamped)


func _gui_input(event: InputEvent) -> void:
	if not visible or world == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			jump_to_cell(pick_cell_at(mb.position))
			accept_event()


## Returns counts of markers drawn by the minimap (used by tests).
func marker_counts() -> Dictionary:
	var buildings := 0
	var has_pod := false
	var storage_full := 0
	var storage_nearly_full := 0
	if world != null:
		for b: Building in world.buildings.values():
			if b == null:
				continue
			if b.id == "crash_pod":
				has_pod = true
			else:
				buildings += 1
				if b.is_storage():
					var st := b.status_state()
					if st == Building.State.STORAGE_FULL:
						storage_full += 1
					elif st == Building.State.STORAGE_NEARLY_FULL:
						storage_nearly_full += 1
	return {
		"player": 1 if player != null and world != null else 0,
		"crash_pod": 1 if has_pod else 0,
		"buildings": buildings,
		"pins": pins.size(),
		"sky_drops": world.sky_drops.drops.size() if world != null else 0,
		"sites": world.poi.mapped_cells().size() if world != null else 0,
		"vents": world.vents.mapped_cells().size() if world != null else 0,
		"storage_full": storage_full,
		"storage_nearly_full": storage_nearly_full,
	}


## Shared storage fullness badge for Minimap and WorldMap so both stay consistent (#612).
## Distinct shapes: coral octagon/diamond with dark ring for FULL, amber upright triangle for NEARLY_FULL.
static func draw_storage_badge(canvas: CanvasItem, pt: Vector2, state: Building.State, r: float) -> void:
	if state == Building.State.STORAGE_FULL:
		canvas.draw_circle(pt, r + 1.2, PLAYER_RING)
		canvas.draw_circle(pt, r, STORAGE_FULL_COLOR)
		canvas.draw_line(pt + Vector2(0.0, -r * 0.55), pt + Vector2(0.0, r * 0.15), PLAYER_RING, maxf(1.2, r * 0.35))
		canvas.draw_circle(pt + Vector2(0.0, r * 0.48), maxf(0.7, r * 0.18), PLAYER_RING)
	elif state == Building.State.STORAGE_NEARLY_FULL:
		var tri := PackedVector2Array([
			pt + Vector2(0.0, -r - 0.5),
			pt + Vector2(r + 0.5, r * 0.8),
			pt + Vector2(-r - 0.5, r * 0.8),
		])
		canvas.draw_colored_polygon(tri, STORAGE_NEARLY_FULL_COLOR)
		tri.append(tri[0])
		canvas.draw_polyline(tri, PLAYER_RING, 1.0)


## Marker of a seen point of interest, for Minimap and WorldMap: a ringed square, greyed once opened.
static func draw_site_marker(canvas: CanvasItem, pt: Vector2, opened: bool, r: float) -> void:
	var square := Rect2(pt - Vector2.ONE * r, Vector2.ONE * r * 2.0)
	canvas.draw_rect(square.grow(1.0), PLAYER_RING, true)
	canvas.draw_rect(square, SITE_OPENED_COLOR if opened else SITE_COLOR, true)
	canvas.draw_rect(square.grow(-r * 0.6), PLAYER_RING, true)


## Map pin of a seen vent, for Minimap and WorldMap: a round head on a point whose tip is at `pt`.
static func draw_vent_pin(canvas: CanvasItem, pt: Vector2, r: float) -> void:
	var head := pt + Vector2(0.0, -r * 1.7)
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(-r, 0.0), head + Vector2(r, 0.0), pt]), PLAYER_RING)
	canvas.draw_circle(head, r + 1.0, PLAYER_RING)
	canvas.draw_circle(head, r, VENT_COLOR)
	canvas.draw_circle(head, r * 0.35, PLAYER_RING)


## Marker of something that fell from the sky, for Minimap and WorldMap: a parachute crate or a four-pointed star,
## with a pulsing ring so it stands out from buildings and pins.
static func draw_sky_marker(canvas: CanvasItem, pt: Vector2, kind: String, r: float) -> void:
	var color := SKY_CRATE_COLOR if kind == SkyEvents.CRATE else SKY_STAR_COLOR
	var pulse := fposmod(Time.get_ticks_msec() / 1000.0 / SKY_PULSE_SECONDS, 1.0)
	canvas.draw_arc(pt, r * (1.0 + pulse), 0.0, TAU, 20, Color(color, 1.0 - pulse), 1.5)
	if kind == SkyEvents.CRATE:
		canvas.draw_circle(pt, r + 1.0, PLAYER_RING)
		canvas.draw_arc(pt, r * 0.7, PI, TAU, 10, color, r * 0.5)
		canvas.draw_rect(Rect2(pt + Vector2(-r * 0.4, r * 0.1), Vector2.ONE * r * 0.8), PLAYER_COLOR, true)
		return
	var star := PackedVector2Array()
	for i in 8:
		star.append(pt + Vector2.from_angle(i * TAU / 8.0) * (r if i % 2 == 0 else r * 0.4))
	canvas.draw_colored_polygon(star, color)
	star.append(star[0])
	canvas.draw_polyline(star, PLAYER_RING, 1.0)


## The part that rarely changes. Its draw commands are kept, so a big base costs nothing until it is built on.
func _draw_base() -> void:
	_base.draw_rect(Rect2(Vector2.ZERO, Vector2(FRAME_PX, FRAME_PX)), FRAME_BG, true)
	if texture != null:
		_base.draw_texture_rect(texture, Rect2(Vector2(BORDER_PX, BORDER_PX), Vector2(MAP_PX, MAP_PX)), false)
	if world == null:
		return
	var pod_pts: Array[Vector2] = []
	for b: Building in world.buildings.values():
		var pt := cell_to_local(b.cell)
		if b.id == "crash_pod":
			pod_pts.append(pt)
		else:
			_base.draw_rect(Rect2(pt - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), BUILDING_COLOR, true)
	for pt: Vector2 in pod_pts:
		_base.draw_rect(Rect2(pt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), PLAYER_RING, true)
		_base.draw_rect(Rect2(pt - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), POD_COLOR, true)


## The markers that move or change by themselves, over `_draw_base`.
func _draw() -> void:
	if world != null:
		if _buildings_stale:
			_gather_buildings()
		var full_pts: Array[Vector2] = []
		var near_pts: Array[Vector2] = []
		for b in _storages:
			var st := b.status_state()
			if st == Building.State.STORAGE_FULL:
				full_pts.append(cell_to_local(b.cell))
			elif st == Building.State.STORAGE_NEARLY_FULL:
				near_pts.append(cell_to_local(b.cell))
		for pt: Vector2 in near_pts:
			draw_storage_badge(self, pt, Building.State.STORAGE_NEARLY_FULL, 3.2)
		for pt: Vector2 in full_pts:
			draw_storage_badge(self, pt, Building.State.STORAGE_FULL, 3.6)
		for cell: Vector2i in world.poi.mapped_cells():
			draw_site_marker(self, cell_to_local(cell), world.poi.is_opened(cell), 3.2)
		for cell: Vector2i in world.vents.mapped_cells():
			draw_vent_pin(self, cell_to_local(cell), 3.2)
		for cell: Vector2i in world.sky_drops.drops:
			var kind: String = world.sky_drops.drops[cell].kind
			draw_sky_marker(self, cell_to_local(cell), kind, 5.0 if kind == SkyEvents.CRATE else 3.6)
	for pin: Dictionary in pins:
		if not pin.has("cell"):
			continue
		var p_cell: Vector2i = pin.cell
		var p_col: Color = pin.get("color", DEFAULT_PIN_COLOR)
		var pt := cell_to_local(p_cell)
		var diamond := PackedVector2Array([
			pt + Vector2(0, -4),
			pt + Vector2(4, 0),
			pt + Vector2(0, 4),
			pt + Vector2(-4, 0),
		])
		draw_colored_polygon(diamond, p_col)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), PLAYER_RING, 1.0)
	if player != null and world != null:
		var p_pos := cell_to_local(world.cell_of(player.global_position))
		draw_circle(p_pos, 4.2, PLAYER_RING)
		draw_circle(p_pos, 2.8, PLAYER_COLOR)
	draw_rect(Rect2(Vector2.ZERO, Vector2(FRAME_PX, FRAME_PX)).grow(-0.5), FRAME_BORDER, false, 1.5)


## Starts building the map texture from `gen` on a worker thread.
func start_build(gen: WorldGen) -> void:
	_join_thread()
	texture = null
	_base.queue_redraw()
	build_ms = 0.0
	if gen == null or gen.regions.is_empty():
		is_building = false
		return
	var regions_copy: PackedByteArray = gen.regions.duplicate()
	var map_size: int = gen.grid
	_start_usec = Time.get_ticks_usec()
	is_building = true
	_thread = Thread.new()
	_thread.start(Callable(Minimap, "build_image").bind(regions_copy, map_size))


## Checks whether the worker thread has finished and finalizes `texture`.
func poll() -> bool:
	if not is_building or _thread == null:
		return texture != null
	if _thread.is_alive():
		return false
	var img: Image = _thread.wait_to_finish() as Image
	_thread = null
	is_building = false
	if img != null and not img.is_empty():
		texture = ImageTexture.create_from_image(img)
	build_ms = float(Time.get_ticks_usec() - _start_usec) / 1000.0
	if texture != null:
		map_ready.emit(texture)
		_base.queue_redraw()
	return texture != null


func is_ready() -> bool:
	return texture != null


func _join_thread() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	is_building = false


## Pure static builder (thread-safe): converts a row-major Region byte array into an RGB8 Image.
static func build_image(regions: PackedByteArray, map_size: int = WorldGen.BASE_GRID) -> Image:
	var expected: int = map_size * map_size
	if map_size <= 0 or regions.size() < expected:
		return Image.new()
	var data := PackedByteArray()
	data.resize(expected * 3)
	var fallback_r: int = FALLBACK_COLOR.r8
	var fallback_g: int = FALLBACK_COLOR.g8
	var fallback_b: int = FALLBACK_COLOR.b8
	var lut_r := PackedByteArray()
	var lut_g := PackedByteArray()
	var lut_b := PackedByteArray()
	lut_r.resize(6)
	lut_g.resize(6)
	lut_b.resize(6)
	for i in 6:
		var c: Color = REGION_COLORS.get(i, FALLBACK_COLOR)
		lut_r[i] = c.r8
		lut_g[i] = c.g8
		lut_b[i] = c.b8
	for idx in expected:
		var reg: int = regions[idx]
		var out_i: int = idx * 3
		if reg >= 0 and reg < 6:
			data[out_i] = lut_r[reg]
			data[out_i + 1] = lut_g[reg]
			data[out_i + 2] = lut_b[reg]
		else:
			data[out_i] = fallback_r
			data[out_i + 1] = fallback_g
			data[out_i + 2] = fallback_b
	return Image.create_from_data(map_size, map_size, false, Image.FORMAT_RGB8, data)
