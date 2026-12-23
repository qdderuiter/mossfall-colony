class_name Blueprint
## A copied layout (#195): the rules for copying the buildings in a rectangle, turning the copy and working out
## which of its pieces could be placed right now. A piece is {id, offset, rot}, with `offset` the piece's anchor
## counted from the layout's top-left cell. Paying and placing is Player.paste_here. All functions are static.

const MAX_PIECES := 100
const MAX_SELECT_SIDE := 32  # cells; a longer Shift-drag is cut off here
const MAX_OFFSET := MAX_SELECT_SIDE + 4  # a building reaching into the selection may be anchored just outside it
const QUARTER_TURNS := 4
const SHORT := "Not enough materials"  # the plan's error for a piece that fits but can't be paid for


## The building the build menu places first to end up with `id`: an upgrade tier gives its base ("drill_mk3" -> "drill").
static func base_id(id: String) -> String:
	for previous: String in Buildings.DEFS:
		if Buildings.upgrade_of(previous).get("to", "") == id:
			return base_id(previous)
	return id


## Unique buildings, the crash site and those tied to a vein zone stay where they are.
static func can_copy(id: String) -> bool:
	return not Buildings.is_fixed(id) and not Buildings.is_unique(id) and Buildings.place_rule(id) != "zone_vein" \
		and Buildings.menu_ids().has(base_id(id))


## The cells spanned by a drag from `from` to `to`, at most MAX_SELECT_SIDE each way.
static func rect_between(from: Vector2i, to: Vector2i) -> Rect2i:
	var reach := Vector2i.ONE * (MAX_SELECT_SIDE - 1)
	var end := to.clamp(from - reach, from + reach)
	return Rect2i(from.min(end), (from - end).abs() + Vector2i.ONE)


## The buildings with a cell in `area`: {"pieces": the layout, "skipped": names of those that can't be copied,
## "left_out": how many went past MAX_PIECES}.
static func copy(world: World, area: Rect2i) -> Dictionary:
	var found: Array[Building] = []
	var skipped: Array[String] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var b := world.building_at(Vector2i(x, y))
			if b == null or found.has(b):
				continue
			if can_copy(b.id):
				found.append(b)
			elif not skipped.has(Buildings.def(b.id).name):
				skipped.append(Buildings.def(b.id).name)
	var kept := found.slice(0, MAX_PIECES)
	var pieces: Array[Dictionary] = []
	if not kept.is_empty():
		var origin: Vector2i = kept[0].cell
		for b: Building in kept:
			origin = origin.min(b.cell)
		for b: Building in kept:
			pieces.append({"id": b.id, "offset": b.cell - origin, "rot": b.rot})
	return {"pieces": pieces, "skipped": skipped, "left_out": found.size() - kept.size()}


## Width and height of the layout in cells.
static func bounds(pieces: Array[Dictionary]) -> Vector2i:
	var out := Vector2i.ZERO
	for piece in pieces:
		out = out.max(piece.offset + Buildings.size_of(piece.id, piece.rot))
	return out


## The layout a quarter turn clockwise (as seen on the map): the bottom row becomes the left column.
static func rotated(pieces: Array[Dictionary]) -> Array[Dictionary]:
	var height := bounds(pieces).y
	var out: Array[Dictionary] = []
	for piece in pieces:
		var offset: Vector2i = piece.offset
		var rot: int = piece.rot
		var turned := Vector2i(height - offset.y - Buildings.size_of(piece.id, rot).y, offset.x)
		if Buildings.is_rotatable(piece.id):
			rot = (rot + 1) % QUARTER_TURNS
		out.append({"id": piece.id, "offset": turned, "rot": rot})
	return out


