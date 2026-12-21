class_name WorldMap
extends Control
## Full world map overlay (#372): toggled with M, zooms 1x..4x, pans with drag or keys.
## Reuses Minimap's terrain texture and marker colours.

const PANEL_SIZE := Vector2(640.0, 668.0)
const MAP_AREA := Vector2(600.0, 600.0)
const MAP_ORIGIN := Vector2(20.0, 50.0)
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0
const ZOOM_STEP := 1.25
const PAN_KEY_SPEED := 380.0

const BG_COLOR := Color(0.05, 0.08, 0.13, 0.94)
const BORDER_COLOR := Color(0.32, 0.52, 0.72, 0.85)
const TEXT_COLOR := Color(0.92, 0.96, 0.99)
const MUTED_COLOR := Color(0.66, 0.76, 0.86)

var is_open := false
var world: World = null
var player: Player = null
var texture: ImageTexture = null
var zoom := 1.0
var pan_offset := Vector2.ZERO  # in unscaled map-area pixels from center
var pins: Array[Dictionary] = []

var _dragging := false
var _last_mouse := Vector2.ZERO


func _init() -> void:
	name = "WorldMap"
	visible = false
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP


func open(p_world: World, p_player: Player, p_tex: ImageTexture = null) -> void:
	world = p_world
	player = p_player
	if p_tex != null:
		texture = p_tex
	elif texture == null and world != null and world.gen != null:
		var img := Minimap.build_image(world.gen.regions, WorldGen.SIZE)
		if img != null and not img.is_empty():
			texture = ImageTexture.create_from_image(img)
	is_open = true
	visible = true
	GameSession.map_open = true
	_clamp_pan()
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	_dragging = false
	GameSession.map_open = false


func _exit_tree() -> void:
	if is_open:
		GameSession.map_open = false


func toggle(p_world: World, p_player: Player, p_tex: ImageTexture = null) -> void:
	if is_open:
		close()
	else:
		open(p_world, p_player, p_tex)


func set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	_clamp_pan()
	queue_redraw()


func pan_by(delta_px: Vector2) -> void:
	pan_offset += delta_px
	_clamp_pan()
	queue_redraw()


func _clamp_pan() -> void:
	var max_x := maxf(0.0, (MAP_AREA.x * zoom - MAP_AREA.x) * 0.5)
	var max_y := maxf(0.0, (MAP_AREA.y * zoom - MAP_AREA.y) * 0.5)
	pan_offset.x = clampf(pan_offset.x, -max_x, max_x)
	pan_offset.y = clampf(pan_offset.y, -max_y, max_y)


func _map_draw_rect() -> Rect2:
	var scaled := MAP_AREA * zoom
	var center := MAP_ORIGIN + MAP_AREA * 0.5 + pan_offset
	return Rect2(center - scaled * 0.5, scaled)


## Converts a map cell to local pixel coordinates inside this control.
func cell_to_map(cell: Vector2i) -> Vector2:
	var dr := _map_draw_rect()
	var u := clampf((float(cell.x) + 0.5) / float(WorldGen.SIZE), 0.0, 1.0)
	var v := clampf((float(cell.y) + 0.5) / float(WorldGen.SIZE), 0.0, 1.0)
	return dr.position + Vector2(u * dr.size.x, v * dr.size.y)


## Converts a local pixel coordinate inside the map area to a WorldGen cell.
func local_to_cell(local_pos: Vector2) -> Vector2i:
	var dr := _map_draw_rect()
	var u := clampf((local_pos.x - dr.position.x) / maxf(dr.size.x, 1.0), 0.0, 0.9999)
	var v := clampf((local_pos.y - dr.position.y) / maxf(dr.size.y, 1.0), 0.0, 0.9999)
	return Vector2i(int(u * WorldGen.SIZE), int(v * WorldGen.SIZE))


func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			set_zoom(zoom * ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			set_zoom(zoom / ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_mouse = mb.position
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		pan_by(mm.position - _last_mouse)
		_last_mouse = mm.position
		accept_event()


func _process(delta: float) -> void:
	if not is_open or GameSession.typing:
		return
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y -= 1.0
	if not move.is_zero_approx():
		pan_by(move.normalized() * PAN_KEY_SPEED * delta)


func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, PANEL_SIZE)
	draw_rect(outer, BG_COLOR, true)
	draw_rect(outer.grow(-1.0), BORDER_COLOR, false, 2.0)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(20.0, 32.0), "World map", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT_COLOR)
	var status := "Zoom %.1fx  ·  Scroll zoom  ·  Drag / WASD pan  ·  M / Esc close" % zoom
	draw_string(font, Vector2(140.0, 31.0), status, HORIZONTAL_ALIGNMENT_RIGHT, PANEL_SIZE.x - 160.0, 12, MUTED_COLOR)

	var clip := Rect2(MAP_ORIGIN, MAP_AREA)
	draw_set_transform(Vector2.ZERO)
	draw_rect(clip, Color(0.03, 0.06, 0.10, 1.0), true)

	var dr := _map_draw_rect()
	if texture != null:
		# Sample only the visible sub-region of the texture so zoomed views stay cleanly clipped.
		var vis := clip.intersection(dr)
		if vis.has_area():
			var src_x := (vis.position.x - dr.position.x) / dr.size.x * float(texture.get_width())
			var src_y := (vis.position.y - dr.position.y) / dr.size.y * float(texture.get_height())
			var src_w := vis.size.x / dr.size.x * float(texture.get_width())
			var src_h := vis.size.y / dr.size.y * float(texture.get_height())
			draw_texture_rect_region(texture, vis, Rect2(src_x, src_y, src_w, src_h))

	if world != null:
		for b: Building in world.buildings.values():
			if b == null:
				continue
			var pt := cell_to_map(b.cell)
			if not clip.has_point(pt):
				continue
			if b.id == "crash_pod":
				draw_rect(Rect2(pt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Minimap.PLAYER_RING, true)
				draw_rect(Rect2(pt - Vector2(2.8, 2.8), Vector2(5.6, 5.6)), Minimap.POD_COLOR, true)
			else:
				draw_rect(Rect2(pt - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), Minimap.BUILDING_COLOR, true)

	for pin: Dictionary in pins:
		if not pin.has("cell"):
			continue
		var pt := cell_to_map(pin.cell)
		if not clip.has_point(pt):
			continue
		var p_col: Color = pin.get("color", Minimap.DEFAULT_PIN_COLOR)
		var diamond := PackedVector2Array([
			pt + Vector2(0, -6),
			pt + Vector2(6, 0),
			pt + Vector2(0, 6),
			pt + Vector2(-6, 0),
		])
		draw_colored_polygon(diamond, p_col)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Minimap.PLAYER_RING, 1.2)

	if player != null and world != null:
		var p_pt := cell_to_map(world.cell_of(player.global_position))
		if clip.has_point(p_pt):
			draw_circle(p_pt, 5.5, Minimap.PLAYER_RING)
			draw_circle(p_pt, 3.8, Minimap.PLAYER_COLOR)

	draw_rect(clip, BORDER_COLOR, false, 1.5)
