class_name CoopOverlay
extends CanvasLayer
## What local co-op puts on screen: the join toast, the colonist choice of a joining player, the
## "reconnect controller" banner, each player's name over their head, the hold-to-leave ring and the edge
## arrow towards a player the camera can no longer fit, or an online partner out of view. Coop owns it; it reads
## Coop and the camera only.

const LAYER := PauseMenu.LAYER + 1  # the banner stays readable over the pause menu a disconnect opens
const EDGE := 24.0  # px kept from the screen edge
const TOAST_BOTTOM := 190.0  # px from the bottom: above the inventory bars and the help badge
const BANNER_TOP := 96.0  # px from the top: under the top bar and the goal line
const NAME_HEAD_M := 2.0  # metres above the ground of the head box the HUD keeps clear of tags (hud.gd HEAD_M)
const NAME_LIFT := 74.0  # px above that point: the top of that head box (hud.gd HEAD_CLEAR.y - 4)
const NAME_FONT := 15
const NAME_GAP := 4.0  # px between two stacked names
const NAME_PAD_X := 10.0  # px each side of a name that the next player's name keeps clear of
const ARROW_INSET := 56.0  # px the edge arrow keeps from the screen edge
const ARROW_SIZE := 18.0
const RING_RADIUS := 14.0
const RING_WIDTH := 4.0
const CARD_SCALE := 0.55  # character-select cards, shrunk to sit beside the game
const CARD_GAP := 18
const TEXT_SIZE := 17
const PANEL_ALPHA := 0.88

var coop: Coop
var toast: PanelContainer
var toast_label: Label
var banner: PanelContainer
var banner_label: Label
var picker: GlassPanel
var picker_cards: Array[CharacterCard] = []
var picker_focus := 0
var arrow_player: Player = null  # the player the edge arrow points at this frame, null when none
var _picker_title: Label
var _picker_hint: Label
var _stick := 0  # the direction the stick last stepped the picker, so one tilt steps once
var _canvas: Control


func _ready() -> void:
	layer = LAYER
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_world_marks)
	add_child(_canvas)
	toast = _pill(MenuTheme.TEAL)
	toast.name = "JoinToast"
	toast_label = toast.get_child(0) as Label
	banner = _pill(MenuTheme.SUN)
	banner.name = "ReconnectBanner"
	banner_label = banner.get_child(0) as Label
	_build_picker()


func _process(_delta: float) -> void:
	toast.visible = coop.toast_showing() and not GameSession.menu_open
	if toast.visible:
		var device := coop.toast_device
		var pad := not InputSetup.HALVES.has(device)
		toast_label.text = "%s: press %s to join as player %d" % [
			"Gamepad" if pad else "Arrow keys", InputSetup.join_text(device), coop.free_index()]
	var lines: PackedStringArray = []
	for index: int in coop.waiting:
		lines.append("PLAYER %d · RECONNECT CONTROLLER" % index)
	banner.visible = not lines.is_empty()
	banner_label.text = "\n".join(lines)
	var cam := _camera()
	arrow_player = null
	if cam != null and not GameSession.menu_open:
		arrow_player = cam.far_player if cam.far_player != null else _partner_out_of_view(cam)
	_place_panels(_canvas.get_viewport_rect().size)
	_canvas.queue_redraw()


## Shrinks the toast, banner and picker to their text and pins them: toast bottom right (player 2's side, above
## the bars and the minimap), banner top centre, picker right of centre.
func _place_panels(view: Vector2) -> void:
	for c: Control in [toast, banner, picker]:
		c.reset_size()
	toast.position = Vector2(view.x - toast.size.x - EDGE, view.y - toast.size.y - TOAST_BOTTOM)
	banner.position = Vector2((view.x - banner.size.x) * 0.5, BANNER_TOP)
	picker.position = Vector2(view.x - picker.size.x - EDGE, (view.y - picker.size.y) * 0.5)


