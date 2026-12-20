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


## Normalized progress (0..1) of the current recipe batch for HUD progress rings (#497).
func progress_ratio() -> float:
	if recipe == "" or not Recipes.RECIPES.has(recipe):
		return 0.0
	var total := float(Recipes.RECIPES[recipe].get("time", 0.0))
	if total <= 0.0:
		return 0.0
	return clampf(progress / total, 0.0, 1.0)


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


## Operating state for status lamps and indicators.
func status_state() -> State:
	# link_text() is non-empty (NO_LINK_TEXT) only when a power user is unlinked.
	# `world and` skips only the power_ratio() grid lookup; link_text() still needs a world.
	if link_text() != "" or (world and power_ratio() <= 0.0):
		return State.NO_POWER
	if recipe == "":
		return State.IDLE
	if not has_inputs():
		return State.NO_INPUT
	if not output_has_room():
		return State.OUTPUT_FULL
	return State.RUNNING


func can_request() -> bool:
	return true


func request_have(item: String) -> int:
	return inputs.get(item, 0)


func request_candidates() -> Array[String]:
	var out: Array[String] = []
	for item: String in _recipe().get("in", {}):
		out.append(item)
	return out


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
	if link_text() != "":
		return link_text()
	if recipe == "":
		return "No recipe"
	if not has_inputs():
		return "No input"
	if not output_has_room():
		return "Output full"
	if world and power_ratio() < 0.99:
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
		if world and world.stats:
			world.stats.record_used(item, r["in"][item])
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


## Only a recipe that runs on water takes it (`deliver` turns everything else down).
func rain_refill(amount: int) -> void:
	deliver("water", amount)


## Collects finished goods. Returns "" when nothing was taken, so the caller can open the machine panel.
func interact(player: Player) -> String:
	var msgs: PackedStringArray = []
	for stack in storage.stacks():
		if stack == null:
			continue
		var moved := storage.transfer_to(player.inventory, stack.id, stack.count)
		if moved > 0:
			msgs.append("Took %d %s" % [moved, Items.item_name(stack.id)])
	return " / ".join(msgs)


## Loads the recipe's inputs, carried first, then from crates and silos.
func load_interact(player: Player) -> String:
	var msgs: PackedStringArray = []
	var sources := player.stock_sources(cells())
	for item in _loadable(sources):
		var n: int = mini(Inventory.total_in(sources, item), input_cap(item) - inputs.get(item, 0))
		Inventory.take_across(sources, {item: n})
		inputs[item] = inputs.get(item, 0) + n
		msgs.append("Loaded %d %s" % [n, Items.item_name(item)])
	return " / ".join(msgs) if not msgs.is_empty() else "Nothing to load"


## Recipe inputs held by `sources` that the buffer still has room for.
func _loadable(sources: Array[Inventory]) -> Array[String]:
	var out: Array[String] = []
	for item: String in _recipe().get("in", {}):
		if Inventory.total_in(sources, item) > 0 and inputs.get(item, 0) < input_cap(item):
			out.append(item)
	return out


## Tag text: what Space takes and what the load key puts in, else what Space opens.
func use_hint(player: Player) -> String:
	var goods: PackedStringArray = []
	for stack in storage.stacks():
		if stack != null:
			goods.append("%d %s" % [stack.count, Items.item_name(stack.id).to_lower()])
	var parts: PackedStringArray = []
	if not goods.is_empty():
		parts.append("Space: take %s" % ", ".join(goods))
	var loads := _loadable(player.stock_sources(cells())).map(func(item: String) -> String: return Items.item_name(item).to_lower())
	if not loads.is_empty():
		parts.append("%s: load %s" % [LOAD_HINT_KEY, ", ".join(loads)])
		if goods.is_empty():
			parts.append("Space: pick a recipe")
	if not parts.is_empty():
		return HINT_SEPARATOR.join(parts)
	var out := ""
	if world and not world.buildings.is_empty() and _hub_in_range():
		out = ". Drones move output to a crate or the pod"
	if not has_inputs():
		var need: PackedStringArray = []
		for item: String in _recipe().get("in", {}):
			if inputs.get(item, 0) < _recipe().get("in", {})[item]:
				need.append(Items.item_name(item).to_lower())
		return "Needs %s. Space picks a recipe" % " and ".join(need) + out if not need.is_empty() else "Space: pick a recipe"
	return "Space: pick a recipe (Esc closes)" + out


func _hub_in_range() -> bool:
	for b: Building in world.buildings.values():
		if b is DroneHub and b.in_range(self):
			return true
	return false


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
	if not request.is_empty():
		s += "  [%s]" % request_text()
	return s + ("  [%s]" % why if why != "" else "")
