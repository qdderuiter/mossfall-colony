class_name GardenPlot
extends Building
## A 2x2 bed for one crop (see `Crops`): use to plant a seed, use again to harvest when it is ripe.
## Farmer settlers do both from the colony's stores. Art is a stopgap built in code (framed soil and
## plants that change with the stage) until the garden models are in.

const STAGE_EMPTY := ""
const STAGE_SEED := "seed"
const STAGE_SPROUT := "sprout"
const STAGE_RIPE := "ripe"
const SPROUT_FROM := 0.4  # share of the growth days after which the seed shows as a sprout
const CROP_NODE := "Crop"

const WOOD := Color(0.55, 0.38, 0.24)
const SOIL := Color(0.24, 0.16, 0.12)
const SEED_MOUND := Color(0.86, 0.76, 0.52)
const LEAF := Color(0.38, 0.78, 0.34)
const BED_M := 2.6  # outer width of the bed; the footprint is 2 cells of 1.47 m
const FRAME_W_M := 0.14
const FRAME_H_M := 0.2
const SOIL_H_M := 0.12
const PLANT_ROWS := 3  # plants per side of the bed
const PLANT_GAP_M := 0.75

var crop := ""  # id in Crops.CROPS, "" while the bed is empty
var growth := 0.0  # game days of growth so far, weather and zone bonuses included
var choice := "moss_berry"  # the crop planted last or picked with Q; planting tries it first
var _plants: Node3D  # the stopgap model's plant holder, null without a 3D view
var _shown := STAGE_EMPTY


func _on_setup() -> void:
	box_height = 8.0


func _tick(dt: float) -> void:
	if crop == "" or is_ripe():
		return
	var rate := Crops.growth_rate(zone_mult, Weather.intensity_now("jungle_bloom"), Weather.intensity_now("rain"), Weather.storm_now())
	growth += dt / GameClock.DAY_LENGTH * rate
	_show_stage()


func days_needed() -> float:
	return Crops.CROPS[crop].days if crop != "" else 0.0


func is_ripe() -> bool:
	return crop != "" and growth >= days_needed()


func stage() -> String:
	if crop == "":
		return STAGE_EMPTY
	if is_ripe():
		return STAGE_RIPE
	return STAGE_SPROUT if growth >= days_needed() * SPROUT_FROM else STAGE_SEED


## Takes one seed from the first of `sources` that has it and sows it. False when none has a seed.
func plant_from(sources: Array[Inventory]) -> bool:
	if crop != "":
		return false
	var id := Crops.plantable(choice, sources)
	if id == "":
		return false
	Inventory.take_across(sources, {Crops.CROPS[id].seed: 1})
	crop = id
	choice = id
	growth = 0.0
	_show_stage()
	return true


## Empties a ripe bed and returns what it gave, seed included ({} when nothing is ripe).
## The caller puts the items somewhere.
func harvest() -> Dictionary:
	if not is_ripe():
		return {}
	var row: Dictionary = Crops.CROPS[crop]
	var out: Dictionary = row.yield.duplicate()
	out[row.seed] = Crops.SEEDS_PER_HARVEST
	crop = ""
	growth = 0.0
	_show_stage()
	for item: String in out:
		world.note_item(item)
	world.goal_event.emit("harvest", 1)
	return out


## Is there something for a farmer to do: a ripe crop, or an empty bed and a seed in storage?
func has_work() -> bool:
	return is_ripe() or (crop == "" and Crops.plantable(choice, _stores()) != "")


## The farmer's turn at the bed: harvest into the colony's stores, or sow from them.
func farm() -> void:
	if is_ripe():
		world.give_items(harvest())
	else:
		plant_from(_stores())


func _stores() -> Array[Inventory]:
	var out: Array[Inventory] = []
	for b: Building in world.buildings.values():
		if b.is_storage() and b.storage != null:
			out.append(b.storage)
	return out


func can_be_tended() -> bool:
	return true


## A planted seed comes back with the refund when the plot is removed or undone.
func build_cost() -> Dictionary:
	var cost := super.build_cost()
	if crop != "":
		var seed_item: String = Crops.CROPS[crop].seed
		cost[seed_item] = int(cost.get(seed_item, 0)) + 1
	return cost