## Shows the colonist choice for player `index`, steered by `device`, starting on preset `first_id`.
func open_picker(index: int, device: String, first_id: String) -> void:
	_picker_title.text = "PLAYER %d  //  CHOOSE YOUR COLONIST" % index
	if InputSetup.HALVES.has(device):
		var half := "p%d_" % InputSetup.HALVES[device]
		_picker_hint.text = "%s %s choose   ·   %s join   ·   %s cancel" % [InputSetup.key_name(half + "left"),
			InputSetup.key_name(half + "right"), InputSetup.key_name(half + "use"), InputSetup.key_name(half + "cancel")]
	else:
		_picker_hint.text = "Stick choose   ·   A join   ·   B cancel"
	picker_focus = 0
	for i in picker_cards.size():
		if picker_cards[i].character.id == first_id:
			picker_focus = i
	_stick = 0
	_show_focus()
	picker.visible = true


func close_picker() -> void:
	picker.visible = false


## Moves the choice `step` cards along, wrapping round.
func picker_step(step: int) -> void:
	picker_focus = wrapi(picker_focus + step, 0, picker_cards.size())
	_show_focus()
	Sfx.trigger("ui_hover")


## Steps once per stick tilt; true when the motion was a tilt the picker used or let go of.
func picker_stick(motion: InputEventJoypadMotion) -> bool:
	if motion.axis != JOY_AXIS_LEFT_X:
		return false
	var dir := 0
	if absf(motion.axis_value) >= InputSetup.AXIS_WAKE:
		dir = 1 if motion.axis_value > 0.0 else -1
	if dir != 0 and dir != _stick:
		picker_step(dir)
	_stick = dir
	return true


## The preset id the choice is on.
func picker_choice() -> String:
	return String(picker_cards[picker_focus].character.id)


func _show_focus() -> void:
	for i in picker_cards.size():
		picker_cards[i].selected = i == picker_focus


func _build_picker() -> void:
	picker = GlassPanel.new()
	picker.name = "JoinPicker"
	picker.theme = MenuTheme.make()
	picker.visible = false
	picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	picker.add_child(box)
	_picker_title = MenuTheme.label("", 22, MenuTheme.TEXT, 4, 0.4)
	box.add_child(_picker_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", CARD_GAP)
	for c in Characters.PRESETS:
		var card := CharacterCard.new(c)
		card.focus_mode = Control.FOCUS_NONE  # steered by the joining device only, never by player 1's keys or mouse
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(card)
		picker_cards.append(card)
	row.scale = Vector2.ONE * CARD_SCALE
	var frame := Control.new()  # a container ignores scale, so a plain control holds the scaled row
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)
	frame.custom_minimum_size = row.get_combined_minimum_size() * CARD_SCALE
	box.add_child(frame)
	_picker_hint = MenuTheme.label("", 15, MenuTheme.DIM, 1)
	box.add_child(_picker_hint)
	add_child(picker)


## A rounded box with one label, edged in `accent`.
func _pill(accent: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(MenuTheme.DEEP, PANEL_ALPHA)
	box.border_color = accent
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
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


## Names over the players' heads (with two or more), their leave rings, and the edge arrow.
func _draw_world_marks() -> void:
	var cam := _camera()
	var ps := coop.players()
	if cam == null or ps.size() < 2 or GameSession.menu_open:
		return
	var world: World = coop.main.world
	var font := MenuTheme.font(2, 0.4)
	var taken: Array[Rect2] = []  # names already drawn: a player standing close by gets theirs one line higher
	for p in ps:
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
		var held := coop.leave_progress(p.player_index)
		if held > 0.0:
			var ring := at - Vector2(0.0, NAME_FONT + RING_RADIUS)
			_canvas.draw_arc(ring, RING_RADIUS, 0.0, TAU, 32, Color(0, 0, 0, 0.6), RING_WIDTH + 2.0, true)
			_canvas.draw_arc(ring, RING_RADIUS, -PI / 2.0, -PI / 2.0 + TAU * held, 32, p.accent_color, RING_WIDTH, true)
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
