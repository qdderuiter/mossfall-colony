class_name CameraRig
extends Camera3D
## Follow camera: an orthographic camera tilted 48 degrees below the horizon (42 degrees from straight
## down), smooth follow, scroll-wheel zoom (also +/- on the keypad), and a slight push-in while mining.
## Zoom 1 shows VIEW_PX logic pixels of height, like the 2D game did. In local co-op it frames every
## player and widens up to COOP_ZOOM_OUT; past that it names the far player (see Coop for the nudge).

const ZOOM_MIN := 0.8
const ZOOM_MAX := 2.5
const ZOOM_STEP := 1.1  # multiplier per wheel notch
const ZOOM_SMOOTH := 8.0
const MINE_ZOOM := 1.08  # extra zoom factor while mining
const FOLLOW_SPEED := 8.0
const PITCH_DEG := 48.0
const DISTANCE := 60.0  # metres from the focus point; orthographic, so only clipping matters
const NEAR := 1.0
const FAR := 200.0
const VIEW_PX := 900.0  # screen height in logic pixels at zoom 1 (the project's base height)
const FOCUS_HEIGHT := 0.8  # metres above the ground the camera looks at (chest height)

const PAN_HOLD := 4.0  # seconds the view stays on a spot sent by `centre_on` before it returns to the player

const NO_CELL := Vector2i(-1, -1)

const COOP_ZOOM_OUT := 1.6  # the shared view may widen to 1.6x the chosen zoom to keep every player on screen
const FRAME_MARGIN_PX := 140.0  # logic px kept between a framed player and the view edge, clear of the HUD bars
const FAR_SWITCH_PX := 24.0  # the other player must be this much farther out to take over as the far one
const FAR_RELEASE := 0.05  # the far player is let go once the group fits this much inside the full zoom-out

var base_zoom := 1.25
var player: Player
var terrain: TerrainView  # optional: the focus point follows the ground height
## Map rectangle (metres, x/z) the view stays inside.
var limit := Rect2(0.0, 0.0, 1.0e6, 1.0e6)
var zoom := 1.25
var _focus := Vector3.ZERO
var _pan_px := Vector2.ZERO  # logic position `centre_on` asked for
var _pan_left := 0.0  # seconds of the hold that remain
## Everyone the view frames (local co-op). With fewer than two it follows `player` alone.
var players: Array[Player] = []
## The player the view can no longer fit (nudged back, shown with an edge arrow); null while everyone fits.
var far_player: Player = null


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	keep_aspect = Camera3D.KEEP_HEIGHT
	near = NEAR
	far = FAR
	rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)
	zoom = base_zoom
	snap_to_target()
	current = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP)


func zoom_by(factor: float) -> void:
	base_zoom = clampf(base_zoom * factor, ZOOM_MIN, ZOOM_MAX)


## Jumps to the player at the current zoom (start of a run, screenshots).
func snap_to_target() -> void:
	zoom = base_zoom / clampf(needed_zoom_out(), 1.0, COOP_ZOOM_OUT)
	_focus = _target()
	_apply()


## Looks at a logic position (px) for PAN_HOLD seconds, then goes back to the player. Alert clicks use it.
func centre_on(px: Vector2) -> void:
	_pan_px = px
	_pan_left = PAN_HOLD


## Where the camera is looking, as a logic position (px).
func focus_px() -> Vector2:
	return Space.to_2d(_focus)


func _process(delta: float) -> void:
	_pan_left = maxf(_pan_left - delta, 0.0)
	var need := needed_zoom_out()
	if need > COOP_ZOOM_OUT:
		far_player = _far_player()
	elif need < COOP_ZOOM_OUT - FAR_RELEASE:  # a margin, so the arrow does not flicker at the limit
		far_player = null
	var want := base_zoom * (MINE_ZOOM if player != null and player.is_swinging() else 1.0) / clampf(need, 1.0, COOP_ZOOM_OUT)
	zoom = lerpf(zoom, want, clampf(delta * ZOOM_SMOOTH, 0.0, 1.0))
	_focus = _focus.lerp(_target(), 1.0 - exp(-FOLLOW_SPEED * delta))
	_apply()


## The players the view frames: two or more in the tree, else [].
func framed() -> Array[Player]:
	var out: Array[Player] = []
	for p in players:
		if is_instance_valid(p) and p.is_inside_tree():
			out.append(p)
	if out.size() < 2:
		out.clear()
	return out


## How much wider than the chosen zoom the view must be to fit every framed player (1.0 for one player).
func needed_zoom_out() -> float:
	var ps := framed()
	if ps.is_empty():
		return 1.0
	var box := _box_of(ps)
	var half := half_extent_px(base_zoom)
	return maxf(1.0, maxf((box.size.x * 0.5 + FRAME_MARGIN_PX) / half.x, (box.size.y * 0.5 + FRAME_MARGIN_PX) / half.y))


## The widest the framed players may spread (logic px, x and y) and still fit the view at full zoom-out.
func max_span_px() -> Vector2:
	return (half_extent_px(base_zoom / COOP_ZOOM_OUT) - Vector2.ONE * FRAME_MARGIN_PX) * 2.0


