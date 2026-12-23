class_name CameraRig
extends Camera3D
## Follow camera: an orthographic camera tilted 48 degrees below the horizon (42 degrees from straight
## down), 90-degree step yaw rotation, smooth follow, scroll-wheel zoom, optional edge pan, and a slight
## push-in while mining. Zoom 1 shows VIEW_PX logic pixels of height, like the 2D game did. In local
## co-op it frames every player and widens up to COOP_ZOOM_OUT; past that it names the far player
## (see Coop for the nudge).

const ZOOM_MIN := GameSettings.CAMERA_ZOOM_MIN
const ZOOM_MAX := GameSettings.CAMERA_ZOOM_MAX
const ZOOM_STEP := 1.1  # multiplier per wheel notch
const ZOOM_SMOOTH_TIME := 0.12  # seconds time constant for smooth zoom interpolation
const MINE_ZOOM := 1.08  # extra zoom factor while mining
const NUDGE_M := 0.07  # metres the view jumps towards a deposit when a hit lands, about 4 px at zoom 1.25
const NUDGE_SECONDS := 0.16  # time the view takes to slide back
const SIT_ZOOM := 1.1  # extra zoom factor while sitting on a bench or bonfire
const FOLLOW_SPEED := 8.0
const PITCH_DEG := 48.0
const YAW_STEP_DEG := 90.0
const YAW_EASE_TIME := 0.35  # seconds to ease a 90-degree step rotation
const DISTANCE := 60.0  # metres from the focus point; orthographic, so only clipping matters
const NEAR := 1.0
const FAR := 200.0
const VIEW_PX := 900.0  # screen height in logic pixels at zoom 1 (the project's base height)
const FOCUS_HEIGHT := 0.8  # metres above the ground the camera looks at (chest height)

const PAN_HOLD := 4.0  # seconds the view stays on a spot sent by `centre_on` before it returns to the player
const EDGE_PAN_MARGIN := 24.0  # pixels from viewport edge that trigger edge panning
const EDGE_PAN_SPEED := 14.0  # metres per second at zoom 1
const EDGE_PAN_RETURN_DELAY := 3.0  # seconds of player movement before edge pan returns

const NO_CELL := Vector2i(-1, -1)

# Photo mode (see PhotoMode): a free camera kept apart from the follow state, so leaving it snaps straight back.
const PHOTO_ZOOM_MIN := 0.6
const PHOTO_ZOOM_MAX := 4.0
const PHOTO_PITCH_MIN := 25.0  # any flatter looks under the ground at the screen's bottom edge
const PHOTO_PITCH_MAX := 85.0
const PHOTO_ROLL_MAX := 45.0
const DOF_SHARP := 0.2  # depth kept sharp each side of the focus, as a share of the view height
const DOF_RAMP := 0.3  # further depth over which the blur builds up, also as a share of the view height
const DOF_BLUR := 0.08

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
var yaw_deg := 0.0
var target_yaw_deg := 0.0
var _yaw_from_deg := 0.0
var _yaw_anim_t := 1.0
var _focus := Vector3.ZERO
var _pan_px := Vector2.ZERO  # logic position `centre_on` asked for
var _pan_left := 0.0  # seconds of the hold that remain
var _pan_cancel_on_move := false  # true when the active `centre_on` hold cancels on player movement
var _edge_offset := Vector3.ZERO  # world XZ offset from edge pan
var _edge_move_timer := 0.0  # seconds player has been moving while edge-panned
## Everyone the view frames (local co-op). With fewer than two it follows `player` alone.
var players: Array[Player] = []
## The player the view can no longer fit (nudged back, shown with an edge arrow); null while everyone fits.
var far_player: Player = null
var _nudge_dir := Vector3.ZERO  # ground direction of the last mining nudge
var _nudge_left := 0.0  # seconds until the view is back in place
var photo_active := false
var photo_yaw := 0.0
var photo_pitch := PITCH_DEG
var photo_roll := 0.0
var photo_zoom := 1.25
var photo_focus := Vector3.ZERO


## A mining hit landed in the logic direction `towards`: the view jumps slightly that way and slides back.
func nudge(towards: Vector2) -> void:
	if not GameSettings.camera_nudge:
		return
	_nudge_dir = Vector3(towards.x, 0.0, towards.y).normalized()
	_nudge_left = NUDGE_SECONDS


