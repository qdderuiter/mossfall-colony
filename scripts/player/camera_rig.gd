class_name CameraRig
extends Camera3D
## Follow camera for one player: an orthographic camera tilted 48 degrees below the horizon
## (42 degrees from straight down), smooth follow, scroll-wheel zoom (also +/- on the keypad),
## and a slight push-in while mining. Zoom 1 shows VIEW_PX logic pixels of height, like the 2D game did.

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

var base_zoom := 1.25
var player: Player
var terrain: TerrainView  # optional: the focus point follows the ground height
## Map rectangle (metres, x/z) the view stays inside.
var limit := Rect2(0.0, 0.0, 1.0e6, 1.0e6)
var zoom := 1.25
var _focus := Vector3.ZERO
var _pan_px := Vector2.ZERO  # logic position `centre_on` asked for
var _pan_left := 0.0  # seconds of the hold that remain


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
	zoom = base_zoom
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
	var want := base_zoom * (MINE_ZOOM if player != null and player.is_swinging() else 1.0)
	zoom = lerpf(zoom, want, clampf(delta * ZOOM_SMOOTH, 0.0, 1.0))
	_focus = _focus.lerp(_target(), 1.0 - exp(-FOLLOW_SPEED * delta))
	_apply()


## Where the camera wants to look: the player, kept inside `limit` so the view stops at the map edge.
func _target() -> Vector3:
	if _pan_left > 0.0:
		var h := terrain.height_at_px(_pan_px) if terrain != null else 0.0
		return clamp_focus(Space.to_3d(_pan_px, h + FOCUS_HEIGHT))
	if player == null or not player.is_inside_tree():
		return _focus
	var px := player.global_position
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
func _half_extent() -> Vector2:
	var height := _view_size()
	var aspect := 16.0 / 9.0
	if is_inside_tree():
		var vs := get_viewport().get_visible_rect().size
		aspect = vs.x / maxf(vs.y, 1.0)
	return Vector2(height * aspect * 0.5, height / sin(deg_to_rad(PITCH_DEG)) * 0.5)


func _view_size() -> float:
	return VIEW_PX * Space.PX_TO_M / zoom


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
