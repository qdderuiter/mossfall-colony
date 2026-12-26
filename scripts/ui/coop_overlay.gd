class_name CoopOverlay
extends CanvasLayer
## What co-op puts on screen: the "reconnect controller" banner, each player's name over their head and the edge arrow
## towards an online partner out of view. Coop owns it; it reads Coop and the camera only.

const LAYER := PauseMenu.LAYER + 1  # the banner stays readable over the pause menu a disconnect opens
const EDGE := 24.0  # px kept from the screen edge
const BANNER_TOP := 96.0  # px from the top of the screen
const NAME_HEAD_M := 2.0  # metres above the ground of the head box the HUD keeps clear of tags (hud.gd HEAD_M)
const NAME_LIFT := 74.0  # px above that point: the top of that head box (hud.gd HEAD_CLEAR.y - 4)
const NAME_FONT := 15
const NAME_GAP := 4.0  # px between two stacked names
const NAME_PAD_X := 10.0  # px each side of a name that the next player's name keeps clear of
const ARROW_INSET := 56.0  # px the edge arrow keeps from the screen edge
const ARROW_SIZE := 18.0
const TEXT_SIZE := 17
const PANEL_ALPHA := 0.88

var coop: Coop
var banner: PanelContainer
var banner_label: Label
var arrow_player: Player = null  # the player the edge arrow points at this frame, null when none
var _canvas: Control


func _ready() -> void:
	layer = LAYER
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_world_marks)
	add_child(_canvas)
	banner = _pill(MenuTheme.SUN)
	banner.name = "ReconnectBanner"
	banner_label = banner.get_child(0) as Label


func _process(_delta: float) -> void:
	var lines: PackedStringArray = []
	for index: int in coop.waiting:
		lines.append("PLAYER %d · RECONNECT CONTROLLER" % index)
	banner.visible = not lines.is_empty()
	banner_label.text = "\n".join(lines)
	var cam := _camera()
	arrow_player = null
	if cam != null and not GameSession.menu_open:
		arrow_player = _partner_out_of_view(cam)
	_place_banner(_canvas.get_viewport_rect().size)
	_canvas.queue_redraw()


## Shrinks the banner to its text and pins it top centre.
func _place_banner(view: Vector2) -> void:
	banner.reset_size()
	banner.position = Vector2((view.x - banner.size.x) * 0.5, BANNER_TOP)


## A rounded box with one label, edged in `accent`.
func _pill(accent: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(MenuTheme.DEEP, PANEL_ALPHA)
	box.border_color = accent
	box.set_border_width_all(2)
	box.set_corner_radius_all(UiSpace.RADIUS_HUD)
	box.content_margin_left = UiSpace.M
	box.content_margin_right = UiSpace.M
	box.content_margin_top = UiSpace.S
	box.content_margin_bottom = UiSpace.S
	pill.add_theme_stylebox_override("panel", box)
	var label := MenuTheme.label("", TEXT_SIZE, MenuTheme.TEXT, 2, 0.3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(label)
	add_child(pill)
	return pill


## The player on another screen who is outside this view, null when there is none.
func _partner_out_of_view(cam: Camera3D) -> Player:
	var view := _canvas.get_viewport_rect()
	for p in coop.players():
		if not coop.main.is_on_screen(p.player_index) and not view.has_point(_ground_px(cam, coop.main.world, p)):
			return p
	return null


func _camera() -> CameraRig:
	if coop == null or coop.main == null:
		return null
	return coop.main.camera as CameraRig


## Names over the players' heads (with two or more, and not on the pause card's screen) and the edge arrow.
func _draw_world_marks() -> void:
	var cam := _camera()
	var ps := coop.players()
	if cam == null or ps.size() < 2 or GameSession.menu_open:
		return
	var world: World = coop.main.world
	var font := MenuTheme.font(2, 0.4)
	var taken: Array[Rect2] = []  # names already drawn: a player standing close by gets theirs one line higher
	for p in ps:
		if GameClock.is_paused():  # this layer is over the HUD: no name over the pause card
			break
		var px := p.global_position
		var head := Space.to_3d(px, world.terrain_view.height_at_px(px) + NAME_HEAD_M)
		if cam.is_position_behind(head):
			continue
		var at := cam.unproject_position(head) - Vector2(0.0, NAME_LIFT)
		var text := "P%d  %s" % [p.player_index, p.colonist_name]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT).x
		var box := Rect2(at - Vector2(width * 0.5 + NAME_PAD_X, NAME_FONT), Vector2(width + NAME_PAD_X * 2.0, NAME_FONT + NAME_GAP))
		while taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
			box.position.y -= box.size.y
		taken.append(box)
		at.y = box.end.y - NAME_GAP
		var base := Vector2(box.position.x + NAME_PAD_X, at.y)
		_canvas.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, 5, Color(0, 0, 0, 0.8))
		_canvas.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, p.accent_color)
	if arrow_player != null:
		_draw_edge_arrow(cam, world, arrow_player)


## A triangle at the screen edge pointing from the centre towards `p`, with their tag.
func _draw_edge_arrow(cam: Camera3D, world: World, p: Player) -> void:
	var view := _canvas.get_viewport_rect().size
	var tip := edge_point(view, _ground_px(cam, world, p))
	if tip == Vector2.INF:
		return
	var dir := (tip - view * 0.5).normalized()
	var side := dir.orthogonal() * ARROW_SIZE * 0.6
	var back := tip - dir * ARROW_SIZE
	var points := PackedVector2Array([tip, back + side, back - side])
	_canvas.draw_colored_polygon(points, p.accent_color)
	points.append(tip)
	_canvas.draw_polyline(points, Color(0, 0, 0, 0.7), 2.0, true)
	var font := MenuTheme.font(2, 0.4)
	var label := "P%d" % p.player_index
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT).x
	var at := back - dir * ARROW_SIZE + Vector2(-width * 0.5, NAME_FONT * 0.35)
	_canvas.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, 5, Color(0, 0, 0, 0.8))
	_canvas.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, p.accent_color)


## Where the edge arrow sits this frame (screen px), or Vector2.INF when there is none. For tests and captures.
func arrow_tip() -> Vector2:
	var cam := _camera()
	if arrow_player == null or cam == null:
		return Vector2.INF
	return edge_point(_canvas.get_viewport_rect().size, _ground_px(cam, coop.main.world, arrow_player))


## Where the arrow's tip goes on a `view`-sized screen for something at screen position `target`: on the
## rectangle ARROW_INSET inside the edge, along the line from the centre. Vector2.INF for the centre itself.
static func edge_point(view: Vector2, target: Vector2) -> Vector2:
	var centre := view * 0.5
	var dir := (target - centre).normalized()
	if dir == Vector2.ZERO:
		return Vector2.INF
	var half := centre - Vector2.ONE * ARROW_INSET
	var reach := INF  # distance along `dir` to the inset rectangle, the nearer of its vertical and horizontal sides
	if not is_zero_approx(dir.x):
		reach = minf(reach, half.x / absf(dir.x))
	if not is_zero_approx(dir.y):
		reach = minf(reach, half.y / absf(dir.y))
	return centre + dir * reach


## `p`'s feet on screen.
static func _ground_px(cam: Camera3D, world: World, p: Player) -> Vector2:
	return cam.unproject_position(Space.to_3d(p.global_position, world.terrain_view.height_at_px(p.global_position)))
