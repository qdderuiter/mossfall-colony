class_name SettlerCard
extends GlassPanel
## The settler card: a small stopgap portrait (head and shoulders in the settler's two colours), the name,
## both traits with their text, the current activity and the liked item. A resident's card adds needs and
## mood bars with every active mood thought (see Mood), updated while open. A new arrival's card instead has
## Accept (gives it a bed) and Ask to wait. Opens from the HUD when a settler is used or clicked and
## closes with Esc. Reuses GlassPanel and the menu theme.

signal accepted
signal waited
signal settler_renamed(new_name: String)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "SettlerCard", "when": "start", "order": 800, "anchor": Control.PRESET_CENTER_LEFT, "at": Vector2(MARGIN, TOP),
	"sends": {"accepted": "_on_card_accepted", "waited": "_on_card_waited"}, "closes_on": "p1_cancel", "closes_in_menus": false,
	"yields_to_players": true,
}
const MARGIN := float(UiSpace.M)  # from the left edge
const TOP := -352.0  # from the vertical centre; high, so a long thought list clears the inventory bar
const WIDTH := 360.0
const PORTRAIT := Vector2(96, 96)
const SKIN := Color(0.93, 0.78, 0.64)  # stopgap face until the real portrait art (#177) lands
const NAME_SIZE := 26
const TEXT_SIZE := 16
const THOUGHT_SIZE := 14
const GAP := UiSpace.S
const HEAD_RADIUS := 0.26  # of the portrait width
const BODY_RADIUS := 0.4
const BUTTON_SIZE := Vector2(0, 40)
const BUTTON_ALPHA := 0.22
const BUTTON_RADIUS := UiSpace.RADIUS_CONTROL
const BAR_NAME_WIDTH := 90.0
const BAR_HEIGHT := 12.0

var settler: Settler
var need_bars := {}  # bar name -> NeedBar, only on a resident's card
var reason_labels: Array[Label] = []
var name_input: LineEdit
var _editing_name := false
var _shown_wish := ""
var _shown_name := ""
var _reason_box: HFlowContainer
var _box: VBoxContainer


func _init() -> void:
	theme = MenuTheme.make()
	custom_minimum_size = Vector2(WIDTH, 0)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", UiSpace.M)
	add_child(_box)


## Shows the card for `s` (or refreshes it).
func open(s: Settler) -> void:
	settler = s
	_rebuild()
	visible = true


func close() -> void:
	_stop_editing_name()
	visible = false
	settler = null


func begin_rename() -> void:
	if settler == null:
		return
	_editing_name = true
	_rebuild()
	if is_instance_valid(name_input):
		name_input.grab_focus.call_deferred()
		name_input.select_all.call_deferred()


func confirm_rename(raw: String) -> String:
	if settler == null:
		return ""
	var cleaned := Characters.sanitize_name(raw, settler.settler_name)
	var requests := settler.world.requests if settler.world != null else null
	if requests != null:
		requests.ask(Requests.Act.RENAME_SETTLER, [requests.settler_id(settler), cleaned])
	else:
		settler.settler_name = cleaned
	_stop_editing_name()
	_rebuild()
	settler_renamed.emit(cleaned)
	return cleaned


func cancel_rename() -> void:
	_stop_editing_name()
	_rebuild()


func _stop_editing_name() -> void:
	if _editing_name:
		_editing_name = false
		GameSession.typing = false
	name_input = null


func _unhandled_input(event: InputEvent) -> void:
	if _editing_name and event.is_action_pressed("p1_cancel"):
		cancel_rename()
		get_viewport().set_input_as_handled()


## One need as a bar, red when empty through to green when full.
class NeedBar extends Control:
	const RED_HUE := 0.0
	const GREEN_HUE := 0.33
	const MIN_FILL := 0.04  # an empty need still shows a red stub

	var value := 1.0:
		set(v):
			if v != value:
				value = v
				queue_redraw()

	func colour() -> Color:
		return Color.from_hsv(lerpf(RED_HUE, GREEN_HUE, value), 0.75, 0.9)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * maxf(value, MIN_FILL), size.y)), colour())


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(settler):  # it was removed while the card was open
		close()
		return
	if not _editing_name and (settler.wish != _shown_wish or settler.settler_name != _shown_name):
		_rebuild()
	_refresh_needs()


