class_name SettlerBubbles
extends CanvasLayer
## Draws small floating speech bubbles above nearby settlers using data from `Barks`.
## Runs as its own CanvasLayer overlay so it stays decoupled from hud.gd, respects
## `GameSettings.chatter`, hides past Barks.MAX_CAMERA_CELLS, and uses TagLayout to avoid
## overlapping name tags, player heads, and machine status lamps.

const LAYER_ORDER := 2
const HEAD_M := 2.25  # height above ground (m) for a settler's speech bubble anchor
const SETTLER_TAG_M := 2.0  # height above ground (m) of hud.gd's settler hover/name tag
const SETTLER_TAG_FONT := 15  # match hud.gd TAG_FONT for settler hover tag bounds
const SETTLER_TAG_PAD := Vector2(16.0, 6.0)  # match hud.gd _tag_box pill padding
const SETTLER_TAG_OFFSET := Vector2(8.0, 8.0)  # match hud.gd _tag_box bottom-centre offset
const BUILDING_TAG_M := 2.2  # estimated height (m) of building name tags for obstacle clearance
const BUILDING_TAG_EST_SIZE := Vector2(96.0, 22.0)  # conservative box around a building tag
const HEAD_CLEAR := Vector2(44.0, 56.0)
const SCAN_INTERVAL := 0.5  # game seconds between ambient chatter checks
const BUBBLE_FONT := 13
const PAD_X := 10.0
const PAD_Y := 5.0
const CORNER_RADIUS := UiSpace.RADIUS_CONTROL
const FADE_SEC := 0.25
const BUBBLE_BG := Color(0.08, 0.12, 0.16, 0.88)
const BUBBLE_BORDER := Color(0.45, 0.68, 0.76, 0.60)
const BUBBLE_TEXT := Color(0.95, 0.97, 0.99, 1.0)
const MAX_AMBIENT_DIST_SQ := (Barks.MAX_CAMERA_CELLS * float(World.TILE)) * (Barks.MAX_CAMERA_CELLS * float(World.TILE))
const CHANCE_PER_SCAN := 0.12  # ambient chatter chance per eligible settler per scan
const EXCHANGE_CHANCE_PER_SCAN := 0.08  # rare exchange chance when two settlers are close
const HEART_M := 2.7  # height above ground (m) of a wish heart, just above the bubble anchor
const HEART_PX := 14.0  # on-screen width of a wish heart; the overlay is in screen pixels, so zoom does not shrink it
const HEART_COLOUR := Color(0.95, 0.42, 0.52, 0.95)

var world: World
var camera: CameraRig
var status_lamps: StatusLamps

var _canvas: Control
var _active: Array[Dictionary] = []  # {settler, text, show_at, expires_at, rect}
var _last_spoken: Dictionary = {}  # settler_name -> game time (float)
var _slot_by_settler: Dictionary = {}  # settler_name -> int
var _last_exchange_at := -1.0
var _exchange_slot := 0
var _scan_age := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = LAYER_ORDER
	_canvas = _BubbleCanvas.new()
	_canvas.owner_layer = self
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)


func setup(p_world: World, p_camera: CameraRig, p_status_lamps: StatusLamps = null) -> void:
	world = p_world
	camera = p_camera
	status_lamps = p_status_lamps
	var seed_val := world.gen.seed_value if world != null and world.gen != null else 0
	_rng.seed = seed_val * 31 + 17


func _process(delta: float) -> void:
	if world == null or camera == null:
		return
	var dt := GameClock.scaled(delta)
	step(dt, GameClock.elapsed)
	if _canvas != null:
		# This layer is over the HUD, so it makes way for the pause card. Bubbles check chatter themselves.
		_canvas.visible = not GameSession.menu_open and not GameClock.is_paused()
		if _canvas.visible:
			_canvas.queue_redraw()


## Advances active bubbles and optionally triggers new ambient chatter or rare exchanges.
func step(dt: float, now: float = -1.0) -> void:
	var t := GameClock.elapsed if now < 0.0 else now
	if not GameSettings.chatter:
		_active.clear()
		return
	_prune_expired(t)
	if world == null or world.colony == null:
		return
	if dt <= 0.0:
		return
	_scan_age += dt
	if _scan_age < SCAN_INTERVAL:
		return
	_scan_age = 0.0
	_try_ambient(t)


