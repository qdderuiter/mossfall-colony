class_name FishingHud
extends Control
## What fishing puts on screen: the cast power bar and the reel-in cue over a fishing player's head, and the
## catch card. Draws from each player's Fishing state; the HUD only adds the node and registers players.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "FishingHud", "when": "start", "order": 1300, "each_player": "add_player"}
const HEAD_M := 2.4  # height above the ground (m) the bar floats at, clear of the helmet
const BAR_SIZE := Vector2(84.0, 12.0)
const BAR_PAD := 2.0
const FONT := 16
const CARD_TOP := 124.0  # px from the top of the screen

var players: Array[Player] = []
var card := CatchCard.new()
var bars_drawn := 0  # by the last redraw, for tests


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # already in the tree: the offsets need resetting too
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.anchor_left = 0.5  # pinned to the top centre; it grows out both ways as its text does
	card.anchor_right = 0.5
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.offset_top = CARD_TOP
	add_child(card)


func add_player(p: Player) -> void:
	players.append(p)
	p.fish_caught.connect(card.open)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	bars_drawn = 0
	if GameClock.is_paused():  # the frozen prompt would cover the pause card
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for p in players:
		if not is_instance_valid(p) or p.world == null:
			continue
		var line := p.fishing
		if not line.is_charging() and not line.has_bite():
			continue
		var px := p.global_position
		var head := Space.to_3d(px, maxf(p.world.terrain_view.height_at_px(px), 0.0) + HEAD_M)
		if cam.is_position_behind(head):
			continue
		var at := cam.unproject_position(head)
		if line.is_charging():
			_draw_bar(at, line.charge, p.accent_color, "%d%%" % roundi(line.charge * 100.0))
		else:  # the bar drains over the reel window
			_draw_bar(at, line.window_ratio(), MenuTheme.SUN, "Reel in!")


## A bar centred on `at` filled to `ratio` (0..1), with `text` above it.
func _draw_bar(at: Vector2, ratio: float, color: Color, text: String) -> void:
	bars_drawn += 1
	var back := Rect2(at - BAR_SIZE * 0.5, BAR_SIZE)
	draw_rect(back.grow(BAR_PAD), Color(0.04, 0.07, 0.10, 0.85))
	draw_rect(Rect2(back.position, Vector2(BAR_SIZE.x * ratio, BAR_SIZE.y)), color)
	var font := MenuTheme.font(1, 0.2)
	var text_at := Vector2(back.position.x, back.position.y - BAR_PAD * 3.0)
	draw_string_outline(font, text_at, text, HORIZONTAL_ALIGNMENT_CENTER, BAR_SIZE.x, FONT, 5, Color(0, 0, 0, 0.8))
	draw_string(font, text_at, text, HORIZONTAL_ALIGNMENT_CENTER, BAR_SIZE.x, FONT, MenuTheme.TEXT)