## The lines the card shows, for the tests: name, traits (name and text), activity and like.
func lines() -> PackedStringArray:
	var out: PackedStringArray = []
	if settler == null:
		return out
	out.append(settler.settler_name)
	for t in settler.traits:
		out.append("%s: %s" % [SettlerTraits.TRAITS[t].name, SettlerTraits.TRAITS[t].text])
	out.append("Now: " + settler.activity_text())
	if _home_text() != "":
		out.append(_home_text())
	out.append("Likes: " + SettlerTraits.LIKES.get(settler.like, settler.like))
	return out


## "Wish: A bench by the door" and the reward on the next line, "" when the settler has no wish up.
func _wish_text() -> String:
	if settler.wish == "":
		return ""
	var row := Wishes.row(settler.wish)
	return "Wish: %s\n%s" % [row.text, Wishes.reward_text(row)]


## "Home: Lodge", "" for a visitor who has no bed yet.
func _home_text() -> String:
	return "Home: " + str(Buildings.def(settler.home.id).tier) if is_instance_valid(settler.home) else ""


func _rebuild() -> void:
	_shown_wish = settler.wish
	_shown_name = settler.settler_name
	need_bars.clear()
	reason_labels.clear()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiSpace.M)
	var portrait := Control.new()
	portrait.custom_minimum_size = PORTRAIT
	portrait.clip_contents = true  # the shoulders are cut off by the frame
	portrait.draw.connect(draw_portrait.bind(portrait, settler))
	head.add_child(portrait)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _editing_name:
		name_input = LineEdit.new()
		name_input.name = "SettlerNameInput"
		name_input.max_length = Characters.MAX_NAME_LEN
		name_input.text = settler.settler_name
		name_input.custom_minimum_size = Vector2(150, 32)
		name_input.add_theme_font_size_override("font_size", 18)
		name_input.add_theme_color_override("font_color", MenuTheme.TEXT)
		var edit_box := StyleBoxFlat.new()
		edit_box.bg_color = Color(0.06, 0.09, 0.14, 0.92)
		edit_box.border_color = MenuTheme.SUN
		edit_box.set_border_width_all(1)
		edit_box.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
		edit_box.content_margin_left = UiSpace.S
		edit_box.content_margin_right = UiSpace.S
		name_input.add_theme_stylebox_override("normal", edit_box)
		name_input.add_theme_stylebox_override("focus", edit_box)
		name_input.text_submitted.connect(func(t: String) -> void: confirm_rename(t))
		name_input.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
				cancel_rename()
				accept_event())
		name_input.focus_entered.connect(func() -> void: GameSession.typing = true)
		name_input.focus_exited.connect(func() -> void: GameSession.typing = false)
		title.add_child(name_input)
		GameSession.typing = true
	else:
		name_input = null
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", UiSpace.S)
		name_row.add_child(MenuTheme.label(settler.settler_name, NAME_SIZE, MenuTheme.SUN, 3, 0.4))
		var rename_btn := Button.new()
		rename_btn.name = "RenameButton"
		rename_btn.text = "✎"
		rename_btn.tooltip_text = "Rename settler"
		rename_btn.flat = true
		rename_btn.custom_minimum_size = Vector2(26, 26)
		rename_btn.add_theme_font_size_override("font_size", 16)
		rename_btn.add_theme_color_override("font_color", MenuTheme.DIM)
		rename_btn.add_theme_color_override("font_hover_color", MenuTheme.SUN)
		rename_btn.pressed.connect(begin_rename)
		name_row.add_child(rename_btn)
		title.add_child(name_row)
	title.add_child(MenuTheme.label("Likes: " + SettlerTraits.LIKES.get(settler.like, settler.like), TEXT_SIZE, MenuTheme.DIM, 1))
	head.add_child(title)
	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "×"
	close_btn.flat = true
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.add_theme_color_override("font_color", MenuTheme.DIM)
	close_btn.add_theme_color_override("font_hover_color", MenuTheme.TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	_box.add_child(head)
	for t in settler.traits:
		var d: Dictionary = SettlerTraits.TRAITS[t]
		_box.add_child(MenuTheme.label(d.name, TEXT_SIZE + 2, MenuTheme.TEAL, 2))
		var text := MenuTheme.label(d.text, TEXT_SIZE, MenuTheme.TEXT, 1)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(WIDTH - UiSpace.L * 2, 0)
		_box.add_child(text)
	_box.add_child(MenuTheme.label("Now: " + settler.activity_text(), TEXT_SIZE, MenuTheme.GOLD, 1))
	if _wish_text() != "":
		_box.add_child(MenuTheme.label(_wish_text(), TEXT_SIZE, MenuTheme.TEAL, 1))
	if _home_text() != "":
		_box.add_child(MenuTheme.label(_home_text(), TEXT_SIZE, MenuTheme.DIM, 1))
	if not settler.visitor:
		_add_needs()
	if settler.visitor:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", GAP)
		row.add_child(_button("Accept", MenuTheme.TEAL, accepted.emit))
		row.add_child(_button("Ask to wait", MenuTheme.GOLD, waited.emit))
		_box.add_child(row)
	reset_size()  # shrink again after a taller card


func _add_needs() -> void:
	for bar_name: String in Mood.bars(settler):
		var row := HBoxContainer.new()
		var caption := MenuTheme.label(bar_name, TEXT_SIZE, MenuTheme.TEXT, 1)
		caption.custom_minimum_size = Vector2(BAR_NAME_WIDTH, 0)
		row.add_child(caption)
		var bar := NeedBar.new()
		bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		need_bars[bar_name] = bar
		_box.add_child(row)
	_reason_box = HFlowContainer.new()  # side by side, so a long list does not stretch the card
	_reason_box.add_theme_constant_override("h_separation", UiSpace.M)
	_reason_box.custom_minimum_size = Vector2(WIDTH - UiSpace.L * 2, 0)
	_box.add_child(_reason_box)
	_refresh_needs()


func _refresh_needs() -> void:
	if need_bars.is_empty():
		return
	var values := Mood.bars(settler)
	for bar_name: String in need_bars:
		need_bars[bar_name].value = values[bar_name]
	var reasons := Mood.reasons(settler)
	while reason_labels.size() < reasons.size():
		var reason := MenuTheme.label("", THOUGHT_SIZE, MenuTheme.DIM, 1)
		reason_labels.append(reason)
		_reason_box.add_child(reason)
	while reason_labels.size() > reasons.size():
		var gone: Label = reason_labels.pop_back()
		_reason_box.remove_child(gone)
		gone.queue_free()
		reset_size()
	for i in reasons.size():
		reason_labels[i].text = "%+d  %s" % [reasons[i].value, reasons[i].text]


func _button(text: String, tint: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = BUTTON_SIZE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", TEXT_SIZE + 2)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(tint, BUTTON_ALPHA * (2.0 if state == "hover" else 1.0))
		box.border_color = tint
		box.set_border_width_all(1)
		box.set_corner_radius_all(BUTTON_RADIUS)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	return b


## Head and shoulders: suit-coloured bust, a face and an accent collar.
static func draw_portrait(c: Control, s: Settler) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	MenuTheme.draw_gradient_box(c, r, UiSpace.RADIUS_CONTROL, Color(0.16, 0.3, 0.38), Color(0.08, 0.14, 0.2))
	var w := c.size.x
	var centre := Vector2(w * 0.5, c.size.y * 0.5)
	c.draw_circle(centre + Vector2(0, w * 0.62), w * BODY_RADIUS * 1.3, s.suit_color)
	c.draw_circle(centre + Vector2(0, w * 0.3), w * 0.07, s.accent_color)
	c.draw_circle(centre - Vector2(0, w * 0.05), w * HEAD_RADIUS, SKIN)
	c.draw_arc(centre - Vector2(0, w * 0.05), w * HEAD_RADIUS, PI * 1.1, PI * 1.9, 16, s.accent_color, maxf(2.0, w * 0.05))
