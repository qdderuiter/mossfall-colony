class_name GoalMarker
extends Control
## The marker that shows where the current goal happens (#989), from the goal's "place" in `Goals`: an amber diamond and
## a tag over the nearest such thing, at the screen edge with an arrow and the distance while that is out of view, and a
## teal tick over it once the goal is done. Each screen measures from its own colonist.

const HUD_PANEL := {
	"name": "GoalMarker", "when": "goals", "order": 50, "takes": "set_tracker",
	"gets": {"goal_overlay": "GoalOverlay", "event_dialog": "EventDialog", "work_panel": "WorkPanel",
		"name_dialog": "NameDialog", "settler_card": "SettlerCard", "status_block": "StatusBlock", "minimap": "Minimap",
		"hotbar": "Hotbar"},
}
enum State { HIDDEN, ON_SCREEN, OFF_SCREEN, DONE }

const SEARCH_SECONDS := 0.25  # between looks for the nearest place: a map holds thousands of deposits
const DEPOSIT_M := 1.5  # height (m) the diamond's tip hangs over a deposit
const MIN_HEIGHT_M := 1.9  # over a building that has no model
const GAP_M := 0.35  # clear space over a roof
const AIM_M := 1.0  # height (m) of the point that has to be in view
const DIAMOND := Vector2(20.0, 26.0)
const TICK_R := 14.0
const ARROW := Vector2(14.0, 22.0)  # length and width of the edge arrow
const TAG_FONT := 14
const TAG_PAD := Vector2(10.0, 4.0)
const NAME_GAP := float(UiSpace.S)  # between the tag's name and its number
const PART_GAP := float(UiSpace.TIGHT)  # between arrow, diamond and tag
const EDGE := float(UiSpace.M)  # kept from the screen edge and from HUD panels
const OUTLINE := Color(0.06, 0.07, 0.16)

var tracker: GoalTracker
var goal_overlay: GoalOverlay
var event_dialog: EventDialog
var work_panel: WorkPanel
var name_dialog: NameDialog
var settler_card: SettlerCard
var status_block: StatusBlock
var minimap: Minimap
var hotbar: QuickHotbar

var state := State.HIDDEN
var title := ""  # the place's name in the tag
var detail := ""  # "12 / 20" over the place, "62 m" away from it
var target := Vector2.INF  # logic position of the place, INF when there is none
var diamond := Vector2.ZERO  # screen centre of the diamond or tick
var tag := Rect2()  # screen rect of the tag; no area while there is none
var arrow := Vector2.ZERO  # screen centre of the edge arrow
var arrow_dir := Vector2.ZERO  # where it points

var _building: Building  # the place when it is a building, for its height
var _goal_id := ""
var _search_age := 0.0
var _done := {}  # the finished goal's {target, building} while its tick shows
var _done_left := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 1  # after the camera has moved


func set_tracker(t: GoalTracker) -> void:
	tracker = t
	t.goal_done.connect(_on_goal_done)


## Does the marker take any of `rect`? A status tag that would is left out.
func covers(rect: Rect2) -> bool:
	return state != State.HIDDEN and (tag.intersects(rect) or _symbol_rect().intersects(rect))


func _on_goal_done(g: Dictionary, _reward: Dictionary) -> void:
	var player := _player()
	if player == null or Goals.place_of(g).is_empty():
		return
	var found := {"target": target, "building": _building} if g.id == _goal_id and target != Vector2.INF else _find(g, player)
	if found.target != Vector2.INF:
		_done = found
		_done_left = GoalOverlay.TOAST_SECONDS


func _process(delta: float) -> void:
	var player := _player()
	var cam := get_viewport().get_camera_3d()
	var covered := player == null or cam == null or _menu_open(player)
	if not covered and _done_left > 0.0:  # like the notice on the goal line, the tick waits out a menu
		_done_left -= delta
	_search_age += delta
	state = State.HIDDEN
	tag = Rect2()
	if not covered and not goal_overlay.chapter_title_up():
		_update(player, cam)
	queue_redraw()


