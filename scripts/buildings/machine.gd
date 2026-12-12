class_name Machine
extends Building
## Base for buildings that run recipes (smelter, refinery, fabricator). The recipe group comes
## from `Buildings.machine_of(id)`. Inputs wait in a buffer; finished goods go to `storage`.
## Runs at the colony's power ratio and pauses when short of input or when the output is full.

const INPUT_CAP_MIN := 10  # items of one input kept in the buffer
const INPUT_CAP_BATCHES := 5  # or this many batches' worth, whichever is more
const OUTPUT_SLOTS := 2
const OUTPUT_MAX := 50  # of one output item before the machine stops

var recipe := ""
var inputs := {}  # item -> count waiting in the buffer
var progress := 0.0  # game seconds into the current batch
var made := 0  # batches finished, for tests and stats


func _on_setup() -> void:
	storage = Inventory.new(OUTPUT_SLOTS)
	box_height = 40.0
	var list := Recipes.for_machine(machine_type())
	if recipe == "" and not list.is_empty():
		recipe = list[0]


func _save_fields() -> Dictionary:
	return {"recipe": recipe, "inputs": inputs.duplicate(), "progress": progress, "made": made}


func _load_fields(d: Dictionary) -> void:
	recipe = d.get("recipe", recipe)
	inputs = Building.counts_from(d.get("inputs", {}))
	progress = float(d.get("progress", 0.0))
	made = int(d.get("made", 0))


func can_be_tended() -> bool:
	return true


func machine_type() -> String:
	return Buildings.machine_of(id)


func _recipe() -> Dictionary:
	return Recipes.RECIPES.get(recipe, {})


func input_cap(item: String) -> int:
	var need: int = _recipe().get("in", {}).get(item, 0)
	return maxi(INPUT_CAP_MIN, need * INPUT_CAP_BATCHES)


## Asks for inputs once the buffer runs below half, then for enough to fill it.
func wants() -> Dictionary:
	var out := {}
	for item: String in _recipe().get("in", {}):
		var have: int = inputs.get(item, 0)
		if have * 2 < input_cap(item):
			out[item] = input_cap(item) - have
	return out


func status_text() -> String:
	return status()


func has_inputs() -> bool:
	var r := _recipe()
	if r.is_empty():
		return false
	for item: String in r["in"]:
		if inputs.get(item, 0) < r["in"][item]:
			return false
	return true


func output_has_room() -> bool:
	var r := _recipe()
	if r.is_empty():
		return false
	for item: String in r.out:
		if storage.count(item) >= OUTPUT_MAX or not storage.can_add(item):
			return false
	return true


func working() -> bool:
	return has_inputs() and output_has_room()


## Short reason the machine is idle, "" when it is running.
func status() -> String:
	if recipe == "":
		return "No recipe"
	if not has_inputs():
		return "No input"
	if not output_has_room():
		return "Output full"
	if world and world.power.ratio < 0.99:
		return "Low power"
	return ""


func _tick(dt: float) -> void:
	if not working():
		progress = 0.0
		return
	progress += dt * power_ratio() * zone_mult * tend_mult()
	var time: float = _recipe().time
	if progress < time:
		return
	progress -= time
	var r := _recipe()
	for item: String in r["in"]:
		inputs[item] -= r["in"][item]
	for item: String in r.out:
		storage.add(item, r.out[item])
		if world:
			world.note_item(item)
			world.item_made.emit(item, r.out[item])
	made += 1


## Picks a recipe. Buffered inputs go back to `player` (or stay in the buffer when it is full).
func set_recipe(new_recipe: String, player: Player = null) -> void:
	if new_recipe == recipe or not Recipes.RECIPES.has(new_recipe):
		return
	if Recipes.RECIPES[new_recipe].machine != machine_type():
		return
	if player:
		for item: String in inputs.keys():
			var left := player.inventory.add(item, inputs[item])
			inputs[item] = left
			if left == 0:
				inputs.erase(item)
	recipe = new_recipe
	progress = 0.0


## Recipes this machine could run right now (unlocked ones), in table order.
func available_recipes() -> Array[String]:
	var out: Array[String] = []
	for r in Recipes.for_machine(machine_type()):
		if world == null or Recipes.is_unlocked(r, world.seen_items):
			out.append(r)
	return out


func accepts_delivery(item: String) -> bool:
	return _recipe().get("in", {}).has(item) and inputs.get(item, 0) < input_cap(item)


func deliver(item: String, amount: int) -> int:
	if not accepts_delivery(item):
		return amount
	var put: int = mini(amount, input_cap(item) - inputs.get(item, 0))
	inputs[item] = inputs.get(item, 0) + put
	return amount - put


## Loads what the player carries that the recipe needs and collects finished goods.
## Returns "" when there was nothing to do, so the caller can open the machine panel.
func interact(player: Player) -> String:
	var msgs: PackedStringArray = []
	for s in storage.to_dict():
		if s == null:
			continue
		var left := player.inventory.add(s.id, s.count)
		if s.count > left:
			storage.remove(s.id, s.count - left)
			msgs.append("Took %d %s" % [s.count - left, Items.item_name(s.id)])
	for item: String in _recipe().get("in", {}):
		var n: int = mini(player.inventory.count(item), input_cap(item) - inputs.get(item, 0))
		if n > 0:
			inputs[item] = inputs.get(item, 0) + player.inventory.remove(item, n)
			msgs.append("Loaded %d %s" % [n, Items.item_name(item)])
	return " / ".join(msgs)


func info_text() -> String:
	var parts: PackedStringArray = []
	for item: String in _recipe().get("in", {}):
		parts.append("%d/%d %s" % [inputs.get(item, 0), _recipe()["in"][item], Items.item_name(item)])
	var s := "%s: %s" % [display_name(), Recipes.recipe_name(recipe) if recipe != "" else "no recipe"]
	if not parts.is_empty():
		s += "  (in: %s)" % ", ".join(parts)
	s += "  out: " + storage_text()
	var why := status()
	if tended_text() != "":
		s += "  [%s]" % tended_text()
	var bonus := bonus_text()
	if bonus != "":
		s += "  (%s)" % bonus
	return s + ("  [%s]" % why if why != "" else "")


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 48, 30)
	var glow := Color(0.5, 0.9, 1.0) if working() else Color(0.2, 0.25, 0.28)
	draw_rect(Rect2(-10, -8, 20, 10), glow)
