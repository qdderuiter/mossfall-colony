class_name CatchCard
extends GlassPanel
## The card shown for a landed fish: a drawn icon in the species' colour (stopgap until the fish models,
## #305), the name, the length and, for the first of its species, "New!"
## or, when it only bites at certain times, "Rare catch!" and when that is. Closes by itself or on a key press.

const SECONDS := 5.0  # how long the card stays without a key press
const WIDTH := 300.0
const ICON := Vector2(96, 64)
const NAME_SIZE := 24
const TEXT_SIZE := 16
const BADGE_SIZE := 22
const GAP := UiSpace.S

var item := ""
var cm := 0
var first := false
var _left := 0.0  # seconds until it closes
var _box: VBoxContainer


func _init() -> void:
	theme = MenuTheme.make()
	custom_minimum_size = Vector2(WIDTH, 0)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", GAP)
	add_child(_box)


func open(fish: String, length_cm: int, is_first: bool) -> void:
	item = fish
	cm = length_cm
	first = is_first
	_left = SECONDS
	_rebuild()
	visible = true


func close() -> void:
	visible = false


## The lines the card shows, for the tests.
func lines() -> PackedStringArray:
	var out: PackedStringArray = [_badge()] if first else []
	out.append(Items.item_name(item))
	out.append("%d cm" % cm)
	if first and Fishing.is_choosy(item):
		out.append(_when())
	return out


func _badge() -> String:
	return "Rare catch!" if Fishing.is_choosy(item) else "New!"


func _when() -> String:
	return "Only bites " + Fishing.window_text(item)


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventJoypadButton:
		close()
		if event.is_action_pressed("p1_cancel"):  # Esc only dismisses the card, it does not open the pause menu too
			get_viewport().set_input_as_handled()


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	if first:
		_box.add_child(_centred(MenuTheme.label(_badge(), BADGE_SIZE, MenuTheme.TEAL, 3, 0.4)))
	var icon := Control.new()
	icon.custom_minimum_size = ICON
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.draw.connect(draw_fish.bind(icon, Items.item_color(item)))
	_box.add_child(icon)
	_box.add_child(_centred(MenuTheme.label(Items.item_name(item), NAME_SIZE, MenuTheme.SUN, 3, 0.4)))
	_box.add_child(_centred(MenuTheme.label("%d cm" % cm, TEXT_SIZE, MenuTheme.TEXT, 1)))
	if first and Fishing.is_choosy(item):
		var when := _centred(MenuTheme.label(_when(), TEXT_SIZE, MenuTheme.TEAL, 1))
		when.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(when)


func _centred(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## A side view facing right: an oval body, a forked tail and an eye.
static func draw_fish(c: Control, color: Color) -> void:
	var w := c.size.x
	var h := c.size.y
	var body := PackedVector2Array()
	for k in 24:
		var a := k * TAU / 24.0
		body.append(Vector2(w * 0.58 + cos(a) * w * 0.34, h * 0.5 + sin(a) * h * 0.32))
	var tail := PackedVector2Array([Vector2(w * 0.3, h * 0.5), Vector2(w * 0.04, h * 0.16),
		Vector2(w * 0.12, h * 0.5), Vector2(w * 0.04, h * 0.84)])
	c.draw_colored_polygon(tail, color.darkened(0.2))
	c.draw_colored_polygon(body, color)
	c.draw_circle(Vector2(w * 0.78, h * 0.42), h * 0.06, Color(0.05, 0.08, 0.1))