## Removes bubbles past their expiry timestamp or whose settler was freed.
func _prune_expired(now: float) -> void:
	var kept: Array[Dictionary] = []
	for entry in _active:
		var settler_ref: Variant = entry.get("settler")
		if is_instance_valid(settler_ref) and float(entry.expires_at) > now:
			kept.append(entry)
	_active = kept


## Returns the count of currently tracked bubbles (including pending exchange replies).
func active_count() -> int:
	return _active.size()


## Returns the list of currently active bubble dictionaries.
func active_bubbles() -> Array[Dictionary]:
	return _active.duplicate()


## Clears all active bubbles and resets cooldown timers (useful for tests or resets).
func clear() -> void:
	_active.clear()
	_last_spoken.clear()
	_slot_by_settler.clear()
	_last_exchange_at = -1.0
	_exchange_slot = 0
	_scan_age = 0.0


## True when `s` is within Barks.MAX_CAMERA_CELLS of `cam_focus_px`.
func is_within_camera(s: Settler, cam_focus_px: Vector2) -> bool:
	if s == null or not is_instance_valid(s) or s.at_home:
		return false
	return s.global_position.distance_squared_to(cam_focus_px) <= MAX_AMBIENT_DIST_SQ


## Attempts to queue a deterministic bark for `s` at `now`. Returns true if added.
func trigger_line(s: Settler, now: float = -1.0, ctx: Dictionary = {}) -> bool:
	if s == null or not is_instance_valid(s):
		return false
	var t := GameClock.elapsed if now < 0.0 else now
	_prune_expired(t)
	var last := float(_last_spoken.get(s.settler_name, -1.0))
	if not Barks.can_speak(last, t, _active.size()):
		return false
	var slot := int(_slot_by_settler.get(s.settler_name, 0))
	var seed_val := world.gen.seed_value if world != null and world.gen != null else 0
	var day := GameClock.day_number()
	var use_ctx := Barks.context_for(s, world) if ctx.is_empty() else ctx
	var row := Barks.pick_line(s.settler_name, day, seed_val, use_ctx, slot)
	if row.is_empty():
		return false
	_slot_by_settler[s.settler_name] = slot + 1
	_last_spoken[s.settler_name] = t
	_active.append({
		"settler": s,
		"text": str(row.text),
		"show_at": t,
		"expires_at": t + Barks.BUBBLE_DURATION,
		"rect": Rect2(),
	})
	return true


## Shows `text` over `s` now, for a thank-you (not ambient chatter, so it ignores the usual cap).
func say(s: Settler, text: String, now: float = -1.0) -> void:
	if s == null or not is_instance_valid(s):
		return
	var t := GameClock.elapsed if now < 0.0 else now
	_active.append({
		"settler": s,
		"text": text,
		"show_at": t,
		"expires_at": t + Barks.BUBBLE_DURATION,
		"rect": Rect2(),
	})


## Attempts to trigger a short two-settler exchange between `a` and `b`. Returns true if added.
func trigger_exchange(a: Settler, b: Settler, now: float = -1.0) -> bool:
	if a == null or b == null or a == b:
		return false
	if not is_instance_valid(a) or not is_instance_valid(b):
		return false
	var t := GameClock.elapsed if now < 0.0 else now
	_prune_expired(t)
	var dist_cells := a.global_position.distance_to(b.global_position) / float(World.TILE)
	if not Barks.can_exchange(_last_exchange_at, t, dist_cells, _active.size()):
		return false
	var last_a := float(_last_spoken.get(a.settler_name, -1.0))
	var last_b := float(_last_spoken.get(b.settler_name, -1.0))
	if not Barks.can_speak(last_a, t, _active.size()) or not Barks.can_speak(last_b, t, _active.size() + 1):
		return false
	var seed_val := world.gen.seed_value if world != null and world.gen != null else 0
	var ex := Barks.pick_exchange(a.settler_name, b.settler_name, GameClock.day_number(), seed_val, _exchange_slot)
	if ex.is_empty():
		return false
	_exchange_slot += 1
	_last_exchange_at = t
	_last_spoken[a.settler_name] = t
	_last_spoken[b.settler_name] = t + Barks.EXCHANGE_REPLY_DELAY
	_active.append({
		"settler": a,
		"text": str(ex.a),
		"show_at": t,
		"expires_at": t + Barks.BUBBLE_DURATION,
		"rect": Rect2(),
	})
	_active.append({
		"settler": b,
		"text": str(ex.b),
		"show_at": t + Barks.EXCHANGE_REPLY_DELAY,
		"expires_at": t + Barks.EXCHANGE_REPLY_DELAY + Barks.BUBBLE_DURATION,
		"rect": Rect2(),
	})
	return true


