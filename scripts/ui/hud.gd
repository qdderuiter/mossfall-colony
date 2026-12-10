extends CanvasLayer
## Shows each player's inventory along the bottom edge, plus short messages.

const SLOT := 52
const GAP := 6

var players: Array[Player] = []
var _panel: Control
var _msg_label: Label
var _msg_time := 0.0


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
	help.text = "WASD move   Space / E mine or collect water"
	help.position = Vector2(16, 12)
	help.modulate = Color(1, 1, 1, 0.7)
	add_child(help)


func add_player(p: Player) -> void:
	players.append(p)
	p.inventory.changed.connect(_panel.queue_redraw)
	p.message.connect(show_message)
	_panel.queue_redraw()


func show_message(text: String) -> void:
	_msg_label.text = text
	_msg_time = 2.0


func _process(delta: float) -> void:
	_msg_time -= delta
	_msg_label.modulate.a = clamp(_msg_time, 0.0, 1.0)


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
