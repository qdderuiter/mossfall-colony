class_name BuildPayment
extends RefCounted
## One player's paying for buildings and getting it back. A payment is a list of shares {cell, item, count}: which crate
## or silo paid, or Player.NO_CELL for the player. Paying makes shares, removing and undo return them.

var player: Player


func _init(owner: Player) -> void:
	player = owner


## Where a cost is drawn from, in order: the player, then `storages`.
func pay_sources(storages: Array[Building]) -> Array[Inventory]:
	var sources: Array[Inventory] = [player.inventory]
	for b in storages:
		sources.append(b.storage)
	return sources


## This player's inventory, then every crate and silo on the map, nearest to `footprint` first.
func stock_sources(footprint: Array[Vector2i]) -> Array[Inventory]:
	return pay_sources(Logistics.build_storages(player.world, footprint))


## The same inventories as `stock_sources`, unsorted: enough for totals, and cheap enough to ask while drawing.
func count_sources() -> Array[Inventory]:
	return pay_sources(player.world.storages())


## "Need 2 more Iron plate" for the first item of `cost` that `sources` are short of, "" when they can pay it.
static func short_text(cost: Dictionary, sources: Array[Inventory]) -> String:
	for item: String in cost:
		var short: int = cost[item] - Recipes.in_stock(item, sources)
		if short <= 0:
			continue
		return "Need %d more %s" % [short, Items.item_name(item)]
	return ""


## Takes `cost` from the player, then `storages`. Returns the shares taken, [] when they are short.
func take_stock(cost: Dictionary, storages: Array[Building]) -> Array[Dictionary]:
	var shares: Array[Dictionary] = []
	for taken in Inventory.take_across(pay_sources(storages), cost):
		var cell: Vector2i = storages[taken.source - 1].cell if taken.source > 0 else Player.NO_CELL  # source 0 is the player
		shares.append({"cell": cell, "item": taken.item, "count": taken.count})
	return shares


## `take_stock`, first making by hand what is made that way and runs short (spares go to the bag).
func take_cost(cost: Dictionary, storages: Array[Building]) -> Array[Dictionary]:
	var sources := pay_sources(storages)
	var owed := cost.duplicate()
	var spares := {}
	for item: String in cost:
		if Recipes.RECIPES.get(item, {}).get("machine", "") != Recipes.HAND:
			continue
		var short := maxi(0, int(cost[item]) - Inventory.total_in(sources, item))
		spares[item] = _make_by_hand(item, short, sources) - short
		owed[item] = int(cost[item]) - short
	var shares := take_stock(owed, storages)
	for item: String in spares:
		for i in player.inventory.add(item, spares[item]):
			player._spawn_pickup(item, player.global_position)
	return shares


## Makes at least `need` of `item` with its hand recipe from what `sources` hold. Returns how many were made.
func _make_by_hand(item: String, need: int, sources: Array[Inventory]) -> int:
	if need <= 0:
		return 0
	var recipe: Dictionary = Recipes.RECIPES[item]
	var batches := Recipes.hand_batches(item, need)
	for input: String in recipe["in"]:
		Inventory.take_across(sources, {input: int(recipe["in"][input]) * batches})
	var made: int = batches * int(recipe.out[item])
	player.world.note_item(item)
	player.world.item_made.emit(item, made)
	return made


## Pays `cost` for work on the standing building `b`, from this player first, then crates and silos.
## Storage shares are remembered on `b`, so removing it returns them there. "" when paid, else what is missing.
func pay_for(b: Building, cost: Dictionary) -> String:
	cost = Buildings.price(cost)
	var storages := Logistics.build_storages(player.world, b.cells())
	var short := short_text(cost, pay_sources(storages))
	if short != "":
		return short
	note_drawn(b, take_stock(cost, storages))
	return ""


## Remembers on `b` what storage paid, so removing it returns it there.
static func note_drawn(b: Building, shares: Array[Dictionary]) -> void:
	for share in shares:
		if share.cell != Player.NO_CELL:
			b.drawn.append(share)


## The cost of `b` as shares: what storage paid, the rest from the player.
static func paid_for(b: Building) -> Array[Dictionary]:
	var shares: Array[Dictionary] = b.drawn.duplicate(true)
	var cost := b.build_cost()
	for item: String in cost:
		var rest: int = cost[item]
		for d in b.drawn:
			if d.item == item:
				rest -= d.count
		if rest > 0:
			shares.append({"cell": Player.NO_CELL, "item": item, "count": rest})
	return shares


## What a machine holds as shares for the player, [] for any other building.
static func held_shares(b: Building) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if b is Machine:
		var held := (b as Machine).held_items()
		for item: String in held:
			out.append({"cell": Player.NO_CELL, "item": item, "count": held[item]})
	return out


## The crate or silo anchored at `cell`, null when there is none (any more).
func _storage_at(cell: Vector2i) -> Building:
	var b := player.world.building_at(cell) if cell != Player.NO_CELL else null
	return b if b != null and b.cell == cell and Logistics.BUILD_STORAGE_IDS.has(b.id) else null


## Returns shares to the storage they came from, and what does not fit there to the player.
## {given: the shares as they actually landed, lost: true when the player had no room either}.
func give_back(shares: Array[Dictionary]) -> Dictionary:
	var given: Array[Dictionary] = []
	var lost := false
	for share in shares:
		var left: int = share.count
		var store := _storage_at(share.cell)
		if store != null:
			var spill := store.storage.add(share.item, left)
			if spill < left:
				given.append({"cell": share.cell, "item": share.item, "count": left - spill})
			left = spill
		if left > 0:
			var spill := player.inventory.add(share.item, left)
			if spill < left:
				given.append({"cell": Player.NO_CELL, "item": share.item, "count": left - spill})
			lost = lost or spill > 0
	return {"given": given, "lost": lost}


## Takes refunded shares again, the player covering what a storage no longer holds. All or nothing:
## returns "" when done, else why not.
func reclaim(shares: Array[Dictionary]) -> String:
	var from_player := {}  # item -> count
	var from_storage: Array[Dictionary] = []
	for share in shares:
		var store := _storage_at(share.cell)
		var taken := mini(share.count, store.storage.count(share.item)) if store != null else 0
		if taken > 0:
			from_storage.append({"inventory": store.storage, "item": share.item, "count": taken})
		if share.count > taken:
			from_player[share.item] = from_player.get(share.item, 0) + share.count - taken
	for item: String in from_player:
		if player.inventory.count(item) < from_player[item]:
			return "Need %d more %s" % [from_player[item] - player.inventory.count(item), Items.item_name(item)]
	for t in from_storage:
		(t.inventory as Inventory).remove(t.item, t.count)
	for item: String in from_player:
		player.inventory.remove(item, from_player[item])
	return ""