func _try_ambient(now: float) -> void:
	if _active.size() >= Barks.MAX_BUBBLES:
		return
	var focus := camera.focus_px() if camera != null and is_instance_valid(camera) else Vector2.ZERO
	var outside: Array[Settler] = []
	for s in world.colony.settlers:
		if is_within_camera(s, focus):
			outside.append(s)
	if outside.is_empty():
		return
	# Rare two-settler exchange check first
	if outside.size() >= 2 and _rng.randf() < EXCHANGE_CHANCE_PER_SCAN:
		for i in outside.size():
			for j in range(i + 1, outside.size()):
				if trigger_exchange(outside[i], outside[j], now):
					return
	for s in outside:
		if _active.size() >= Barks.MAX_BUBBLES:
			break
		if _rng.randf() < CHANCE_PER_SCAN:
			trigger_line(s, now)


## Collects on-screen rects of status lamps, output badges, player heads, settler hover tags, and nearby building tags.
func collect_obstacles(cam: Camera3D) -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	if status_lamps != null:
		obstacles.append_array(status_lamps.screen_rects(cam))
		obstacles.append_array(status_lamps.output_icon_rects(cam))
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("players"):
			if not is_instance_valid(p) or not (p is Node2D):
				continue
			var pos2 := (p as Node2D).global_position
			var h := world.terrain_view.height_at_px(pos2) if world != null and world.terrain_view != null else 0.0
			var head3 := Space.to_3d(pos2, h + HEAD_M)
			if cam.is_position_behind(head3):
				continue
			var head := cam.unproject_position(head3)
			obstacles.append(Rect2(head - Vector2(HEAD_CLEAR.x * 0.5, HEAD_CLEAR.y - 8.0), HEAD_CLEAR))
	if world != null and camera != null and is_instance_valid(camera):
		var focus := camera.focus_px()
		if world.colony != null:
			var font := ThemeDB.fallback_font
			for s: Settler in world.colony.settlers:
				if not is_within_camera(s, focus):
					continue
				var sh := world.terrain_view.height_at_px(s.global_position) if world.terrain_view != null else 0.0
				var stag3 := Space.to_3d(s.global_position, sh + SETTLER_TAG_M)
				if cam.is_position_behind(stag3):
					continue
				var sat := cam.unproject_position(stag3)
				var ts := font.get_string_size(s.status_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, SETTLER_TAG_FONT)
				var size := Vector2(ts.x, font.get_height(SETTLER_TAG_FONT))
				obstacles.append(Rect2(sat - Vector2(size.x * 0.5 + SETTLER_TAG_OFFSET.x, size.y + SETTLER_TAG_OFFSET.y), size + SETTLER_TAG_PAD))
		for b: Building in world.buildings.values():
			if not is_instance_valid(b):
				continue
			if b.global_position.distance_squared_to(focus) > MAX_AMBIENT_DIST_SQ:
				continue
			var h := world.terrain_view.height_at_px(b.global_position) if world.terrain_view != null else 0.0
			var tag3 := Space.to_3d(b.global_position, h + BUILDING_TAG_M)
			if cam.is_position_behind(tag3):
				continue
			var pt := cam.unproject_position(tag3)
			obstacles.append(Rect2(pt - Vector2(BUILDING_TAG_EST_SIZE.x * 0.5, BUILDING_TAG_EST_SIZE.y), BUILDING_TAG_EST_SIZE))
	return obstacles


## Computes non-overlapping screen rectangles for visible bubbles using TagLayout.resolve.
func compute_layout(cam: Camera3D, view: Rect2, extra_obstacles: Array[Rect2] = []) -> Array[Rect2]:
	var font := ThemeDB.fallback_font
	var wanted: Array[Rect2] = []
	var focus := camera.focus_px() if camera != null and is_instance_valid(camera) else Vector2.ZERO
	var now := GameClock.elapsed
	for entry in _active:
		var settler_ref: Variant = entry.get("settler")
		if not is_instance_valid(settler_ref):
			wanted.append(Rect2())
			continue
		var s: Settler = settler_ref as Settler
		if s == null or float(entry.show_at) > now or not is_within_camera(s, focus):
			wanted.append(Rect2())
			continue
		var h := world.terrain_view.height_at_px(s.global_position) if world != null and world.terrain_view != null else 0.0
		var pos3 := Space.to_3d(s.global_position, h + HEAD_M)
		if cam.is_position_behind(pos3):
			wanted.append(Rect2())
			continue
		var anchor := cam.unproject_position(pos3)
		var size := _bubble_size(font, str(entry.text))
		wanted.append(Rect2(Vector2(anchor.x - size.x * 0.5, anchor.y - size.y - 6.0), size))
	var obstacles := collect_obstacles(cam)
	obstacles.append_array(extra_obstacles)
	return TagLayout.resolve(wanted, obstacles, view)


