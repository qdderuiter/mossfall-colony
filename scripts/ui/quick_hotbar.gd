class_name QuickHotbar
extends Control
## Player 1's quick-build row beside the inventory bar: the last buildings placed, newest first.
## Click a slot or press 1..5 to place that building again. Cards the player can't pay for
## are dimmed. Drawn in code like the rest of the HUD.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "Hotbar", "when": "start", "order": 100, "gets": {"icons": "ModelIcons"}}
const SLOT := 52  # same size as an inventory slot
const GAP := UiSpace.TIGHT
const PAD := float(UiSpace.TIGHT)  # glass frame round the slots
const SHORT_ALPHA := 0.4  # opacity of a building the player can't pay for
const KEY_FONT := 11

var player: Player
var icons: ModelIcons
var left := 0.0  # screen x of the frame's left edge, set by the HUD
var bottom := 0.0  # screen y of the frame's bottom edge, set by the HUD
var is_covered := false  # a build bar is open where the hotbar stands, set by the HUD
var _drawn := []  # `_look()` at the last redraw


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	get_viewport().size_changed.connect(queue_redraw)  # text is rasterised for the new UI scale


func _process(_delta: float) -> void:
	visible = player != null and not is_covered and not player.recent_buildings.is_empty()
	if not visible:
		return
	size = frame_size(player.recent_buildings.size())
	position = Vector2(left, bottom - size.y)
	var look := _look()
	if look != _drawn:
		_drawn = look
		queue_redraw()


## Everything `_draw` shows: the accent, the building being placed, and each slot's picture and whether it is affordable.
func _look() -> Array:
	var out := [player.accent_color, player.placing_id if player.build_state == Player.BuildState.PLACING else ""]
	var sources := player.count_sources()
	for id in player.recent_buildings:
		out.append_array([id, icons.icon_for(id), Buildings.can_afford(id, player.inventory, sources)])
	return out


## Size of the frame round `n` slots.
static func frame_size(n: int) -> Vector2:
	return Vector2(n * SLOT + (n - 1) * GAP, SLOT) + Vector2.ONE * PAD * 2.0


## Rect of slot `i` in this control's coordinates.
func slot_rect(i: int) -> Rect2:
	return Rect2(PAD + i * (SLOT + GAP), PAD, SLOT, SLOT)


func _get_tooltip(at: Vector2) -> String:
	for i in player.recent_buildings.size():
		if slot_rect(i).has_point(at):
			return Buildings.def(player.recent_buildings[i]).name
	return ""


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	for i in player.recent_buildings.size():
		if slot_rect(i).has_point(click.position):
			player.use_hotbar(i)
			accept_event()


func _draw() -> void:
	if player == null:
		return
	var accent := player.accent_color
	draw_style_box(_box(UiSpace.RADIUS_HUD, Color(0.04, 0.07, 0.10, 0.55), accent * Color(1, 1, 1, 0.35)), Rect2(Vector2.ZERO, size))
	var sources := player.count_sources()
	for i in player.recent_buildings.size():
		var id := player.recent_buildings[i]
		var r := slot_rect(i)
		var affordable := Buildings.can_afford(id, player.inventory, sources)
		var fade := Color(1, 1, 1, 1.0 if affordable else SHORT_ALPHA)
		var active := player.build_state == Player.BuildState.PLACING and player.placing_id == id
		draw_style_box(_box(UiSpace.RADIUS_CONTROL, Color(0.11, 0.15, 0.19, 0.92), accent if active else accent * Color(1, 1, 1, 0.55)), r)
		draw_texture_rect(icons.icon_for(id) if affordable else icons.gray_icon_for(id), ModelIcons.icon_rect(r), false, fade)
		var key := InputSetup.key_name("hotbar_%d" % (i + 1)).replace("Ctrl+", "^")  # "Ctrl+1" -> "^1", the usual short form
		var at := r.position + Vector2(4.0, 13.0)
		draw_string_outline(ThemeDB.fallback_font, at, key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT, 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, at, key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT)


func _box(radius: int, bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	return sb