## How far the nudge moves the view right now (metres).
func nudge_offset() -> Vector3:
	var left := _nudge_left / NUDGE_SECONDS
	return _nudge_dir * NUDGE_M * left * left  # squared: fast at first, then settling


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	keep_aspect = Camera3D.KEEP_HEIGHT
	near = NEAR
	far = FAR
	base_zoom = clampf(GameSettings.camera_zoom, ZOOM_MIN, ZOOM_MAX)
	zoom = base_zoom
	snap_to_target()
	current = true


func start_photo() -> void:
	photo_active = true
	photo_yaw = yaw_deg
	photo_pitch = PITCH_DEG
	photo_roll = 0.0
	photo_zoom = zoom
	photo_focus = _focus
	_apply()


func end_photo() -> void:
	photo_active = false
	attributes = null
	_apply()


## `turn.x` orbits round the focus, `turn.y` tilts (positive looks flatter); degrees.
func photo_orbit(turn: Vector2) -> void:
	photo_yaw = fposmod(photo_yaw + turn.x, 360.0)
	photo_pitch = clampf(photo_pitch - turn.y, PHOTO_PITCH_MIN, PHOTO_PITCH_MAX)
	_apply()


func photo_roll_by(degrees: float) -> void:
	photo_roll = clampf(photo_roll + degrees, -PHOTO_ROLL_MAX, PHOTO_ROLL_MAX)
	_apply()


func photo_zoom_by(factor: float) -> void:
	photo_zoom = clampf(photo_zoom * factor, PHOTO_ZOOM_MIN, PHOTO_ZOOM_MAX)
	_apply()


## Slides the focus along the ground in a screen direction, staying on the map.
func photo_pan(dir: Vector2, delta: float) -> void:
	if dir.is_zero_approx():
		return
	var step := map_move_input_for_yaw(dir, photo_yaw, true) * (EDGE_PAN_SPEED / photo_zoom) * delta
	photo_focus.x = clampf(photo_focus.x + step.x, limit.position.x, limit.end.x)
	photo_focus.z = clampf(photo_focus.z + step.y, limit.position.y, limit.end.y)
	_apply()


func set_photo_depth_of_field(on: bool) -> void:
	var blur: CameraAttributesPractical = null
	if on and photo_active:
		blur = CameraAttributesPractical.new()
		blur.dof_blur_far_enabled = true
		blur.dof_blur_near_enabled = true
		blur.dof_blur_amount = DOF_BLUR
	attributes = blur
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if photo_active:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP, true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP, true)
	elif event.is_action_pressed("camera_rotate_left") and _can_rotate():
		rotate_step(-1)
	elif event.is_action_pressed("camera_rotate_right") and _can_rotate():
		rotate_step(1)


func _can_edge_pan() -> bool:
	if GameSession.menu_open:
		return false
	if player == null:
		return true
	return player.panel_machine == null and not player.log_open and not player.board_open \
		and not player.mailbox_open and player.build_state != Player.BuildState.MENU


func _can_rotate() -> bool:
	if not _can_edge_pan():
		return false
	if player == null:
		return true
	if player.build_state != Player.BuildState.NONE:
		return false
	if player.world != null:
		var cell := player.target_cell
		if player.world.building_at(cell) != null:
			return false
		if player.pipette_target() != null:  # Q picks that building instead
			return false
		if not player.world.deposit_at(cell).is_empty():
			return false
		if player.world.is_water(cell):
			return false
		if player.world.forage.can_pick(cell):
			return false
		if player.world.colony.settler_at(cell) != null:
			return false
		if player.world.fauna.animal_at(cell) != null:
			return false
		if player.buddy != null and player.buddy.is_faced_by(player):
			return false
	return true


