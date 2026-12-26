class_name AlertStrip
extends Control
## The calm alerts row under the HUD's goal line (top left): one small round icon per alert type
## ("3 drills full" is one icon with a 3), at most Alerts.MAX_SHOWN, the rest in a "+N" chip. Hover shows
## the text, click centres the camera on the nearest place (click again for the next one), right click
## mutes that type (restore it in Settings). Nothing flashes; a soft chime is optional (GameSettings).
## Real-time: it keeps showing while the game is paused.

signal message(text: String)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "AlertStrip", "when": "start", "order": 700, "sends": {"message": "show_message"}, "first_player": "bind"}
const POS := Vector2(16.0, 14.0)  # where the row sits without a goal line, else it moves under it
const ICON := 34.0  # icon diameter
const GAP := 6.0
const GLYPH_FONT := 17
const COUNT_FONT := 12
const TIP_FONT := 15
const TIP_PAD := 10.0
const SCAN_SECONDS := 0.1  # real seconds between scans, so new alerts appear promptly without polling every frame
const COL_FILL := Color(0.06, 0.07, 0.16, 0.82)
const COL_RING := {"warn": Color(1.0, 0.72, 0.38), "info": Color(0.32, 0.86, 0.78)}
const SEVERITY_SHAPES := {"warn": "triangle", "info": "circle"}
const CHIME := preload("res://assets/audio/alert_strip.wav")
const CHIME_VOLUME_DB := -18.0

var world: World
var menus: Array[BuildMenu] = []  # the strip steps aside for an open build menu on the left...
var panels: Array[BuildingPanel] = []  # ...and for the open panel of a building
var goal_overlay: GoalOverlay  # set by the goal line; the row sits under it
var board := Alerts.new()
var shown := {"rows": [] as Array[Dictionary], "more": 0}
var _age := 1.0e9
var _hover := -1
var _clicks := {}  # alert id -> how many times it was clicked, to step through its places
var _known := {}  # alert id -> true while it is on screen, to chime only for a new one
var _chime: AudioStreamPlayer


func _ready() -> void:
	position = POS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_chime = AudioStreamPlayer.new()
	_chime.stream = CHIME
	_chime.volume_db = CHIME_VOLUME_DB
	add_child(_chime)


## Watches the first player's `p_world` for alerts.
func bind(p_world: World, _p_player: Player) -> void:
	world = p_world


func _process(delta: float) -> void:
	_age += delta
	position = Vector2(_left_edge(), _top_edge())
	if world == null or _age < SCAN_SECONDS:
		return
	_age = 0.0
	refresh()


## y of the strip: under the goal line, or under whatever stands in its place.
func _top_edge() -> float:
	return goal_overlay.bottom() + GoalOverlay.BELOW_GAP if is_instance_valid(goal_overlay) else POS.y


## x of the strip: the screen margin, or just right of an open build menu or building panel that reaches up into it.
func _left_edge() -> float:
	var x := POS.x
	for m in menus:
		var dock := m.dock_rect() if m.visible else Rect2()  # the bar and the card over it
		if m.visible and dock.position.y < _top_edge() + size.y + GAP:
			x = maxf(x, dock.end.x + GAP)
	for panel in panels:
		if panel.visible and panel.position.y < _top_edge() + size.y + GAP:
			x = maxf(x, panel.get_rect().end.x + GAP)
	return x


## Rescans the world now and resizes the strip to its icons.
func refresh() -> void:
	board.update(world, GameClock.elapsed)
	shown = board.shown()
	var rows := (shown.rows as Array).size() + (1 if shown.more > 0 else 0)
	size = Vector2(rows * (ICON + GAP) - GAP if rows > 0 else 0.0, ICON)
	var now := {}
	var fresh := false
	for g: Dictionary in shown.rows:
		var aid := str(g.id)
		now[aid] = true
		if not _known.has(aid):
			fresh = true
			GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ALERT, "alert:%s" % aid, str(g.get("text", aid)))
	_known = now
	if fresh and GameSettings.alert_chime and _chime.is_inside_tree():
		if not Sfx.trigger("alert_chime"):
			_chime.play()
	queue_redraw()


func _row_rect(i: int) -> Rect2:
	return Rect2(Vector2(i * (ICON + GAP), 0.0), Vector2(ICON, ICON))


