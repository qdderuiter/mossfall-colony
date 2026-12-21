class_name SpikeColony
## THROWAWAY (#522): the colony sizes the online co-op spike measures, built on a running main scene.

const SEED := 42
const PANTRY := 10
## Building id -> count. "small" is ProductionSim.MID_BASE plus homes; "typical" is about the buildings
## PlaytestSim's spire run ends with; "large" fills up to ProductionSim.LOGISTICS_BUILDINGS (150).
const SIZES := {
	"small": {"drill": 2, "shore_pump": 1, "smelter": 2, "refinery": 1, "fabricator": 1, "drone_hub": 2, "solar": 4, "battery": 2,
		"burner_gen": 1, "crate": 1, "habitat": 1},
	"typical": {"drill": 5, "shore_pump": 1, "smelter": 3, "refinery": 1, "fabricator": 1, "drone_hub": 3, "solar": 8, "battery": 4,
		"burner_gen": 1, "crate": 4, "silo": 1, "habitat": 3, "grow_dome": 1, "wind_turbine": 1},
	"large": {"drill": 16, "shore_pump": 4, "smelter": 14, "refinery": 4, "fabricator": 4, "drone_hub": 8, "solar": 40, "battery": 16,
		"burner_gen": 4, "crate": 18, "silo": 5, "habitat": 10, "grow_dome": 2, "wind_turbine": 2},
}
const RECIPES := {"smelter": "iron_plate"}


static func new_main(tree_parent: Node) -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = SEED
	tree_parent.add_child(main)
	return main


static func build(main: Node, size: String) -> Dictionary:
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	world.power.legacy_shared_grid = true
	world.power.defer = true  # it would drop the shared grid otherwise and rebuild after every building
	var iron: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron":
			iron.append(c)
	var spawn := world.gen.spawn_cell
	iron.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(spawn) < b.distance_squared_to(spawn))
	var centre := iron[0]
	var placed := {}
	var wanted: Dictionary = SIZES[size]
	var left := wanted.duplicate()
	while not left.is_empty():  # one of each kind per round, so hubs, drills and smelters end up mixed
		for id: String in left.keys():
			var at := Vector2i(-1, -1)
			if id == "drill":
				for c in iron:
					if world.placement_error("drill", c) == "":
						at = c
						break
			else:
				at = _near(world, id, centre)
			if at.x >= 0:
				var b := world.place_building(id, at)
				placed[id] = int(placed.get(id, 0)) + 1
				_stock(b)
			left[id] -= 1
			if left[id] <= 0:
				left.erase(id)
	world.power.defer = false
	world.power.rebuild(world.buildings.values())
	for b: Building in world.buildings.values():
		if b is Habitat:
			(b as Habitat).pantry = PANTRY
			for i in (b as Habitat).beds():
				world.colony.spawn_settler(b)
	return placed


static func _stock(b: Building) -> void:
	if b is Machine and RECIPES.has(b.id):
		(b as Machine).set_recipe(RECIPES[b.id])
	elif b is Machine:
		(b as Machine).set_recipe((b as Machine).available_recipes()[0])
	if b is BurnerGen:
		b.deliver("coal", BurnerGen.MAX_FUEL)


static func _near(world: World, id: String, near: Vector2i) -> Vector2i:
	for r in range(0, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and world.placement_error(id, near + Vector2i(dx, dy)) == "":
					return near + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## The nearest iron deposit with two open cells to its right: a player put there and walking left ends up mining it.
static func mining_spot(world: World) -> Vector2i:
	var spawn := world.gen.spawn_cell
	var best := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		var open := true
		for i in [1, 2, 3]:
			var n: Vector2i = c + Vector2i(i, 0)
			open = open and world.gen.is_walkable(n) and not world.gen.deposits.has(n) and world.building_at(n) == null
		if open and not Items.is_tree(world.gen.deposits[c].type) and (best.x < 0 or c.distance_squared_to(spawn) < best.distance_squared_to(spawn)):
			best = c
	return best


static func drones(world: World) -> Array[Drone]:
	var out: Array[Drone] = []
	for b: Building in world.buildings.values():
		if b is DroneHub:
			for d: Drone in (b as DroneHub).drones:
				out.append(d)
	return out
