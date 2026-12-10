extends CanvasLayer
## Shows each player's inventory along the bottom edge, plus short messages.

const SLOT := 52
const GAP := 6

var players: Array[Player] = []
var _panel: Control
var _msg_label: Label
var _msg_time := 0.0
var _speed_label: Label
var _status_label: Label
var _info_labels: Array[Label] = []


func _ready() -> void:
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	_msg_label = Label.new()
	_msg_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg_label.position = Vector2(-150, 24)
	_msg_label.size = Vector2(300, 30)
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.add_theme_font_size_override("font_size", 22)
	add_child(_msg_label)
	var help := Label.new()
	help.text = "WASD move   Space/E mine, collect, use   B build (Q/R switch, Space place, X remove)   P pause   [ ] speed"
	help.position = Vector2(16, 12)
	help.modulate = Color(1, 1, 1, 0.7)
	add_child(help)
	_speed_label = Label.new()
	_speed_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed_label.position = Vector2(-140, 10)
	_speed_label.size = Vector2(124, 30)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 22)
	add_child(_speed_label)
	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_status_label.position = Vector2(-520, 40)
	_status_label.size = Vector2(504, 50)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.add_theme_font_size_override("font_size", 17)
	_status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_status_label.add_theme_constant_override("outline_size", 5)
	add_child(_status_label)


func add_player(p: Player) -> void:
	players.append(p)
	p.inventory.changed.connect(_panel.queue_redraw)
	p.message.connect(show_message)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", 17)
	info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	info.add_theme_constant_override("outline_size", 5)
	add_child(info)
	_info_labels.append(info)
	_panel.queue_redraw()


func show_message(text: String) -> void:
	_msg_label.text = text
	_msg_time = 2.0


func _process(delta: float) -> void:
	_msg_time -= delta
	_msg_label.modulate.a = clamp(_msg_time, 0.0, 1.0)
	var sp := GameClock.speed()
	_speed_label.text = "PAUSED" if sp == 0.0 else "%dx" % int(sp)
	_speed_label.modulate = Color(1, 0.8, 0.4) if sp != 1.0 else Color(1, 1, 1, 0.7)
	if not players.is_empty() and players[0].world:
		var grid: PowerGrid = players[0].world.power
		var low := "   LOW POWER" if grid.ratio < 0.99 else ""
		_status_label.text = "%s\n%s%s" % [GameClock.clock_text(), grid.summary(), low]
	var view := _panel.get_viewport_rect().size
	for i in players.size():
		var p := players[i]
		var l := _info_labels[i]
		l.text = _info_for(p)
		l.position = Vector2(16 if i == 0 else view.x - 520, view.y - SLOT - 16 - 52 - 30)
		l.size = Vector2(504, 48)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_panel.queue_redraw()


func _info_for(p: Player) -> String:
	if p.build_mode:
		var id := p.selected_building()
		return "BUILD  %s  (%d/%d)\nCost: %s" % [Buildings.DEFS[id].name, p.build_index + 1,
			Buildings.ORDER.size(), Buildings.cost_text(id, p.inventory)]
	if p.world == null:
		return ""
	var b := p.world.building_at(p.target_cell)
	if b:
		return b.info_text()
	return ""


func _draw_panel() -> void:
	var view := _panel.get_viewport_rect().size
	var font := ThemeDB.fallback_font
	for pi in players.size():
		var p := players[pi]
		var n := p.inventory.slots.size()
		var width := n * SLOT + (n - 1) * GAP
		# Player 1 bottom-left, player 2 bottom-right.
		var x0 := 16.0 if pi == 0 else view.x - width - 16.0
		var y0 := view.y - SLOT - 16.0
		# oxygen bar above the slots
		var bar := Rect2(x0, y0 - 18, width, 10)
		var f := p.oxygen / Player.TANK
		_panel.draw_rect(bar, Color(0, 0, 0, 0.5))
		var col := Color(0.45, 0.9, 1.0)
		if f < 0.25:
			col = Color(1.0, 0.4, 0.3).lerp(col, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.01))
		_panel.draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), col)
		_panel.draw_string(font, bar.position + Vector2(4, -3), "O2" + ("  refilling" if p.refilling else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))
		for i in n:
			var r := Rect2(x0 + i * (SLOT + GAP), y0, SLOT, SLOT)
			_panel.draw_rect(r, Color(0.05, 0.07, 0.1, 0.7))
			_panel.draw_rect(r, p.accent_color * Color(1, 1, 1, 0.6), false, 2.0)
			var s = p.inventory.slots[i]
			if s == null:
				continue
			_panel.draw_circle(r.get_center() + Vector2(0, -4), 13, Items.item_color(s.id))
			_panel.draw_string(font, r.position + Vector2(4, SLOT - 5), str(s.count),
				HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 8, 15)
