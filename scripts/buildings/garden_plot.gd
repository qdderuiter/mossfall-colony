class_name GardenPlot
extends Building
## A 2x2 bed for one crop (see `Crops`): use to plant a seed, use again to harvest when it is ripe.
## Farmer settlers do both from the colony's stores. The bed is the building's model; the plants are a
## MultiMesh that plots with the same crop and stage share.

const STAGE_EMPTY := ""
const STAGE_SEED := "seed"
const STAGE_SPROUT := "sprout"
const STAGE_RIPE := "ripe"
const SPROUT_FROM := 0.4  # share of the growth days after which the seed shows as a sprout
const CROP_NODE := "Crop"

const CROP_MODEL := "res://assets/models/crops/crop_%s.glb"  # filled with "<crop id>_<stage>"
const SOIL_TOP_M := 0.14  # SOIL_TOP in tools/blender/garden_models.py
const PLANT_ROWS := 3  # plants per side of the bed
const PLANT_GAP_M := 0.75  # ROW_GAP in tools/blender/garden_models.py

var crop := ""  # id in Crops.CROPS, "" while the bed is empty
var growth := 0.0  # game days of growth so far, weather and zone bonuses included
var choice := "moss_berry"  # the crop planted last or picked with Q; planting tries it first
var _plants: MultiMeshInstance3D  # null without a 3D view
var _shown := STAGE_EMPTY  # "<crop id>_<stage>" of the plants on show
static var _rows_by_key: Dictionary[String, MultiMesh] = {}  # filled by `_plant_rows`


func _tick(dt: float) -> void:
	if crop == "" or is_ripe():
		return
	var rate := Crops.growth_rate(zone_mult, Weather.intensity_now("jungle_bloom"), Weather.intensity_now("rain"), Weather.slowing_storm_now(), Seasons.grow_mult_now()) * Charter.rate_in(world, Charter.GARDEN)
	growth += dt / GameClock.day_seconds() * rate
	_show_stage()


func _run_clocks(dt: float) -> void:
	_tick(dt)  # growing is all a tick does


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
## The caller puts the items somewhere. `extra` is added to each crop item (not the seed).
func harvest(extra := 0) -> Dictionary:
	if not is_ripe():
		return {}
	var row: Dictionary = Crops.CROPS[crop]
	var out: Dictionary = row.yield.duplicate()
	for item: String in out:
		out[item] += extra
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
		var out := harvest(int(player.perk("green_hands", 0.0)))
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
		return InputSetup.with_keys("{use}: harvest")
	if crop != "":
		return ""
	var sources: Array[Inventory] = [player.inventory]
	var id := Crops.plantable(choice, sources)
	if id == "":
		return "Needs a seed (pick wild plants)"
	return InputSetup.with_keys("{use}: plant %s%s{prev}: other seed" % [Crops.CROPS[id].name.to_lower(), HINT_SEPARATOR])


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


## Adds the plants to `bed`, this plot's model in the 3D view, and keeps them on the current stage.
func attach_plants(bed: Node3D) -> void:
	_plants = MultiMeshInstance3D.new()
	_plants.name = CROP_NODE
	bed.add_child(_plants)
	_shown = STAGE_EMPTY
	_show_stage()


## Swaps the plants when the stage (or the crop) changed.
func _show_stage() -> void:
	var key := "" if crop == "" else "%s_%s" % [crop, stage()]
	if not is_instance_valid(_plants) or key == _shown:
		return
	_shown = key
	_plants.multimesh = null if key == "" else _plant_rows(key)


## The nine plants of one crop and stage ("sun_bean_ripe"), built once and shared by every plot.
static func _plant_rows(key: String) -> MultiMesh:
	if _rows_by_key.has(key):
		return _rows_by_key[key]
	var model := ModelLoader.instance(CROP_MODEL % key)
	var rows := MultiMesh.new()
	rows.transform_format = MultiMesh.TRANSFORM_3D
	rows.mesh = ModelLoader.mesh_instances(model)[0].mesh  # each crop model is one mesh
	model.free()
	rows.instance_count = PLANT_ROWS * PLANT_ROWS
	for i in rows.instance_count:
		var offset := Vector2(i % PLANT_ROWS, i / PLANT_ROWS) - Vector2.ONE * (PLANT_ROWS - 1) / 2.0
		var at := Vector3(offset.x * PLANT_GAP_M, SOIL_TOP_M, offset.y * PLANT_GAP_M)
		rows.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	_rows_by_key[key] = rows
	return rows
