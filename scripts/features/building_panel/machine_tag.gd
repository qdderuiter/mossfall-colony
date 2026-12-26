class_name MachineTag
extends VBoxContainer
## What stands over the machine or drill a player faces (#838): when the next item is done and what is ready, and what the use
## key does. A machine that cannot go on shows the item it is about with a warning sign instead of the clock.

const FONT := 20
const KEY_FONT := 14
const RIM := 6  # px of dark outline round the text
const ICON := 28.0
const CLOCK := 24.0
const SIGN_ICON := 60.0
const SIGN := 26.0

var building: Building  # what it stands over
var problem := Control.new()  # the item or the bolt with the warning sign
var clock := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
var time := outlined_text()
var goods := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
var action := outlined_text()
var _sign_icon := MenuTheme.picture(SIGN_ICON)
var _bolt := PanelGlyph.new(PanelGlyph.Shape.BOLT, SIGN_ICON, MenuTheme.TEXT, true)
var _warning := PanelGlyph.new(PanelGlyph.Shape.WARNING, SIGN, MenuTheme.SUN, true)
var _full := PanelGlyph.new(PanelGlyph.Shape.FULL, SIGN, StatusLamps.state_color(Building.State.OUTPUT_FULL), true)
var _row := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
var _action_row := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
var _key := ""
var _cap: PanelContainer
var _drawn_goods := {}


func _init() -> void:
	MenuTheme.stack(self, UiSpace.TIGHT)
	visible = false
	problem.custom_minimum_size = Vector2(SIGN_ICON, SIGN_ICON)
	problem.size_flags_horizontal = SIZE_SHRINK_CENTER
	problem.mouse_filter = MOUSE_FILTER_IGNORE
	for corner: PanelGlyph in [_warning, _full]:
		corner.position = Vector2(SIGN_ICON - SIGN, SIGN_ICON - SIGN)
	_full.visible = false
	for part: Control in [_sign_icon, _bolt, _warning, _full]:
		part.size = part.custom_minimum_size
		problem.add_child(part)
	clock.add_child(PanelGlyph.new(PanelGlyph.Shape.CLOCK, CLOCK, MenuTheme.TEAL, true))
	clock.add_child(time)
	_row.add_child(clock)
	_row.add_child(goods)
	_action_row.add_child(action)
	for row: BoxContainer in [_row, _action_row]:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
	for part: Control in [problem, _row, _action_row]:
		add_child(part)


## In the bottleneck view a full output has its crate in the corner of the sign instead of the triangle.
func mark_full(full: bool) -> void:
	_full.visible = full
	_warning.visible = not full


## `is_open`: its panel is open, which says the rest; only the sign stays.
func show_producer(b: Building, player: Player, icons: ModelIcons, is_open: bool) -> void:
	var drill := b as Drill
	var m := b as Machine
	var warning := drill.warning_sign() if drill != null else m.warning_sign()
	problem.visible = warning != ""
	_bolt.visible = warning == Building.BOLT_SIGN
	_sign_icon.visible = not _bolt.visible
	if problem.visible and _sign_icon.visible:
		_sign_icon.texture = icons.icon_for(warning)
	var seconds := drill.seconds_left() if drill != null else m.seconds_left()
	clock.visible = seconds > 0
	time.text = clock_text(seconds)
	goods.visible = true
	_show_goods(b, drill.item_id() if drill != null else StatusLamps.output_item(m.recipe), icons)
	_row.visible = not is_open and (clock.visible or not _drawn_goods.is_empty())
	_action_row.visible = not is_open
	action.text = "Take" if b.has_output() and not player.has_just_taken(b) else "Open"
	_show_key(ControlHints.fill("{use}"))


## A drone hub or a home: `warning`, its warning sign ("" for none), and what the use key does.
func show_sign(warning: String, icons: ModelIcons, is_open: bool) -> void:
	show_open(is_open)
	problem.visible = warning != ""
	_bolt.visible = warning == Building.BOLT_SIGN
	_sign_icon.visible = not _bolt.visible
	if problem.visible and _sign_icon.visible:
		_sign_icon.texture = icons.icon_for(warning)


## A burner: how long its fuel lasts, or coal with the warning sign, over the open action.
func show_burner(burner: BurnerGen, icons: ModelIcons, is_open: bool) -> void:
	show_sign(burner.warning_sign(), icons, is_open)
	var seconds := burner.seconds_left()
	clock.visible = seconds > 0
	time.text = clock_text(seconds)
	goods.visible = false
	_row.visible = clock.visible and not is_open


## A garden plot: harvest a ripe one, else open it; nothing while its panel is open.
func show_garden(plot: GardenPlot, player: Player, is_open: bool) -> void:
	show_open(is_open)
	if plot.is_ripe() and not player.has_just_taken(plot):
		action.text = "Harvest %s" % Crops.CROPS[plot.crop].name.to_lower()


## A crate or silo: only what the use key does, nothing while its panel is open.
func show_open(is_open: bool) -> void:
	problem.visible = false
	_row.visible = false
	_action_row.visible = not is_open
	action.text = "Open"
	_show_key(ControlHints.fill("{use}"))


## Every item that is ready with its count, or the product with 0 while the first is being made.
func _show_goods(b: Building, product: String, icons: ModelIcons) -> void:
	var counts := {}
	for stack in b.storage.stacks():
		if stack != null:
			counts[stack.id] = int(counts.get(stack.id, 0)) + int(stack.count)
	if counts.is_empty() and clock.visible:
		counts[product] = 0
	if counts == _drawn_goods:
		return
	_drawn_goods = counts
	for old in goods.get_children():
		goods.remove_child(old)
		old.queue_free()
	for item: String in counts:
		var pair := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
		var picture := MenuTheme.picture(ICON)
		picture.texture = icons.icon_for(item)
		var count := outlined_text()
		count.text = str(counts[item])
		pair.add_child(picture)
		pair.add_child(count)
		goods.add_child(pair)


func _show_key(key: String) -> void:
	if key == _key:
		return
	_key = key
	if _cap != null:
		_cap.queue_free()
	_cap = MenuTheme.key_cap(key, KEY_FONT)
	_cap.size_flags_vertical = SIZE_SHRINK_CENTER
	_action_row.add_child(_cap)
	_action_row.move_child(_cap, 0)


## Minutes and seconds, such as 3:33.
static func clock_text(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func outlined_text() -> Label:
	var out := MenuTheme.label("", FONT, MenuTheme.TEXT, 0, 0.6)
	out.add_theme_color_override("font_outline_color", StatusLamps.RIM_COLOR)
	out.add_theme_constant_override("outline_size", RIM)
	return out