func _row_at(pos: Vector2) -> int:
	var rows := (shown.rows as Array).size()
	for i in rows:
		if _row_rect(i).has_point(pos):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _row_at(event.position)
		if h != _hover:
			_hover = h
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var i := _row_at(event.position)
		if i < 0:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			click_row(i)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var id: String = shown.rows[i].id
			mute(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		queue_redraw()


## Centres the camera on the nearest place of row `i` (the next nearest on each further click).
func click_row(i: int) -> void:
	Sfx.trigger("ui_click")
	var g: Dictionary = shown.rows[i]
	var targets: Array = g.targets
	if targets.is_empty():
		message.emit(str(g.text))
		return
	var cam := get_viewport().get_camera_3d() as CameraRig
	if cam == null:
		return
	var from := cam.focus_px()
	if cam.player != null:
		from = cam.player.global_position
	var ordered := targets.duplicate()
	ordered.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(from) < b.distance_to(from))
	var n: int = _clicks.get(g.id, 0)
	_clicks[g.id] = n + 1
	cam.centre_on(ordered[n % ordered.size()])


## Hides alert type `id` (saved in settings).
func mute(id: String) -> void:
	if id not in GameSettings.muted_alerts:
		GameSettings.muted_alerts.append(id)
		GameSettings.save()
	message.emit("Muted: %s. Turn it back on in Settings." % Alerts.ALERTS[id].text_one)
	refresh()


## Shape name for an alert severity so warnings and info read without relying on colour (#383).
static func severity_shape(severity: String) -> String:
	return str(SEVERITY_SHAPES.get(severity, "circle"))


func _draw() -> void:
	var font := MenuTheme.font(1, 0.2)
	var rows: Array = shown.rows
	for i in rows.size():
		var g: Dictionary = rows[i]
		var r := _row_rect(i)
		var c := r.get_center()
		var ring: Color = COL_RING[g.severity]
		var outline := Color(ring, 0.9 if i == _hover else 0.6)
		var shape := severity_shape(str(g.severity))
		var glyph: String = g.glyph
		if shape == "triangle":
			var tri := PackedVector2Array([
				Vector2(c.x, r.position.y + 1.5),
				Vector2(r.end.x - 0.5, r.end.y - 2.0),
				Vector2(r.position.x + 0.5, r.end.y - 2.0),
			])
			draw_colored_polygon(tri, COL_FILL)
			var tri_edge := tri.duplicate()
			tri_edge.append(tri[0])
			draw_polyline(tri_edge, outline, 2.0, true)
			draw_string(font, Vector2(r.position.x, c.y + GLYPH_FONT * 0.35 + 4.5), glyph, HORIZONTAL_ALIGNMENT_CENTER, ICON, GLYPH_FONT - 2, ring)
		else:
			draw_circle(c, ICON * 0.5, COL_FILL)
			draw_arc(c, ICON * 0.5 - 1.0, 0.0, TAU, 40, outline, 2.0, true)
			draw_string(font, Vector2(r.position.x, c.y + GLYPH_FONT * 0.35), glyph, HORIZONTAL_ALIGNMENT_CENTER, ICON, GLYPH_FONT, ring)
		if g.count > 1:
			var badge := Vector2(r.end.x - 4.0, r.end.y - 4.0)
			draw_circle(badge, 8.0, ring)
			draw_string(font, badge + Vector2(-8.0, COUNT_FONT * 0.35), str(g.count), HORIZONTAL_ALIGNMENT_CENTER, 16.0, COUNT_FONT, Color(0.06, 0.07, 0.16))
	if shown.more > 0:
		var r := _row_rect(rows.size())
		MenuTheme.draw_gradient_box(self, r, ICON * 0.5, COL_FILL, COL_FILL)
		draw_string(font, Vector2(r.position.x, r.get_center().y + COUNT_FONT * 0.4), "+%d" % shown.more, HORIZONTAL_ALIGNMENT_CENTER, ICON, COUNT_FONT + 1, MenuTheme.TEXT)
	if _hover >= 0 and _hover < rows.size():
		var text: String = rows[_hover].text
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TIP_FONT).x + TIP_PAD * 2.0
		var tr := Rect2(Vector2(_row_rect(_hover).position.x, ICON + GAP), Vector2(w, 28.0))
		MenuTheme.draw_gradient_box(self, tr, tr.size.y * 0.5, COL_FILL, COL_FILL)
		draw_string(font, Vector2(tr.position.x + TIP_PAD, tr.position.y + 19.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TIP_FONT, MenuTheme.TEXT)