## Where a player standing at `at` may be so the group fits within `span`: `others` is the box around everyone else.
static func leash_point(others: Rect2, at: Vector2, span: Vector2) -> Vector2:
	return Vector2(clampf(at.x, others.end.x - span.x, others.position.x + span.x),
		clampf(at.y, others.end.y - span.y, others.position.y + span.y))


## The box the view centres on: every framed player, the far one (if any) counted at the edge of the view's
## reach, so the others stay on screen while the far one is beyond it (until Coop pulls them back).
func _frame_box(ps: Array[Player]) -> Rect2:
	if far_player == null or not ps.has(far_player):
		return _box_of(ps)
	var box := _box_of(_others(ps, far_player))
	return box.expand(leash_target(far_player))


## The nearest spot to `p` where the framed group still fits the widest view (Coop pulls the far player there).
func leash_target(p: Player) -> Vector2:
	var others := _others(framed(), p)
	if others.is_empty():
		return p.global_position
	return leash_point(_box_of(others), p.global_position, max_span_px())


static func _others(ps: Array[Player], p: Player) -> Array[Player]:
	var out: Array[Player] = []
	for o in ps:
		if o != p:
			out.append(o)
	return out


static func _box_of(ps: Array[Player]) -> Rect2:
	var box := Rect2(ps[0].global_position, Vector2.ZERO)
	for p in ps:
		box = box.expand(p.global_position)
	return box


## The framed player farthest from the view's centre. The smooth follow lags behind whoever walks away, so
## that is the one picked; the current pick stays until another is FAR_SWITCH_PX farther, and ties go to the later player.
func _far_player() -> Player:
	var centre := focus_px()
	var best: Player = null
	var best_d := -1.0
	for p in framed():
		var d := p.global_position.distance_to(centre)
		if d >= best_d:
			best = p
			best_d = d
	if far_player != null and is_instance_valid(far_player) and far_player in framed() \
			and far_player.global_position.distance_to(centre) + FAR_SWITCH_PX > best_d:
		return far_player
	return best


## Where the camera wants to look: the player, kept inside `limit` so the view stops at the map edge.
func _target() -> Vector3:
	if _pan_left > 0.0:
		var h := terrain.height_at_px(_pan_px) if terrain != null else 0.0
		return clamp_focus(Space.to_3d(_pan_px, h + FOCUS_HEIGHT))
	var ps := framed()
	if ps.is_empty() and (player == null or not player.is_inside_tree()):
		return _focus
	var px := _frame_box(ps).get_center() if not ps.is_empty() else player.global_position
	var h := terrain.height_at_px(px) if terrain != null else 0.0
	return clamp_focus(Space.to_3d(px, h + FOCUS_HEIGHT))


func clamp_focus(f: Vector3) -> Vector3:
	var half := _half_extent()
	f.x = _clamp_axis(f.x, limit.position.x + half.x, limit.end.x - half.x, limit.get_center().x)
	f.z = _clamp_axis(f.z, limit.position.y + half.y, limit.end.y - half.y, limit.get_center().y)
	return f


func _clamp_axis(v: float, lo: float, hi: float, mid: float) -> float:
	return mid if lo > hi else clampf(v, lo, hi)


## Half the visible ground area (metres): width, and depth along the map's y axis.
func _half_extent(at_zoom := zoom) -> Vector2:
	var height := _view_size(at_zoom)
	var aspect := 16.0 / 9.0
	if is_inside_tree():
		var vs := get_viewport().get_visible_rect().size
		aspect = vs.x / maxf(vs.y, 1.0)
	return Vector2(height * aspect * 0.5, height / sin(deg_to_rad(PITCH_DEG)) * 0.5)


## Half the visible ground area at zoom `at_zoom`, in logic px.
func half_extent_px(at_zoom: float) -> Vector2:
	return _half_extent(at_zoom) / Space.PX_TO_M


func _view_size(at_zoom := zoom) -> float:
	return VIEW_PX * Space.PX_TO_M / at_zoom


func _apply() -> void:
	size = _view_size()
	var back := Vector3(0.0, sin(deg_to_rad(PITCH_DEG)), cos(deg_to_rad(PITCH_DEG)))
	position = _focus + back * DISTANCE


## The map cell under a screen position (the mouse), or NO_CELL when it is off the screen or off the map.
## `ref_px` is a logic position (usually the colonist) whose ground height seeds the ray hit.
static func mouse_cell(cam: Camera3D, world: World, mouse: Vector2, ref_px: Vector2) -> Vector2i:
	if not cam.get_viewport().get_visible_rect().has_point(mouse):
		return NO_CELL
	var origin := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	if absf(dir.y) < 0.01:
		return NO_CELL
	var h := world.terrain_view.height_at_px(ref_px)
	var hit := origin
	for i in 2:  # one refinement with the ground height at the first hit
		hit = origin + dir * ((h - origin.y) / dir.y)
		h = world.terrain_view.height_at_px(Space.to_2d(hit))
	var c := world.cell_of(Space.to_2d(hit))
	return c if world.map_rect().has_point(world.center_of(c)) else NO_CELL
