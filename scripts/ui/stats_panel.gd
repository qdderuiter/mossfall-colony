class_name StatsPanel
extends GlassPanel
## The statistics panel, opened with G (closed with G or Esc): tabs Items (made and used per
## minute with a small graph per item, click one for a larger chart), Power (supply, demand and
## battery curves of the whole grid) and Colony (settlers over time). It never pauses the game or
## blocks building; the HUD owns the open flag and feeds it a `Stats`.

const HUD_PANEL := {
	"name": "StatsPanel", "when": "stats", "order": 2300, "takes": "set_stats", "toggle": "toggle_stats",
	"gives": ["GoalOverlay.stats_panel"],
	"closes_on": "p1_cancel", "cancel_order": 400, "closes_in_menus": false,  # last: the recipe book (500) closes before it
}
const WIDTH := 560.0
const MARGIN := float(UiSpace.M)  # distance from the screen edge
const TOP := 140.0
const PAD := UiSpace.L
const TITLE_SIZE := 22
const TAB_SIZE := 16
const ROW_SIZE := 16
const HINT_SIZE := 13
const ROW_GAP := UiSpace.S
const MAX_ROWS := 8  # items listed; the rest are summed up in a line
const SWATCH := 14.0
const NAME_W := 130.0
const RATE_W := 170.0
const SPARK_SIZE := Vector2(150.0, 28.0)
const CHART_SIZE := Vector2(WIDTH - PAD * 2.0, 130.0)
const GRAPH_LINE := 2.0
const GRAPH_GRID := Color(1, 1, 1, 0.08)
const TABS: Array[String] = ["Items", "Power", "Colony"]

var stats: Stats
var tab := 0
var selected := ""  # item shown in the large chart
var _box := VBoxContainer.new()
var _dirty := true


func _ready() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	var margins := StyleBoxEmpty.new()
	margins.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", margins)
	_box.add_theme_constant_override("separation", ROW_GAP)
	add_child(_box)


func set_stats(s: Stats) -> void:
	stats = s
	s.sampled.connect(func() -> void: _dirty = true)


func is_open() -> bool:
	return visible


func toggle() -> void:
	visible = not visible
	_dirty = true
	if visible and stats != null:
		stats.wanted.emit()


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	if not visible or stats == null:
		return
	if _dirty:
		_dirty = false
		_rebuild()
	size = Vector2(WIDTH, 0.0)  # shrink to the content
	position = Vector2(MARGIN, TOP)
	super._process(delta)


func set_tab(i: int) -> void:
	tab = clampi(i, 0, TABS.size() - 1)
	_dirty = true


func select_item(item: String) -> void:
	selected = "" if selected == item else item
	_dirty = true


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(MenuTheme.title_row("Colony stats", TITLE_SIZE))
	_box.add_child(_tab_row())
	match tab:
		0:
			_build_items()
		1:
			_build_power()
		_:
			_build_colony()
	_box.add_child(_text(InputSetup.with_keys("{toggle_stats} or {cancel} to close. One sample per game hour, the last %d hours." % Stats.HOURS_KEPT), HINT_SIZE, MenuTheme.DIM))


func _tab_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", TAB_SIZE)
		var col := MenuTheme.SUN if i == tab else MenuTheme.DIM
		for state in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(state, col)
		b.pressed.connect(set_tab.bind(i))
		row.add_child(b)
	return row


func _text(text: String, font_size: int, color: Color) -> Label:
	var l := MenuTheme.label(text, font_size, color, 1)
	l.custom_minimum_size.x = WIDTH - PAD * 2.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# --- Items --------------------------------------------------------------------

func _build_items() -> void:
	var list := stats.items_sorted()
	if list.is_empty():
		_box.add_child(_text("Nothing made yet. Drills and machines report here once an hour has passed.", ROW_SIZE, MenuTheme.TEXT))
		return
	for item in list.slice(0, MAX_ROWS):
		_box.add_child(_item_row(item))
	if list.size() > MAX_ROWS:
		_box.add_child(_text("and %d more" % (list.size() - MAX_ROWS), HINT_SIZE, MenuTheme.DIM))
	if selected != "" and (stats.made.has(selected) or stats.used.has(selected)):
		var big := _Graph.new()
		big.custom_minimum_size = CHART_SIZE
		big.lines = [_line(stats.series_of(stats.made, selected), MenuTheme.TEAL), _line(stats.series_of(stats.used, selected), MenuTheme.CORAL)]
		big.axes = true
		_box.add_child(_text("%s per game hour: made (teal), used (coral)" % Items.item_name(selected), HINT_SIZE, MenuTheme.DIM))
		_box.add_child(big)


