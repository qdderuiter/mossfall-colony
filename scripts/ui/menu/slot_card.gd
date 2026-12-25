class_name SlotCard
extends NeonButton
## A save slot drawn as a postcard: a little picture of the colony at the saved time of day,
## the day and clock big, and the building and settler counts. Empty slots are a dashed outline.

const CARD_SIZE := Vector2(230, 262)
const REST_TOP := 12.0  # the card sits this far down so it can lift
const CARD_HEIGHT := 244.0
const LIFT := 6.0
const FOCUS_SCALE := 1.03
const ART_TOP := 40.0
const ART_HEIGHT := 94.0
const ART_MARGIN := float(UiSpace.S)
const RADIUS: float = UiSpace.RADIUS_PANEL

var info: Dictionary
var slot := 0
var for_saving := false


func _init(p_slot := 0, p_info := {}, p_for_saving := false) -> void:
	super("AUTOSAVE" if p_slot == SaveSystem.AUTOSAVE else "SLOT %d" % p_slot)
	slot = p_slot
	info = p_info
	for_saving = p_for_saving
	custom_minimum_size = CARD_SIZE


func _draw() -> void:
	var dim := DISABLED_ALPHA if disabled else 1.0
	var glow := 0.0 if disabled else _glow
	var lift := LIFT * glow
	var pivot := Vector2(size.x * 0.5, REST_TOP + CARD_HEIGHT * 0.5)
	var k := lerpf(1.0, FOCUS_SCALE, glow)
	draw_set_transform(Vector2(0, -lift) + pivot * (1.0 - k), 0.0, Vector2(k, k))
	var r := Rect2(0, REST_TOP, size.x, CARD_HEIGHT)
	var font := MenuTheme.font(2)
	if info.empty:
		MenuTheme.draw_gradient_box(self, r, RADIUS, Color(MenuTheme.INDIGO, 0.55), Color(MenuTheme.DEEP, 0.45))
		MenuTheme.draw_dashed_box(self, r, RADIUS, Color(MenuTheme.SUN, (0.55 + 0.45 * glow) * (0.6 + 0.4 * dim)), 1.5)
		draw_string(MenuTheme.font(4), Vector2(0, REST_TOP + 30.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(MenuTheme.SUN, 0.8 * dim))
		var mid := Vector2(size.x * 0.5, REST_TOP + CARD_HEIGHT * 0.5)
		if for_saving:
			var col := Color(MenuTheme.SUN, (0.6 + 0.4 * glow) * dim)
			draw_line(mid + Vector2(-18, 0), mid + Vector2(18, 0), col, 3.0, true)
			draw_line(mid + Vector2(0, -18), mid + Vector2(0, 18), col, 3.0, true)
			draw_string(font, mid + Vector2(-size.x * 0.5, 50), "New save", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(MenuTheme.DIM, dim))
		else:
			draw_string(MenuTheme.font(2, 0.3), mid + Vector2(-size.x * 0.5, 6), "Empty", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(MenuTheme.DIM, dim))
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	MenuTheme.draw_gradient_box(self, r, RADIUS, Color(MenuTheme.INDIGO, 0.95), MenuTheme.DEEP)
	MenuTheme.draw_rounded_outline(self, r, RADIUS, Color(MenuTheme.SUN, 0.18 + 0.82 * glow), 1.0 + glow)
	draw_string(MenuTheme.font(4), Vector2(0, REST_TOP + 28.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(MenuTheme.SUN, 0.9 * dim))
	var art := Rect2(ART_MARGIN, REST_TOP + ART_TOP, size.x - ART_MARGIN * 2.0, ART_HEIGHT)
	ColonyArt.draw(self, art, info.minutes, info.buildings, info.settlers)
	var colony_name := str(info.get("colony_name", ColonyIdentity.DEFAULT_NAME))
	var colony_emblem := int(info.get("colony_emblem", 0))
	var colony_palette := int(info.get("colony_palette", 0))
	var strip := Rect2(art.position + Vector2(6.0, 6.0), Vector2(art.size.x - 12.0, 26.0))
	MenuTheme.draw_gradient_box(self, strip, UiSpace.RADIUS_CONTROL, Color(MenuTheme.DEEP, 0.84), Color(MenuTheme.DEEP, 0.72))
	ColonyIdentity.draw_flag(self, Rect2(strip.position + Vector2(5.0, 4.0), Vector2(26.0, 18.0)), colony_emblem, colony_palette)
	draw_string(MenuTheme.font(3, 0.2), Vector2(strip.position.x + 37.0, strip.position.y + 18.0),
		colony_name, HORIZONTAL_ALIGNMENT_LEFT, strip.size.x - 42.0, 13, Color(Color.WHITE, dim))
	var y := art.end.y + 34.0
	draw_string(MenuTheme.font(3, 0.5), Vector2(ART_MARGIN + UiSpace.TIGHT, y), "DAY %d" % info.day, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(Color.WHITE, dim))
	draw_string(MenuTheme.font(2, 0.3), Vector2(size.x - ART_MARGIN - UiSpace.TIGHT - 80.0, y), "%02d:%02d" % [info.minutes / 60, info.minutes % 60], HORIZONTAL_ALIGNMENT_RIGHT, 80.0, 19, Color(MenuTheme.SUN, dim))
	var counts := "%d building%s · %d settler%s" % [info.buildings, "" if info.buildings == 1 else "s", info.settlers, "" if info.settlers == 1 else "s"]
	draw_string(font, Vector2(ART_MARGIN + UiSpace.TIGHT, y + 26.0), counts, HORIZONTAL_ALIGNMENT_LEFT, size.x - ART_MARGIN * 2.0, 14, Color(MenuTheme.TEXT, 0.85 * dim))
	draw_string(font, Vector2(ART_MARGIN + UiSpace.TIGHT, y + 48.0), "saved %s" % info.saved, HORIZONTAL_ALIGNMENT_LEFT, size.x - ART_MARGIN * 2.0, 13, Color(MenuTheme.DIM, dim))
	draw_set_transform_matrix(Transform2D.IDENTITY)