func _update(player: Player, cam: Camera3D) -> void:
	var goal := {}
	if _done_left > 0.0:
		target = _done.target
		_building = _done.building if is_instance_valid(_done.building) else null
		_goal_id = ""
	else:
		goal = tracker.next_goal()
		var id: String = goal.get("id", "")
		if id != _goal_id or _search_age >= SEARCH_SECONDS or _is_gone(player.world):
			_goal_id = id
			_search_age = 0.0
			var found := _find(goal, player)
			target = found.target
			_building = found.building
	if target == Vector2.INF:
		return
	var world := player.world
	var ground := world.terrain_view.height_at_px(target)
	var top := DEPOSIT_M
	if _building != null:
		top = maxf(StatusLamps.model_bounds(_building.id, _building.rot).end.y + GAP_M, MIN_HEIGHT_M)
		if _building is Machine or _building is Drill:  # clear of its lamp or warning sign
			top = maxf(top, StatusLamps.badge_row(_building.id, _building.rot).height + StatusLamps.LAMP_SIZE_M)
	var aim := cam.unproject_position(Space.to_3d(target, ground + AIM_M))
	var done := goal.is_empty()
	title = "" if done else _place_name(Goals.place_of(goal))
	if get_viewport_rect().has_point(aim):
		state = State.DONE if done else State.ON_SCREEN
		var count := Goals.count_of(goal) if not done else 1
		detail = "%d / %d" % [tracker.progress_of(goal), count] if count > 1 else ""
		_place_over(cam.unproject_position(Space.to_3d(target, ground + top)), player)
	elif not done:
		state = State.OFF_SCREEN
		detail = "%d m" % roundi(player.global_position.distance_to(target) * Space.PX_TO_M)
		_place_at_edge(aim)


## The diamond (or tick) with its bottom at `point` and the tag above it. A machine card there stays readable: the
## marker goes on top of it.
func _place_over(point: Vector2, player: Player) -> void:
	var height := TICK_R * 2.0 if state == State.DONE else DIAMOND.y
	var size := Vector2.ZERO if state == State.DONE else _tag_size()
	var view := get_viewport_rect().size
	var cards: Array[Rect2] = (get_parent().get("machine_tags") as MachineTags).rects()
	var half := maxf(size.x, DIAMOND.x) * 0.5
	for card in cards:
		if card.intersects(Rect2(point - Vector2(half, height + PART_GAP + size.y), Vector2(half * 2.0, height + PART_GAP + size.y))):
			point.y = card.position.y - PART_GAP
	point.x = clampf(point.x, EDGE + half, maxf(EDGE + half, view.x - EDGE - half))
	point.y = maxf(point.y, EDGE + height + (size.y + PART_GAP if size.y > 0.0 else 0.0))
	diamond = point - Vector2(0.0, height * 0.5)
	if state != State.DONE:
		tag = Rect2(Vector2(point.x - size.x * 0.5, point.y - height - PART_GAP - size.y), size)


## Arrow, diamond and tag in a row at the screen edge towards `aim`, arrow outermost, moved clear of the HUD's panels.
func _place_at_edge(aim: Vector2) -> void:
	var view := get_viewport_rect().size
	var tip := CoopOverlay.edge_point(view, aim)
	var size := _tag_size()
	var row := Vector2(ARROW.x + DIAMOND.x + size.x + PART_GAP * 2.0, maxf(DIAMOND.y, size.y))
	var leftward := aim.x < view.x * 0.5
	var at := Vector2(tip.x if leftward else tip.x - row.x, tip.y - row.y * 0.5)
	var box := _clear_of_hud(Rect2(at.clamp(Vector2.ONE * EDGE, view - row - Vector2.ONE * EDGE), row), view)
	var mid := box.position.y + row.y * 0.5
	var along := func(from_edge: float, width: float) -> float:
		return box.position.x + from_edge + width * 0.5 if leftward else box.end.x - from_edge - width * 0.5
	arrow = Vector2(along.call(0.0, ARROW.x), mid)
	diamond = Vector2(along.call(ARROW.x + PART_GAP, DIAMOND.x), mid)
	tag = Rect2(Vector2(along.call(ARROW.x + DIAMOND.x + PART_GAP * 2.0, size.x) - size.x * 0.5, mid - size.y * 0.5), size)
	arrow_dir = (aim - arrow).normalized()


## The goal line, status block, minimap and bottom bars as they stand this frame.
func hud_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [goal_overlay.line_rect()]
	var panels: Array[Control] = [status_block, minimap, hotbar]
	for bar: InventoryBar in get_parent().get("bars"):
		panels.append(bar)
	for panel in panels:
		if is_instance_valid(panel) and panel.visible:
			out.append(panel.get_rect())
	return out.filter(func(r: Rect2) -> bool: return r.has_area())


## `box` moved up or down, away from the edge each panel it meets hangs on.
func _clear_of_hud(box: Rect2, view: Vector2) -> Rect2:
	var panels := hud_rects()
	for attempt in panels.size():  # one move can reach the next panel up, as the minimap's does the status block
		for panel in panels:
			if box.intersects(panel.grow(PART_GAP)):
				var below := panel.get_center().y < view.y * 0.5
				box.position.y = panel.end.y + PART_GAP if below else panel.position.y - PART_GAP - box.size.y
	return box