## The valid pieces of `raw`, which comes from the settings file or a co-op client and so may hold anything.
static func sanitize(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in raw:
		if out.size() >= MAX_PIECES or not entry is Dictionary:
			continue
		var piece: Dictionary = entry
		var id: Variant = piece.get("id")
		var offset: Variant = piece.get("offset")
		var rot: Variant = piece.get("rot")
		if not id is String or not offset is Vector2i or not rot is int:
			continue
		if not Buildings.DEFS.has(id) or not can_copy(id) or offset != offset.clampi(0, MAX_OFFSET):
			continue
		if rot != 0 and (rot < 0 or rot >= QUARTER_TURNS or not Buildings.is_rotatable(id)):
			continue
		out.append({"id": id, "offset": offset, "rot": rot})
	return out


## What one pasted `id` costs: an upgrade tier is paid with every step below it, as if built and upgraded.
static func piece_cost(id: String) -> Dictionary:
	return Buildings.price(Buildings.total_cost(id))


static func layout_cost(pieces: Array[Dictionary]) -> Dictionary:
	var out := {}
	for piece in pieces:
		var cost := piece_cost(piece.id)
		for item: String in cost:
			out[item] = out.get(item, 0) + cost[item]
	return out


## The part of `cost` that `sources` can't pay, item -> how many more.
static func missing(cost: Dictionary, sources: Array[Inventory]) -> Dictionary:
	var out := {}
	for item: String in cost:
		var short: int = cost[item] - Recipes.in_stock(item, sources)
		if short > 0:
			out[item] = short
	return out


## Rows like Buildings.cost_lines, for the whole layout.
static func cost_lines(pieces: Array[Dictionary], sources: Array[Inventory]) -> Array[Dictionary]:
	var cost := layout_cost(pieces)
	var out: Array[Dictionary] = []
	for item: String in cost:
		var have := Recipes.in_stock(item, sources)
		out.append({"item": item, "name": Items.item_name(item), "have": have, "need": cost[item], "ok": have >= cost[item]})
	return out


## What pasting the layout with its top-left cell on `origin` would do: one {index (into `pieces`), id, cell, rot,
## error} each, `error` "" for those that would be placed. These come first, in an order that places a pole before
## what only it can power; the rest follow.
static func plan(world: World, pieces: Array[Dictionary], origin: Vector2i, sources: Array[Inventory]) -> Array[Dictionary]:
	var waiting: Array[Dictionary] = []
	for i in pieces.size():
		var piece := pieces[i]
		waiting.append({"index": i, "id": piece.id, "cell": origin + piece.offset, "rot": piece.rot, "error": ""})
	waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [_power_rank(a.id), a.index] < [_power_rank(b.id), b.index])
	var stock := _stock(sources, layout_cost(pieces))
	var placed: Array[Dictionary] = []
	var progressed := true
	while progressed:  # again while something was added: it may power a piece that was refused before
		progressed = false
		var refused: Array[Dictionary] = []
		for entry in waiting:
			entry.error = _spot_error(world, entry, placed)
			if entry.error == "" and not _spend(stock, piece_cost(entry.id)):
				entry.error = SHORT
			if entry.error == "":
				_note_placed(world, entry, placed)
				progressed = true
			else:
				refused.append(entry)
		waiting = refused
	placed.append_array(waiting)
	return placed


## Poles first, then cables, then everything they may have to power.
static func _power_rank(id: String) -> int:
	if Buildings.power_link_of(id) > 0:
		return 0
	return 1 if id == Buildings.CABLE else 2


## Why `entry` can't stand, "" when it can, counting the `placed` pieces that go up before it.
static func _spot_error(world: World, entry: Dictionary, placed: Array[Dictionary]) -> String:
	var id: String = entry.id
	var base := base_id(id)
	if not Buildings.is_unlocked(base, world.seen_items):
		return Buildings.unlock_hint(base, world.seen_items)
	var error := world.placement_error(id, entry.cell, entry.rot, true)  # true: power is checked below
	if error != "":
		return error
	var limit := Buildings.max_of(id)
	if limit > 0:
		var standing := world.buildings.values().filter(func(b: Building) -> bool: return b.id == id).size()
		var coming := placed.filter(func(p: Dictionary) -> bool: return p.id == id).size()
		if standing + coming >= limit:
			return "Only %d of these can stand" % limit
	if Buildings.needs_link(id) and not world.power.would_join(id, entry.cell, entry.rot) \
			and not placed.any(func(p: Dictionary) -> bool: return p.joined and _touches(entry, p)):
		return PowerGrid.NO_POWER_HINT
	return ""


static func _touches(a: Dictionary, b: Dictionary) -> bool:
	return PowerGrid.would_connect(a.id, a.cell, a.rot, b.id, b.cell, b.rot)


## Adds `entry` to `placed`, marking who is on a power network once it stands.
static func _note_placed(world: World, entry: Dictionary, placed: Array[Dictionary]) -> void:
	entry.joined = Buildings.power_link_of(entry.id) > 0 or world.power.would_join(entry.id, entry.cell, entry.rot) \
		or placed.any(func(p: Dictionary) -> bool: return p.joined and _touches(entry, p))
	placed.append(entry)
	var fresh: Array[Dictionary] = []
	if entry.joined:
		fresh.append(entry)
	while not fresh.is_empty():  # a cable that reached nothing may reach the network through this one
		var from: Dictionary = fresh.pop_back()
		for other in placed:
			if not other.joined and _touches(from, other):
				other.joined = true
				fresh.append(other)


## What `sources` hold of everything `cost` asks for, and of what a hand-made item (cable) is made from.
static func _stock(sources: Array[Inventory], cost: Dictionary) -> Dictionary:
	var out := {}
	for item: String in cost:
		out[item] = Inventory.total_in(sources, item)
		var recipe: Dictionary = Recipes.RECIPES.get(item, {})
		if recipe.get("machine", "") == Recipes.HAND:
			for input: String in recipe["in"]:
				out[input] = Inventory.total_in(sources, input)
	return out


## Takes `cost` out of the `stock` counts, making hand-made items as Player._take_cost does. False, and nothing
## taken, when it is short.
static func _spend(stock: Dictionary, cost: Dictionary) -> bool:
	var left := stock.duplicate()
	for item: String in cost:
		var short: int = cost[item] - left.get(item, 0)
		if short > 0:
			var recipe: Dictionary = Recipes.RECIPES.get(item, {})
			if recipe.get("machine", "") != Recipes.HAND:
				return false
			var batches := Recipes.hand_batches(item, short)
			for input: String in recipe["in"]:
				left[input] = left.get(input, 0) - int(recipe["in"][input]) * batches
				if left[input] < 0:
					return false
			left[item] = left.get(item, 0) + batches * int(recipe.out[item])
		left[item] -= cost[item]
	stock.merge(left, true)
	return true
