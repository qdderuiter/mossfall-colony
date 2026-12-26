class_name BuildingPanel
extends GlassPanel
## The panel of the building or buddy bot a player uses (#838), at the left, right above the inventory bar. Every kind has
## it in the same order: name and state, a BuildingPage with its sections, then Remove (buildings only) at the left and
## Close at the right. A page's own action takes the corner, right of Close. It keeps the focus itself: the same one press
## works for mouse, keys and gamepad, and the bag slots under it take part.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "BuildingPanel", "when": "player", "order": 1650, "takes": "set_player", "gets": {"icons": "ModelIcons"},
	"gives": ["building_panels", "AlertStrip.panels"],
}
const WIDTH := 526.0
const MAX_SHARE := 0.5  # of the screen's width, for a large UI scale
const HEAD_ICON := 44.0
const NAME_FONT := 22
const STATE_FONT := 15
const NO_SLOT := -1
const BEHIND := 2.0  # px something must lie further on to count as that way
const OFF_AXIS := 40.0  # a target that is not straight ahead costs this much distance, and...
const OFF_AXIS_SHARE := 3.0  # ...this many times what it lies aside

var player: Player
var icons: ModelIcons  # set by the HUD
var page: BuildingPage  # null while closed
var focused: PanelButton
var focused_slot := NO_SLOT  # the bag slot that has the focus instead of a button
var close_button := PanelButton.new("Close")
var _screen: BuildingScreen
var _view := ""
var _bar: InventoryBar
var _extra: Control  # what the page has in the header
var _icon := MenuTheme.picture(HEAD_ICON)
var _name := BuildingPage.line(NAME_FONT)
var _state := BuildingPage.line(STATE_FONT)
var _frame := MenuTheme.stack(VBoxContainer.new(), UiSpace.MID)
var _head := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
var _scroll := ScrollContainer.new()
var _foot := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
var _foot_left := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
var _foot_right := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)


func _init() -> void:
	super()
	theme = MenuTheme.make()
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	var titles := MenuTheme.stack(VBoxContainer.new(), 0)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_child(_name)
	titles.add_child(_state)
	_head.add_child(_icon)
	_head.add_child(titles)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = MOUSE_FILTER_PASS
	_foot_left.size_flags_horizontal = SIZE_EXPAND_FILL
	_foot.add_child(_foot_left)
	_foot.add_child(close_button)
	_foot.add_child(_foot_right)
	for part: Control in [_head, _scroll, _foot]:
		_frame.add_child(part)
	add_child(_frame)
	close_button.chosen.connect(func() -> void: player.screen.close())
	_adopt(close_button)


func set_player(p: Player) -> void:
	player = p
	p.building_panel = self


## Follows the player's open screen: builds its page, or hides without one.
func sync() -> void:
	var screen := player.screen as BuildingScreen
	if screen != null and screen.is_gone():
		screen = null  # what it is about went; the screen closes on its next frame
	visible = screen != null
	if screen == null:
		_drop_page()
		_screen = null
		return
	if screen != _screen or screen.view != _view:
		_open(screen)
	page.refresh()
	_note_offer()
	# empty, it would still take its gap and hold Close off the corner
	_foot_right.visible = _foot_right.get_children().any(func(b: Control) -> bool: return b.visible)
	_icon.texture = icons.icon_for(screen.icon_id())
	_name.text = screen.title()
	_state.text = page.state_text()
	_state.add_theme_color_override("font_color", page.state_color())
	_keep_focus()


func _open(screen: BuildingScreen) -> void:
	var left_view: Variant = _view if screen == _screen else null
	_drop_page()
	_screen = screen
	_view = screen.view
	page = screen.make_page()
	page.icons = icons
	_scroll.add_child(page)
	_scroll.scroll_vertical = 0
	_extra = page.header_extra()
	if _extra != null:
		_head.add_child(_extra)
	for button in page.footer():
		_foot_left.add_child(button)
	for button in page.footer_right():
		_foot_right.add_child(button)
	page.refresh()
	for button in _buttons():
		_adopt(button)
	var first := page.first_focus(left_view)
	focus_on(first if first != null else close_button)


## Remembers what the Upgrade button now stands for. When that changes, by either player, the focus leaves the button,
## so that one more use press doesn't buy what nobody chose.
func _note_offer() -> void:
	var offered := _screen.building.next_upgrade() if _screen.building != null else ""
	if offered == _screen.offered:
		return
	_screen.offered = offered
	if page.upgrade != null and focused == page.upgrade.button:
		var next := page.focus_after(focused)
		focus_on(next if next != null else close_button)


