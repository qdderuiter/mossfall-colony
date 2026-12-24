class_name UpgradeCards
extends Control
## One UpgradeCard per local player, over the structure they face with free hands. The HUD owns it, lays its name
## tags around `rects()` and takes the upgrade key out of the prompt under a structure that has a card.

## How high above the structure's ground point a card's bottom edge stands.
const CARD_M := 2.2

var _cards: Array[UpgradeCard] = []
var _cells := {}  # cell -> the offer on the card over it


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func update(cam: Camera3D, players: Array[Player], icons: ModelIcons) -> void:
	_cells.clear()
	while _cards.size() < players.size():
		var card := UpgradeCard.new()
		add_child(card)
		_cards.append(card)
	var placed: Array[Rect2] = []
	for i in _cards.size():
		var card := _cards[i]
		card.visible = false
		if cam == null or i >= players.size():
			continue
		var p := players[i]
		if p.world == null or p.build_state != Player.BuildState.NONE or p.panel_machine != null or p.rover.is_driving():
			continue
		var b := p.world.building_at(p.target_cell)
		if b == null:
			continue
		var offer := b.upgrade_offer(p)
		var ground := p.world.terrain_view.height_at_px(b.global_position)
		var anchor := Space.to_3d(b.global_position, ground + CARD_M)
		if offer.is_empty() or cam.is_position_behind(anchor):
			continue
		_cells[p.target_cell] = offer
		card.show_offer(offer, p, icons)
		card.visible = true
		card.size = card.get_combined_minimum_size()
		var view := get_viewport_rect().size
		var at := cam.unproject_position(anchor) - Vector2(card.size.x / 2.0, card.size.y)
		at = at.clamp(Vector2.ZERO, (view - card.size).max(Vector2.ZERO))
		for other in placed:  # two players at one structure: the second card stands on the first
			if other.intersects(Rect2(at, card.size)):
				at.y = other.position.y - card.size.y - UiSpace.TIGHT
		card.position = at
		placed.append(Rect2(at, card.size))


func card(player: int) -> UpgradeCard:
	return _cards[player] if player < _cards.size() and _cards[player].visible else null


## The screen space the shown cards take.
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for c in _cards:
		if c.visible:
			out.append(c.get_rect())
	return out


## `chip` (the prompt under the structure at `cell`) without what its card already says: the upgrade key, or why
## the structure cannot grow.
func trim_chip(chip: String, cell: Vector2i, player: Player) -> String:
	if not _cells.has(cell):
		return chip
	var key := InputSetup.with_keys("[{prev}]", player)
	var blocked: String = (_cells[cell].title as String).trim_prefix("Upgrade to ") + " block"
	var kept: PackedStringArray = []
	for part in chip.split("  ", false):
		if not part.begins_with(key) and not part.begins_with(blocked):
			kept.append(part)
	return "  ".join(kept)