func _item_row(item: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			select_item(item))
	var swatch := Control.new()
	swatch.custom_minimum_size = Vector2(SWATCH, SWATCH)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.draw.connect(func() -> void: swatch.draw_circle(Vector2.ONE * SWATCH * 0.5, SWATCH * 0.5, Items.item_color(item)))
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)
	var name_label := MenuTheme.label(Items.item_name(item), ROW_SIZE, MenuTheme.SUN if item == selected else MenuTheme.TEXT, 1)
	name_label.custom_minimum_size.x = NAME_W
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)
	var rate := MenuTheme.label(rate_text(stats.made_per_min(item), stats.used_per_min(item)), ROW_SIZE, MenuTheme.DIM, 1)
	rate.custom_minimum_size.x = RATE_W
	rate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rate)
	var spark := _Graph.new()
	spark.custom_minimum_size = SPARK_SIZE
	spark.lines = [_line(stats.series_of(stats.made, item), MenuTheme.TEAL), _line(stats.series_of(stats.used, item), MenuTheme.CORAL)]
	spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spark)
	return row


## "+20.0  -20.0 /min": made and used per game minute.
static func rate_text(made: float, used: float) -> String:
	return "+%.1f   -%.1f  /min" % [made, used]


# --- Power --------------------------------------------------------------------

func _build_power() -> void:
	var p: Dictionary = stats.power
	var now := stats.samples - 1
	if now < 0:
		_box.add_child(_text("No samples yet. The first one arrives after a game hour.", ROW_SIZE, MenuTheme.TEXT))
		return
	_box.add_child(_text("Whole grid, power units. Supply (amber), demand (coral).", HINT_SIZE, MenuTheme.DIM))
	var graph := _Graph.new()
	graph.custom_minimum_size = CHART_SIZE
	graph.axes = true
	graph.lines = [_line(p.supply, MenuTheme.SUN), _line(p.demand, MenuTheme.CORAL)]
	_box.add_child(graph)
	_box.add_child(_text("Now: supply %d, demand %d" % [p.supply[now], p.demand[now]], ROW_SIZE, MenuTheme.TEXT))
	_box.add_child(_text("Battery charge (teal) against its capacity (dim).", HINT_SIZE, MenuTheme.DIM))
	var bat := _Graph.new()
	bat.custom_minimum_size = CHART_SIZE
	bat.axes = true
	bat.lines = [_line(p.capacity, Color(MenuTheme.DIM, 0.6)), _line(p.stored, MenuTheme.TEAL)]
	_box.add_child(bat)
	_box.add_child(_text("Now: stored %d of %d" % [p.stored[now], p.capacity[now]], ROW_SIZE, MenuTheme.TEXT))


# --- Colony -------------------------------------------------------------------

func _build_colony() -> void:
	var people: PackedInt32Array = stats.power.people
	if people.is_empty():
		_box.add_child(_text("No samples yet. The first one arrives after a game hour.", ROW_SIZE, MenuTheme.TEXT))
		return
	_box.add_child(_text("Settlers over time", HINT_SIZE, MenuTheme.DIM))
	var graph := _Graph.new()
	graph.custom_minimum_size = CHART_SIZE
	graph.axes = true
	graph.lines = [_line(people, MenuTheme.TEAL)]
	_box.add_child(graph)
	_box.add_child(_text("Now: %d settlers" % people[people.size() - 1], ROW_SIZE, MenuTheme.TEXT))


static func _line(values: PackedInt32Array, color: Color) -> Dictionary:
	return {"values": values, "color": color}


## A small line chart: every line is scaled to the highest value of all of them.
class _Graph extends Control:
	var lines: Array[Dictionary] = []
	var axes := false

	func _draw() -> void:
		var top := 1
		var length := 0
		for l in lines:
			var values: PackedInt32Array = l.values
			length = maxi(length, mini(values.size(), Stats.HOURS_KEPT))
			for v in values:
				top = maxi(top, v)
		for i in range(1, 4):  # faint grid
			var y := size.y * float(i) / 4.0
			draw_line(Vector2(0, y), Vector2(size.x, y), GRAPH_GRID, 1.0)
		if axes:
			var font := MenuTheme.font()
			draw_string(font, Vector2(2, 12), str(top), HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_SIZE, MenuTheme.DIM)
		if length < 2:
			return
		for l in lines:
			var values: PackedInt32Array = l.values
			var pts := PackedVector2Array()
			for i in values.size():  # the newest sample sits on the right edge
				var x := size.x * float(Stats.HOURS_KEPT - values.size() + i) / float(Stats.HOURS_KEPT - 1)
				pts.append(Vector2(x, size.y - 2.0 - (size.y - 4.0) * float(values[i]) / float(top)))
			if pts.size() >= 2:
				draw_polyline(pts, l.color, GRAPH_LINE, true)
