class_name BuildPlacing
extends RefCounted
## What one player is placing: the building, its quarter turns and the cell it is aimed at, with whether and at what cost
## it can go there. BuildGhost draws it.

var player: Player
var id := ""  # the building being placed, "" when none
var rot := 0  # its quarter turns
var cell := Vector2i.ZERO  # the cell the placement cursor is on (mouse or facing)
var from_menu := false  # picked in the build bar: cancel goes back to it


func _init(owner: Player) -> void:
	player = owner


## Starts placing `building_id`. `in_menu`: picked in the build bar, so cancel goes back there.
func start(building_id: String, in_menu: bool) -> void:
	if player.rover.is_driving():
		return
	id = building_id
	from_menu = in_menu
	rot = 0
	player.cable.start = Player.NO_CELL
	player.build_state = Player.BuildState.PLACING
	player.mine_progress = 0.0
	update_zone_hint()


## Switches the placement to the unlocked build dock card `step` places on, wrapping at both ends.
func cycle(step: int) -> void:
	var menu := player.menu
	if menu == null:
		return
	var unlocked := menu.card_ids().filter(func(card: String) -> bool: return not menu.is_locked(card))
	var at := unlocked.find(id)
	if at >= 0:
		start(unlocked[posmod(at + step, unlocked.size())], from_menu)


## A quarter turn of the building being placed. An upgrade card has no preview facing: the standing building keeps its own.
func rotate() -> void:
	if id != "" and Buildings.is_rotatable(id) and Buildings.upgrade_from(id) == "":
		rot = (rot + 1) % 4


## The mouse cell if it is on the map and within build range of the colonist, else the cell it faces.
func pick_cursor(mouse: Vector2i) -> Vector2i:
	var world := player.world
	if mouse != Player.NO_CELL and world != null \
			and Vector2(mouse - world.cell_of(player.global_position)).length() <= player.build_range():
		return mouse
	return player.target_cell


## How far past the faced cell the middle of a `size` footprint goes, so that it starts there instead of covering
## the player.
func cursor_lead(size: Vector2i) -> Vector2i:
	var span := size - Vector2i.ONE
	var near := span / 2  # cells from the middle back to the top-left edge
	var far := span - near  # and on to the bottom-right edge
	var ahead := Vector2i(player.facing.round())
	var lead := Vector2i(near.x if ahead.x > 0 else -far.x if ahead.x < 0 else 0,
		near.y if ahead.y > 0 else -far.y if ahead.y < 0 else 0)
	return lead.clampi(-Player.PASTE_LEAD_MAX, Player.PASTE_LEAD_MAX)


## Top-left cell of the building being placed, so the cursor sits in the middle of its footprint.
func anchor() -> Vector2i:
	if id != "" and player.world != null and Buildings.place_rule(id) == "vent":
		var vent: Variant = player.world.vents.anchor_at(cell)
		if vent != null:
			return vent  # a tap snaps onto the vent under the cursor
	return cell - (Buildings.size_of(id, rot) - Vector2i.ONE) / 2


## The cells the thing being placed covers: a footprint, or the route of a cable (the cursor until it has one).
func cells() -> Array[Vector2i]:
	if id == Buildings.CABLE:
		var route := player.cable.route().cells
		if route.is_empty():
			route = [cell]
		return route
	return Buildings.footprint(id, anchor(), rot)


## Why the building can't go at the cursor ("" when it can): the placement rule, then the cost.
func error() -> String:
	if player.world == null or id == "":
		return "Nothing chosen"
	if Buildings.upgrade_from(id) != "":
		return _upgrade_error()
	var err := player.cable.route().error if id == Buildings.CABLE \
		else player.world.placement_error(id, anchor(), rot)
	return err if err != "" else cost_error()


func is_valid() -> bool:
	return error() == ""


## Can this one cell of the ghost's footprint hold the building (water, other buildings, deposits in the way)?
## The ghost paints the blocked cells red, so the reason can be seen as well as read.
func cell_ok(c: Vector2i) -> bool:
	var world := player.world
	if world == null or id == "":
		return false
	if id == Roads.ID:
		return world.roads.placement_error(c) == ""
	if not world.gen.in_bounds(c) or world.gen.is_water(c) or world.building_at(c) != null:
		return false
	var rule := Buildings.place_rule(id)
	if world.forestry.saplings.has(c):
		return false
	if rule == "vent" or world.vents.covers(c):
		return rule == "vent" and world.vents.covers(c)
	if world.gen.deposits.has(c):
		var tree := Items.is_tree(world.gen.deposits[c].type)
		return rule == "deposit" and not tree or rule == "zone_vein" and not tree
	return rule != "deposit"


## What placing at the cursor costs: a cable is paid per cell of its route.
func cost() -> Dictionary:
	if id == Buildings.CABLE:
		return Buildings.price({Buildings.CABLE: cells().size()})
	return Buildings.cost_of(id)


## "Need 2 more Iron plate" for the first cost item the player and storage are short of,
## "" when the chosen building can be paid for.
func cost_error() -> String:
	return BuildPayment.short_text(cost(), player.count_sources())


## Why the chosen upgrade card does nothing at the cursor ("" when it can): it needs the building it grows from, then the cost.
func _upgrade_error() -> String:
	var base := Buildings.upgrade_from(id)
	var b := player.world.building_at(anchor())
	if b == null or b.id != base:
		return "Point at a %s to upgrade it" % Buildings.def(base).name.to_lower()
	return cost_error()


## Fades the zone overlay in while placing a building that cares about zones, and out again after.
func update_zone_hint() -> void:
	var world := player.world
	if world == null or world.terrain_view == null:
		return
	var zoned: bool = id != "" and (Buildings.place_rule(id) == "zone_vein" \
		or not Buildings.def(id).get("zone_bonus", {}).is_empty())
	world.terrain_view.zone_overlay_hint = zoned
