class_name Decor
extends Building
## Small comfort buildings (lamp post, bench, planter, fountain). The numbers are on their Buildings rows
## (comfort, comfort_radius, likes); a home's comfort is what the decor near it adds up to (see `comfort_of`).

const REPEAT_SHARE := 0.5  # each further decor of the same kind counts this share of the one before
const SEAT_IDS: Array[String] = ["bench", "bonfire", "hot_spring"]  # buildings a player can sit on
const LAMP_MATERIAL := "emit_lantern"
const LAMP_OFF := 0.15  # emission multiplier of the lantern in daylight
const LAMP_LIT := 3.0  # and after dark


## The decor whose radius reaches `spot` (cells), as {building id: how many}.
static func near(p_world: World, spot: Rect2i) -> Dictionary:
	var counts := {}
	for b: Building in p_world.buildings.values():
		if b is Decor and spot.grow(int(Buildings.def(b.id).comfort_radius)).has_point(b.cell):
			counts[b.id] = counts.get(b.id, 0) + 1
	return counts


## Comfort of a `near` result: kinds add up in full, repeats of one kind count 100%, 50%, 25% ...
static func comfort_of(counts: Dictionary) -> float:
	var total := 0.0
	for id: String in counts:
		for i in int(counts[id]):
			total += float(Buildings.def(id).comfort) * pow(REPEAT_SHARE, i)
	return total


func info_text() -> String:
	var row := Buildings.def(id)
	return "%s: comfort +%d for homes within %d cells" % [row.name, row.comfort, row.comfort_radius]


## True when players can sit on a building with id `building_id`.
static func is_seat_id(building_id: String) -> bool:
	return SEAT_IDS.has(building_id)


func is_seat() -> bool:
	return is_seat_id(id)


func use_hint(_player: Player) -> String:
	return "Space: sit" if is_seat() else ""


func interact(player: Player) -> String:
	if is_seat():
		return player.try_sit(self)
	return ""


func emission_scale(mat_name: String) -> float:
	if mat_name == LAMP_MATERIAL:
		return LAMP_LIT if GameClock.daylight() < Habitat.LIT_BELOW else LAMP_OFF
	return 1.0