func zoom_by(factor: float, persist := false) -> void:
	base_zoom = clampf(base_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if persist:
		GameSettings.camera_zoom = base_zoom
		GameSettings.save()


## Queues `steps` 90-degree yaw steps eased over YAW_EASE_TIME seconds.
func rotate_step(steps: int) -> void:
	if steps == 0:
		return
	_yaw_from_deg = yaw_deg
	target_yaw_deg += float(steps) * YAW_STEP_DEG
	_yaw_anim_t = 0.0


## Maps raw 2D movement input (x = right, y = down) according to yaw and screen-relative flag.
static func map_move_input_for_yaw(input: Vector2, yaw_degrees: float, screen_relative: bool) -> Vector2:
	if not screen_relative or input.is_zero_approx():
		return input
	return input.rotated(-deg_to_rad(yaw_degrees))


## Maps raw 2D movement input using this camera's current yaw and the player setting.
func map_move_input(input: Vector2) -> Vector2:
	return map_move_input_for_yaw(input, yaw_deg, GameSettings.camera_screen_relative_move)


## Normalised screen-space pan direction when `mouse` is within `margin` px of `rect` edges.
static func edge_pan_dir(mouse: Vector2, rect: Rect2, margin := EDGE_PAN_MARGIN) -> Vector2:
	if not rect.has_point(mouse):
		return Vector2.ZERO
	var d := Vector2.ZERO
	if mouse.x < rect.position.x + margin:
		d.x -= 1.0
	elif mouse.x > rect.end.x - margin:
		d.x += 1.0
	if mouse.y < rect.position.y + margin:
		d.y -= 1.0
	elif mouse.y > rect.end.y - margin:
		d.y += 1.0
	return d.normalized() if d.length_squared() > 0.0 else d


## Applies a screen-space edge pan step in world XZ coordinates, scaled by current yaw and zoom.
func pan_by_screen(dir: Vector2, delta: float) -> void:
	if dir.is_zero_approx():
		return
	var world_dir := map_move_input_for_yaw(dir, yaw_deg, true)
	var step := (EDGE_PAN_SPEED / maxf(zoom, ZOOM_MIN)) * delta
	_edge_offset += Vector3(world_dir.x, 0.0, world_dir.y) * step
	_edge_move_timer = 0.0


## Jumps to the player at the current zoom and target yaw (start of a run, screenshots).
func snap_to_target() -> void:
	zoom = base_zoom / clampf(needed_zoom_out(), 1.0, COOP_ZOOM_OUT)
	yaw_deg = fposmod(target_yaw_deg, 360.0)
	target_yaw_deg = yaw_deg
	_yaw_anim_t = 1.0
	_edge_offset = Vector3.ZERO
	_edge_move_timer = 0.0
	_focus = _target()
	_apply()


## Looks at a logic position (px) for PAN_HOLD seconds, then goes back to the player.
## Alert clicks keep the default hold; minimap/pin jumps pass `cancel_on_move = true`.
func centre_on(px: Vector2, cancel_on_move: bool = false) -> void:
	_pan_px = px
	_pan_left = PAN_HOLD
	_pan_cancel_on_move = cancel_on_move


## Where the camera is looking, as a logic position (px).
func focus_px() -> Vector2:
	return Space.to_2d(_focus)


## True while holding a view sent by `centre_on`.
func is_panning() -> bool:
	return _pan_left > 0.0


func _process(delta: float) -> void:
	if photo_active:
		return
	if _pan_left > 0.0:
		if _pan_cancel_on_move and player != null and player.velocity.length() > 1.0:
			_pan_left = 0.0
			_pan_cancel_on_move = false
		else:
			_pan_left = maxf(_pan_left - delta, 0.0)
			if _pan_left == 0.0:
				_pan_cancel_on_move = false
	if _yaw_anim_t < 1.0:
		_yaw_anim_t = minf(_yaw_anim_t + delta / YAW_EASE_TIME, 1.0)
		var eased := _yaw_anim_t * _yaw_anim_t * (3.0 - 2.0 * _yaw_anim_t)
		yaw_deg = lerpf(_yaw_from_deg, target_yaw_deg, eased)
		if _yaw_anim_t >= 1.0:
			yaw_deg = fposmod(target_yaw_deg, 360.0)
			target_yaw_deg = yaw_deg
	_update_edge_pan(delta)
	var need := needed_zoom_out()
	if need > COOP_ZOOM_OUT:
		far_player = _far_player()
	elif need < COOP_ZOOM_OUT - FAR_RELEASE:  # a margin, so the arrow does not flicker at the limit
		far_player = null
	var factor := MINE_ZOOM if player != null and player.is_swinging() else (SIT_ZOOM if player != null and player.is_sitting() else 1.0)
	var want := base_zoom * factor / clampf(need, 1.0, COOP_ZOOM_OUT)
	zoom = lerpf(zoom, want, 1.0 - exp(-delta / ZOOM_SMOOTH_TIME))
	_nudge_left = maxf(_nudge_left - delta, 0.0)
	_focus = _focus.lerp(_target(), 1.0 - exp(-FOLLOW_SPEED * delta))
	_apply()


func _update_edge_pan(delta: float) -> void:
	if not GameSettings.camera_edge_pan:
		_edge_offset = Vector3.ZERO
		_edge_move_timer = 0.0
		return
	if is_inside_tree() and _can_edge_pan():
		var dir := edge_pan_dir(get_viewport().get_mouse_position(), get_viewport().get_visible_rect())
		if not dir.is_zero_approx():
			pan_by_screen(dir, delta)
			return
	if not _edge_offset.is_zero_approx():
		if player != null and player.velocity.length() > 1.0:
			_edge_move_timer += delta
			if _edge_move_timer >= EDGE_PAN_RETURN_DELAY:
				_edge_offset = Vector3.ZERO
				_edge_move_timer = 0.0
		else:
			_edge_move_timer = 0.0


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


## Where the camera wants to look: the player(s) (plus optional edge-pan offset), kept inside `limit`.
func _target() -> Vector3:
	if _pan_left > 0.0:
		var h := terrain.height_at_px(_pan_px) if terrain != null else 0.0
		return clamp_focus(Space.to_3d(_pan_px, h + FOCUS_HEIGHT))
	var ps := framed()
	if ps.is_empty() and (player == null or not player.is_inside_tree()):
		return _focus
	var px := _frame_box(ps).get_center() if not ps.is_empty() else player.global_position
	var h := terrain.height_at_px(px) if terrain != null else 0.0
	return clamp_focus(Space.to_3d(px, h + FOCUS_HEIGHT) + _edge_offset)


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
	var w := height * aspect * 0.5
	var d := height / sin(deg_to_rad(PITCH_DEG)) * 0.5
	var c := absf(cos(deg_to_rad(yaw_deg)))
	var s := absf(sin(deg_to_rad(yaw_deg)))
	return Vector2(w * c + d * s, w * s + d * c)


## Half the visible ground area at zoom `at_zoom`, in logic px.
func half_extent_px(at_zoom: float) -> Vector2:
	return _half_extent(at_zoom) / Space.PX_TO_M


func _view_size(at_zoom := zoom) -> float:
	return VIEW_PX * Space.PX_TO_M / at_zoom


func _apply() -> void:
	var yaw := photo_yaw if photo_active else yaw_deg
	var pitch := photo_pitch if photo_active else PITCH_DEG
	rotation_degrees = Vector3(-pitch, yaw, photo_roll if photo_active else 0.0)
	size = _view_size(photo_zoom if photo_active else zoom)
	var yaw_rad := deg_to_rad(yaw)
	var pitch_rad := deg_to_rad(pitch)
	var back := Vector3(sin(yaw_rad) * cos(pitch_rad), sin(pitch_rad), cos(yaw_rad) * cos(pitch_rad))
	position = (photo_focus if photo_active else _focus + nudge_offset()) + back * DISTANCE
	var blur := attributes as CameraAttributesPractical
	if blur != null:  # the focus sits DISTANCE away; the sharp band grows with the view
		blur.dof_blur_near_distance = DISTANCE - size * DOF_SHARP
		blur.dof_blur_near_transition = size * DOF_RAMP
		blur.dof_blur_far_distance = DISTANCE + size * DOF_SHARP
		blur.dof_blur_far_transition = size * DOF_RAMP


## The map cell under a screen position (the mouse), or NO_CELL when it is off the screen or off the map.
## `ref_px` is a logic position (usually the colonist) whose ground height seeds the ray hit.
static func mouse_cell(cam: Camera3D, world: World, mouse: Vector2, ref_px: Vector2, lift := 0.0) -> Vector2i:
	if not cam.get_viewport().get_visible_rect().has_point(mouse):
		return NO_CELL
	var origin := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	if absf(dir.y) < 0.01:
		return NO_CELL
	var h := world.terrain_view.height_at_px(ref_px)
	var hit := origin
	for i in 2:  # one refinement with the ground height at the first hit
		hit = origin + dir * ((h + lift - origin.y) / dir.y)
		h = world.terrain_view.height_at_px(Space.to_2d(hit))
	var c := world.cell_of(Space.to_2d(hit))
	return c if world.map_rect().has_point(world.center_of(c)) else NO_CELL