func interact(player: Player) -> String:
	if is_ripe():
		var out := harvest()
		var overflow := {}
		for item: String in out:
			var left := player.inventory.add(item, out[item])
			if left > 0:
				overflow[item] = left
		world.give_items(overflow)
		return "Harvested " + Buildings.list_text(out)
	if crop != "":
		return info_text()
	var sources: Array[Inventory] = [player.inventory]
	if not plant_from(sources):
		return "No seeds. Picking wild plants gives them"
	return "Planted %s" % Crops.CROPS[crop].name.to_lower()


## Q steps through the crops an empty bed will try to plant.
func prev_interact(_player: Player) -> String:
	if crop != "":
		return ""
	var ids: Array = Crops.CROPS.keys()
	choice = ids[(ids.find(choice) + 1) % ids.size()]
	return "Next planting: %s" % Crops.CROPS[choice].name.to_lower()


func use_hint(player: Player) -> String:
	if is_ripe():
		return "Space: harvest"
	if crop != "":
		return ""
	var sources: Array[Inventory] = [player.inventory]
	var id := Crops.plantable(choice, sources)
	if id == "":
		return "Needs a seed (pick wild plants)"
	return "Space: plant %s%sQ: other seed" % [Crops.CROPS[id].name.to_lower(), HINT_SEPARATOR]


func info_text() -> String:
	if crop == "":
		return "Garden plot: empty"
	var progress := "ripe" if is_ripe() else "%s, %.1f of %d days" % [stage(), growth, int(days_needed())]
	return "Garden plot: %s, %s" % [Crops.CROPS[crop].name.to_lower(), progress]


func _save_fields() -> Dictionary:
	return {"crop": crop, "growth": growth, "choice": choice}


func _load_fields(d: Dictionary) -> void:
	crop = str(d.get("crop", ""))
	if not Crops.CROPS.has(crop):
		crop = ""
	growth = float(d.get("growth", 0.0))
	choice = str(d.get("choice", choice))
	_show_stage()


func stopgap_model() -> Node3D:
	var root := Node3D.new()
	_box(root, SOIL, Vector3(BED_M, SOIL_H_M, BED_M), Vector3(0, SOIL_H_M / 2.0, 0))
	var edge := (BED_M - FRAME_W_M) / 2.0
	for side: float in [-1.0, 1.0]:
		_box(root, WOOD, Vector3(BED_M, FRAME_H_M, FRAME_W_M), Vector3(0, FRAME_H_M / 2.0, side * edge))
		_box(root, WOOD, Vector3(FRAME_W_M, FRAME_H_M, BED_M), Vector3(side * edge, FRAME_H_M / 2.0, 0))
	_plants = Node3D.new()
	_plants.name = CROP_NODE
	root.add_child(_plants)
	_shown = STAGE_EMPTY
	_show_stage()
	return root


## Rebuilds the plants when the stage (or the crop) changed: pale mounds, green shoots, then bushes
## carrying fruit in the crop's colour.
func _show_stage() -> void:
	var key := stage() + ":" + crop
	if not is_instance_valid(_plants) or key == _shown:
		return
	_shown = key
	for old in _plants.get_children():
		_plants.remove_child(old)
		old.queue_free()
	var now := stage()
	if now == STAGE_EMPTY:
		return
	for i in PLANT_ROWS * PLANT_ROWS:
		var offset := Vector2(i % PLANT_ROWS, i / PLANT_ROWS) - Vector2.ONE * (PLANT_ROWS - 1) / 2.0
		var at := Vector3(offset.x * PLANT_GAP_M, SOIL_H_M, offset.y * PLANT_GAP_M)
		match now:
			STAGE_SEED:
				_ball(_plants, SEED_MOUND, 0.1, 0.1, at + Vector3(0, 0.03, 0))
			STAGE_SPROUT:
				_cone(_plants, LEAF, 0.16, 0.4, at + Vector3(0, 0.2, 0))
			STAGE_RIPE:
				_ball(_plants, LEAF.darkened(0.2), 0.3, 0.5, at + Vector3(0, 0.25, 0))
				_ball(_plants, Items.item_color(crop), 0.17, 0.34, at + Vector3(0, 0.6, 0))


func _box(root: Node3D, color: Color, size_m: Vector3, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size_m
	_part(root, mesh, color, at)


func _ball(root: Node3D, color: Color, radius: float, height: float, at: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	_part(root, mesh, color, at)


func _cone(root: Node3D, color: Color, radius: float, height: float, at: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	_part(root, mesh, color, at)


func _part(root: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	root.add_child(mi)


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, size.x * World.TILE - 16, size.y * World.TILE - 24)