func _bubble_size(font: Font, text: String) -> Vector2:
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BUBBLE_FONT)
	return Vector2(ts.x + PAD_X * 2.0, font.get_height(BUBBLE_FONT) + PAD_Y * 2.0)


func _draw_bubbles(canvas: Control) -> void:
	if not GameSettings.chatter or world == null or camera == null or _active.is_empty():
		return
	var cam: Camera3D = camera if camera is Camera3D else get_viewport().get_camera_3d()
	if cam == null:
		return
	var view := get_viewport().get_visible_rect()
	var laid := compute_layout(cam, view)
	var font := ThemeDB.fallback_font
	var now := GameClock.elapsed
	var sb := StyleBoxFlat.new()
	sb.bg_color = BUBBLE_BG
	sb.border_color = BUBBLE_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(CORNER_RADIUS)
	for i in _active.size():
		var entry: Dictionary = _active[i]
		if not is_instance_valid(entry.get("settler")):
			continue
		var r: Rect2 = laid[i]
		if r.size.x <= 0.0 or float(entry.show_at) > now:
			continue
		var age := now - float(entry.show_at)
		var left := float(entry.expires_at) - now
		var alpha := clampf(minf(age, left) / FADE_SEC, 0.0, 1.0)
		if alpha <= 0.01:
			continue
		sb.bg_color = Color(BUBBLE_BG.r, BUBBLE_BG.g, BUBBLE_BG.b, BUBBLE_BG.a * alpha)
		sb.border_color = Color(BUBBLE_BORDER.r, BUBBLE_BORDER.g, BUBBLE_BORDER.b, BUBBLE_BORDER.a * alpha)
		canvas.draw_style_box(sb, r)
		var text_pos := Vector2(r.position.x + PAD_X, r.position.y + PAD_Y + font.get_ascent(BUBBLE_FONT))
		canvas.draw_string(font, text_pos, str(entry.text), HORIZONTAL_ALIGNMENT_LEFT, -1, BUBBLE_FONT,
			Color(BUBBLE_TEXT.r, BUBBLE_TEXT.g, BUBBLE_TEXT.b, alpha))
		entry.rect = r


## A small heart over each settler who has a wish up, so the player can see who is asking.
func _draw_hearts(canvas: Control) -> void:
	if world == null or camera == null or not is_instance_valid(camera):
		return
	var cam: Camera3D = camera if camera is Camera3D else get_viewport().get_camera_3d()
	if cam == null:
		return
	var focus := camera.focus_px()
	for s: Settler in world.colony.settlers:
		if s.wish == "" or not is_within_camera(s, focus):
			continue
		var h := world.terrain_view.height_at_px(s.global_position) if world.terrain_view != null else 0.0
		var pos3 := Space.to_3d(s.global_position, h + HEART_M)
		if cam.is_position_behind(pos3):
			continue
		_draw_heart(canvas, cam.unproject_position(pos3))


## A heart `HEART_PX` wide: two round lobes on a point.
func _draw_heart(canvas: Control, centre: Vector2) -> void:
	var r := HEART_PX * 0.25
	canvas.draw_circle(centre + Vector2(-r, -r * 0.5), r, HEART_COLOUR)
	canvas.draw_circle(centre + Vector2(r, -r * 0.5), r, HEART_COLOUR)
	canvas.draw_colored_polygon(PackedVector2Array([
		centre + Vector2(-2.0 * r, -r * 0.3),
		centre + Vector2(2.0 * r, -r * 0.3),
		centre + Vector2(0.0, 2.0 * r),
	]), HEART_COLOUR)


class _BubbleCanvas extends Control:
	var owner_layer: SettlerBubbles

	func _draw() -> void:
		if owner_layer != null:
			owner_layer._draw_bubbles(self)
			owner_layer._draw_hearts(self)
