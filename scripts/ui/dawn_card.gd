class_name DawnCard
extends CanvasLayer
## The morning summary after a slept night, over the pause blur. The game keeps running behind it; any key,
## button or click closes it.

## The card went up or came down.
signal toggled(open: bool)

const CARD_LAYER := 55  # above the HUD, under the pause menu
const WIDTH := 460.0
const TITLE_SIZE := 30
const TEXT_SIZE := 17
const GAP := UiSpace.M
const MAX_ITEMS := 8  # most item rows before the rest is summed up in one line

var _root: Control
var _box: VBoxContainer
var _lines: PackedStringArray = []


func _ready() -> void:
	layer = CARD_LAYER
	_root = Control.new()
	_root.theme = MenuTheme.make()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_gui_input)
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.material = ShaderMaterial.new()
	(shade.material as ShaderMaterial).shader = PauseMenu.BLUR_SHADER
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var panel := GlassPanel.new()
	panel.custom_minimum_size.x = WIDTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", GAP)
	panel.add_child(_box)


func is_open() -> bool:
	return _root.visible


## Shows the summary of NightSleep.dawn.
func open(summary: Dictionary) -> void:
	_lines = text_of(summary)
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(MenuTheme.label("Good morning", TITLE_SIZE, MenuTheme.SUN, 3, 0.4))
	for line in _lines:
		var label := MenuTheme.label(line, TEXT_SIZE, MenuTheme.TEXT, 1)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(label)
	_box.add_child(MenuTheme.label("Press any key", TEXT_SIZE, MenuTheme.DIM, 1))
	_root.visible = true
	toggled.emit(true)


func close() -> void:
	_root.visible = false
	toggled.emit(false)


## The lines the card shows, for the tests.
func lines() -> PackedStringArray:
	return _lines


static func text_of(summary: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = ["Made while you slept:"]
	var items: Dictionary = summary.items
	var ids := items.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(items[a]) > int(items[b]))
	for id: String in ids.slice(0, MAX_ITEMS):
		out.append("  %s x%d" % [Items.item_name(id), int(items[id])])
	if ids.size() > MAX_ITEMS:
		out.append("  and %d more kinds" % (ids.size() - MAX_ITEMS))
	if ids.is_empty():
		out.append("  nothing this time")
	out.append("Lowest power: %d%%" % roundi(float(summary.lowest_power) * 100.0))
	out.append("Arrivals: %s" % _joined(summary.arrivals, "none"))
	out.append("Overnight: %s" % _joined(summary.events, "a quiet night"))
	out.append("Weather today: %s" % _joined(summary.weather, "clear"))
	return out


static func _joined(texts: Array, when_empty: String) -> String:
	return ", ".join(PackedStringArray(texts)) if not texts.is_empty() else when_empty


func _input_closes(event: InputEvent) -> bool:
	return is_open() and event.is_pressed() and not event.is_echo() \
		and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton)


func _unhandled_input(event: InputEvent) -> void:
	if _input_closes(event):
		close()
		get_viewport().set_input_as_handled()


## The card covers the screen, so a click arrives here and not at `_unhandled_input`.
func _on_gui_input(event: InputEvent) -> void:
	if _input_closes(event):
		close()
		_root.accept_event()