func _drop_page() -> void:
	if page == null:
		return
	focused = null
	focused_slot = NO_SLOT
	for old: Node in [page, _extra] + _foot_left.get_children() + _foot_right.get_children():
		if old != null:
			old.get_parent().remove_child(old)
			old.queue_free()
	page = null
	_extra = null


func _adopt(button: PanelButton) -> void:
	if button.has_meta(&"adopted"):
		return
	button.set_meta(&"adopted", true)
	button.refused.connect(func(why: String) -> void: player.message.emit(why))
	button.pointed_at.connect(focus_on.bind(button))


## Shows the panel as things are now, sized to its page with its bottom edge at `bottom`; it scrolls when it would reach above `top`.
func fit(bar: InventoryBar, top: float, bottom: float, view_width: float) -> void:
	_bar = bar
	sync()
	if page == null:
		return
	var wanted := page.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = 0.0
	var rest := get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(bottom - top - rest, 0.0, wanted)
	size = Vector2(minf(WIDTH, view_width * MAX_SHARE), rest + _scroll.custom_minimum_size.y)
	position = Vector2(bar.position.x, bottom - size.y)


## Every button that shows, in reading order.
func _buttons() -> Array[PanelButton]:
	var out: Array[PanelButton] = []
	for part: Node in [_head, _scroll, _foot]:
		for node in part.find_children("*", "PanelButton", true, false):
			if (node as PanelButton).is_visible_in_tree():
				out.append(node)
	return out


func focus_on(to: PanelButton) -> void:
	_set_focus(to, NO_SLOT)


func _set_focus(to: PanelButton, slot: int) -> void:
	if is_instance_valid(focused):
		focused.is_focused = false
	focused = to
	focused_slot = slot
	if to != null:
		to.is_focused = true
		if _scroll.is_ancestor_of(to):
			_reveal.call_deferred(to)  # its place is known once the page is laid out


func _reveal(to: PanelButton) -> void:
	if not is_instance_valid(to) or to != focused or not to.is_inside_tree():
		return
	if to == page.top_control():
		_scroll.scroll_vertical = 0  # not by its place, which is far off until the page's wrapped texts have settled
	else:
		_scroll.ensure_control_visible(to)


## Something always has the focus while the panel is open, also when what had it goes.
func _keep_focus() -> void:
	for b in _buttons():
		_adopt(b)  # a page may add some while it is open
	if focused_slot != NO_SLOT:
		if focused_slot >= player.inventory.slots.size():
			focus_on(close_button)
	elif not is_instance_valid(focused) or not focused.is_visible_in_tree():
		var next := page.focus_after(focused) if is_instance_valid(focused) else null
		focus_on(next if next != null else close_button)


## Presses what has the focus.
func press_focused() -> void:
	sync()
	if focused_slot != NO_SLOT:
		_screen.use_stack(focused_slot)
	elif focused != null:
		focused.activate()


## Moves the focus to the nearest button or bag slot towards `step`, or keeps it when there is none that way.
func move_focus(step: Vector2i) -> void:
	sync()
	var places := _places()
	var own_key: Variant = focused if focused_slot == NO_SLOT else focused_slot
	var from: Rect2 = places[own_key]
	var best: Variant = null
	var best_cost := INF
	for key: Variant in places:
		var to: Rect2 = places[key]
		var ahead := (to.get_center() - from.get_center()).dot(Vector2(step))
		if is_same(key, own_key) or ahead <= BEHIND:
			continue
		var overlap := minf(to.end.y, from.end.y) - maxf(to.position.y, from.position.y) if step.x != 0 \
			else minf(to.end.x, from.end.x) - maxf(to.position.x, from.position.x)
		var cost := ahead + (0.0 if overlap > 0.0 else OFF_AXIS - overlap * OFF_AXIS_SHARE)
		if cost < best_cost:
			best_cost = cost
			best = key
	if best is int:
		_set_focus(null, best)
	elif best != null:
		focus_on(best)


## Where every button and bag slot stands, as if the panel were tall enough to show its whole page.
func _places() -> Dictionary:
	var scrolled := Vector2(0, _scroll.scroll_vertical)
	var hidden := Vector2(0, maxf(0.0, page.size.y - _scroll.size.y))
	var out := {}
	for b in _buttons():
		var r := b.get_global_rect()
		if not _head.is_ancestor_of(b):  # the header stays where it is
			r.position += scrolled if _scroll.is_ancestor_of(b) else hidden
		out[b] = r
	if _bar != null:
		for i in player.inventory.slots.size():
			var r := _bar.slot_rect(i)
			r.position += _bar.get_global_rect().position + hidden
			out[i] = r
	return out
