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
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Color(0.92, 0.97, 0.98, 0.85))
	help.add_theme_stylebox_override("normal", _glass(8, 0.45))
	add_child(help)
	_speed_label = Label.new()
	_speed_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed_label.position = Vector2(-140, 10)
	_speed_label.size = Vector2(124, 30)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 22)
	_speed_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_speed_label.add_theme_constant_override("outline_size", 4)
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


## Dark frosted-glass box with rounded corners, used for every HUD panel.
func _glass(radius: int, alpha: float, border := Color(0.55, 0.85, 0.95, 0.25)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.10, alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	sb.anti_aliasing = true
	return sb


## Icon for an item: the matching rendered deposit or tree, cropped from its sheet.
var _icons := {}
func _icon_for(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var tex: Texture2D = null
	for t in Items.DEPOSITS:
		if Items.DEPOSITS[t].item != id:
			continue
		var at := AtlasTexture.new()
		if Items.is_tree(t):
			at.atlas = World.TREE_SHEET
			var col := Items.TREE_SHEET.find(t)
			at.region = Rect2(col * World.TREE_CELL.x + 64, 300, 320, 300)  # the trunk and lower crown
		else:
			at.atlas = World.DEPOSIT_SHEET
			var col := Items.DEPOSIT_SHEET.find(t)
			at.region = Rect2(col * World.DEPOSIT_CELL.x + 64, 192, 320, 280)
		tex = at
		break
	_icons[id] = tex
	return tex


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
		var frame := Rect2(x0 - 10, y0 - 34, width + 20, SLOT + 44)
		_panel.draw_style_box(_glass(12, 0.55, p.accent_color * Color(1, 1, 1, 0.35)), frame)
		# oxygen bar above the slots
		var bar := Rect2(x0 + 34, y0 - 22, width - 34, 10)
		var f := p.oxygen / Player.TANK
		var track := _glass(5, 0.7, Color(1, 1, 1, 0.08))
		track.shadow_size = 0
		_panel.draw_style_box(track, bar)
		var col := Color(0.45, 0.9, 1.0)
		if f < 0.25:
			col = Color(1.0, 0.4, 0.3).lerp(col, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.01))
		if f > 0.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = col
			fill.set_corner_radius_all(5)
			fill.anti_aliasing = true
			_panel.draw_style_box(fill, Rect2(bar.position, Vector2(max(bar.size.x * f, 10.0), bar.size.y)))
			# glossy top highlight
			_panel.draw_rect(Rect2(bar.position + Vector2(4, 2), Vector2(max(bar.size.x * f - 8, 0.0), 2)), Color(1, 1, 1, 0.35))
		_panel.draw_string(font, Vector2(x0, bar.position.y + 10), "O2", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.95, 1.0, 0.95))
		if p.refilling:
			_panel.draw_string(font, bar.position + Vector2(bar.size.x - 70, -4), "refilling", HORIZONTAL_ALIGNMENT_RIGHT, 70, 12, Color(1, 1, 1, 0.8))
		for i in n:
			var r := Rect2(x0 + i * (SLOT + GAP), y0, SLOT, SLOT)
			var s = p.inventory.slots[i]
			var slot := StyleBoxFlat.new()
			slot.bg_color = Color(0.11, 0.15, 0.19, 0.92) if s != null else Color(0.07, 0.10, 0.13, 0.85)
			slot.set_corner_radius_all(8)
			slot.border_color = Color(1, 1, 1, 0.10) if s == null else p.accent_color * Color(1, 1, 1, 0.55)
			slot.set_border_width_all(1)
			slot.anti_aliasing = true
			_panel.draw_style_box(slot, r)
			# soft inner light at the top of each slot
			_panel.draw_rect(Rect2(r.position + Vector2(6, 2), Vector2(SLOT - 12, 1)), Color(1, 1, 1, 0.08))
			if s == null:
				continue
			var icon := _icon_for(s.id)
			if icon:
				var isz := icon.get_size()
				var k: float = min((SLOT - 10) / isz.x, (SLOT - 12) / isz.y)
				var dsz: Vector2 = isz * k
				_panel.draw_texture_rect(icon, Rect2(r.get_center() - dsz / 2.0 + Vector2(0, -3), dsz), false)
			else:
				_draw_item_glyph(s.id, r.get_center() + Vector2(0, -4))
			_panel.draw_string_outline(font, r.position + Vector2(4, SLOT - 5), str(s.count),
				HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 8, 14, 4, Color(0, 0, 0, 0.8))
			_panel.draw_string(font, r.position + Vector2(4, SLOT - 5), str(s.count),
				HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 8, 14)


## Items with no deposit art (water, crafted plates) get a small drawn glyph.
func _draw_item_glyph(id: String, c: Vector2) -> void:
	var col := Items.item_color(id)
	if id == "water":
		var pts := PackedVector2Array()
		for k in 20:
			var a := k * TAU / 20.0
			pts.append(c + Vector2(cos(a) * 10, sin(a) * 10 + 3))
		pts[15] = c + Vector2(0, -15)  # the drop's tip
		_panel.draw_colored_polygon(pts, col)
		_panel.draw_circle(c + Vector2(-3, 2), 3, Color(1, 1, 1, 0.5))
	else:
		var plate := StyleBoxFlat.new()
		plate.bg_color = col
		plate.set_corner_radius_all(3)
		plate.border_color = col.darkened(0.4)
		plate.set_border_width_all(1)
		plate.anti_aliasing = true
		_panel.draw_style_box(plate, Rect2(c - Vector2(14, 9), Vector2(28, 18)))
		_panel.draw_rect(Rect2(c - Vector2(11, 6), Vector2(22, 2)), Color(1, 1, 1, 0.45))