func _player() -> Player:
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.owns_screen:
			return p
	return null


## Photo mode and the pause menu set `menu_open`; the rest are the map and the panels over the game.
func _menu_open(player: Player) -> bool:
	if GameSession.menu_open or GameSession.map_open or not goal_overlay.visible or goal_overlay.is_covered():
		return true
	if player.screen != null or player.build_state == Player.BuildState.MENU or event_dialog.is_open:
		return true
	return settler_card.visible or work_panel.visible or name_dialog.visible


func _is_gone(world: World) -> bool:
	if target == Vector2.INF:
		return false
	if _building != null:
		return not is_instance_valid(_building) or _building.is_queued_for_deletion()
	return world.deposit_at(world.cell_of(target)).is_empty()


## {target, building}: the place of goal `g` nearest to `player`, with INF as target when it has none.
func _find(g: Dictionary, player: Player) -> Dictionary:
	var out := {"target": Vector2.INF, "building": null}
	var place := Goals.place_of(g)
	if place.is_empty():
		return out
	var world := player.world
	var from := player.global_position
	var best := INF
	if place.has("deposit"):
		for cell: Vector2i in world.gen.deposits:
			var at := world.center_of(cell)
			var far := from.distance_squared_to(at)
			if far < best and Items.DEPOSITS[world.gen.deposits[cell].type].item == place.deposit:
				best = far
				out.target = at
		return out
	var machine: String = Recipes.RECIPES[place.maker].machine if place.has("maker") else ""
	for b: Building in world.buildings.values():
		var far := from.distance_squared_to(b.global_position)
		if far < best and (Buildings.machine_of(b.id) == machine if place.has("maker") else Buildings.counts_as(b.id, place.building)):
			best = far
			out.target = b.global_position
			out.building = b
	return out


## "Rock", "Drone hub", or the machine's own name for a maker.
func _place_name(place: Dictionary) -> String:
	if place.has("deposit"):
		var cell := tracker.world.cell_of(target)
		return Items.deposit_name(tracker.world.deposit_at(cell).get("type", ""))
	return Buildings.def(place.building if place.has("building") else _building.id).name


func _tag_size() -> Vector2:
	var font := MenuTheme.font(1, 0.2)
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT).x
	if detail != "":
		width += NAME_GAP + font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT).x
	return (Vector2(width, font.get_height(TAG_FONT)) + TAG_PAD * 2.0).ceil()


func _symbol_rect() -> Rect2:
	var size := Vector2.ONE * TICK_R * 2.0 if state == State.DONE else DIAMOND
	return Rect2(diamond - size * 0.5, size)


func _draw() -> void:
	if state == State.HIDDEN:
		return
	if state == State.DONE:
		draw_circle(diamond, TICK_R, OUTLINE)
		draw_arc(diamond, TICK_R, 0.0, TAU, 32, MenuTheme.TEAL, 2.5, true)
		draw_polyline(PackedVector2Array([diamond + Vector2(-7, 0), diamond + Vector2(-2, 5), diamond + Vector2(7, -5)]), MenuTheme.TEAL, 3.0, true)
		return
	var half := DIAMOND * 0.5
	_draw_outlined(PackedVector2Array([diamond - Vector2(0, half.y), diamond + Vector2(half.x, 0),
		diamond + Vector2(0, half.y), diamond - Vector2(half.x, 0)]))
	if state == State.OFF_SCREEN:
		var side := arrow_dir.orthogonal() * ARROW.y * 0.5
		var back := arrow - arrow_dir * ARROW.x * 0.5
		_draw_outlined(PackedVector2Array([arrow + arrow_dir * ARROW.x * 0.5, back + side, back - side]))
	var box := StyleBoxFlat.new()
	box.bg_color = MenuTheme.HUD_CARD
	box.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	draw_style_box(box, tag)
	var font := MenuTheme.font(1, 0.2)
	var at := tag.position + Vector2(TAG_PAD.x, TAG_PAD.y + font.get_ascent(TAG_FONT))
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT, MenuTheme.SUN)
	if detail != "":
		at.x += font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT).x + NAME_GAP
		draw_string(font, at, detail, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT, MenuTheme.TEXT)


func _draw_outlined(points: PackedVector2Array) -> void:
	draw_colored_polygon(points, MenuTheme.SUN)
	points.append(points[0])
	draw_polyline(points, OUTLINE, 2.5, true)
