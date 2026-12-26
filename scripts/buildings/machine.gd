class_name Machine
extends Building
## Base for buildings that run recipes (smelter, refinery, fabricator). The recipe group comes
## from `Buildings.machine_of(id)`. Inputs wait in a buffer; finished goods go to `storage`.
## Runs at the colony's power ratio and pauses when short of input or when the output is full.

const INPUT_CAP_MIN := 10  # items of one input kept in the buffer
const INPUT_CAP_BATCHES := 5  # or this many batches' worth, whichever is more
const OUTPUT_SLOTS := 2
const OUTPUT_MAX := 50  # of one output item before the machine stops
const MAX_QUEUE := 3  # max queued recipes (#224)
const QUEUE_COUNT_MIN := 1
const QUEUE_COUNT_MAX := 99
const QUEUE_STARVE_SECONDS := 10.0  # move to next queued recipe if input missing this long
const TURN_FRAMES := 4  # a machine works once in this many frames, on all the time since its last turn
static var OVERDRIVE_SPEED: float:
	get:
		return Tuning.num("overdrive_speed")
static var OVERDRIVE_POWER: float:  # times the normal draw
	get:
		return Tuning.num("overdrive_power")
const SPARKLE_SECONDS := 20.0  # how long a sparkle waits for a tap (#878)
const BURST_SECONDS := 30.0  # how long the tap speeds the machine up
const BURST_SPEED := 2.0
const LOW_POWER_RATIO := 0.99  # below this the grid counts as short; just under 1 because the ratio is a rounded division
const NO_HUB := "Needs a Mk2 drone hub nearby"
const NO_OVERDRIVE := "Not enough power for overdrive"
const WAIT_MAX := 0.1  # real seconds; when frames are slow a machine works before its turn, so its steps stay short

static var _set_up := 0  # machines so far, to spread their turns evenly over the frames

var recipe := ""
var inputs := {}  # item -> count waiting in the buffer
var progress := 0.0  # game seconds into the current batch
var made := 0  # batches finished, for tests and stats
var queue: Array[Dictionary] = []  # [{"recipe": String, "count": int, "done": int}]
var _starve_timer := 0.0
var _queue_stopped := false
var crystal := ""  # the one tuning crystal slotted here (#243); "" when empty
var auto_restock := true  # a Mk2 drone hub in range may bring inputs (#617); Q toggles it
var overdrive := false  # faster for more power (#879); Shift+Q toggles it, a short grid turns it off
var sparkle_left := 0.0  # game seconds a sparkle still waits, 0 without one; MachineSparkle starts it
var burst_left := 0.0  # game seconds of double speed left
var _frame := 0  # counts up to TURN_FRAMES, then it is this machine's turn
var _waited := 0.0  # real seconds since its last turn
var _waited_dt := 0.0  # game seconds since its last turn
var _rng := RandomNumberGenerator.new()  # rolls the violet crystal's bonus; tests pin it with seed_rng


func _on_setup() -> void:
	_frame = _set_up % TURN_FRAMES
	_set_up += 1
	storage = Inventory.new(OUTPUT_SLOTS)
	_rng.randomize()
	var list := Recipes.for_machine(machine_type())
	if recipe == "" and not list.is_empty():
		recipe = list[0]


func _save_fields() -> Dictionary:
	return {
		"recipe": recipe,
		"inputs": inputs.duplicate(),
		"progress": progress,
		"made": made,
		"queue": queue.duplicate(true),
		"starve_timer": _starve_timer,
		"queue_stopped": _queue_stopped,
		"crystal": crystal,
		"auto_restock": auto_restock,
		"overdrive": overdrive,
		# Whole seconds, so a co-op client gets one update a second and not one per tick.
		"sparkle_left": ceilf(sparkle_left),
		"burst_left": ceilf(burst_left),
	}


func _load_fields(d: Dictionary) -> void:
	recipe = d.get("recipe", recipe)
	inputs = Building.counts_from(d.get("inputs", {}))
	progress = float(d.get("progress", 0.0))
	made = int(d.get("made", 0))
	queue.clear()
	var saved_q: Variant = d.get("queue", [])
	if saved_q is Array:
		for raw_entry in saved_q:
			if raw_entry is Dictionary and raw_entry.has("recipe"):
				var r_id := String(raw_entry.get("recipe", ""))
				if Recipes.RECIPES.has(r_id) and Recipes.RECIPES[r_id].machine == machine_type():
					queue.append({
						"recipe": r_id,
						"count": clampi(int(raw_entry.get("count", 1)), QUEUE_COUNT_MIN, QUEUE_COUNT_MAX),
						"done": maxi(0, int(raw_entry.get("done", 0))),
					})
	_starve_timer = maxf(0.0, float(d.get("starve_timer", 0.0)))
	_queue_stopped = bool(d.get("queue_stopped", false))
	# Saves from before #243 have no "crystal" key, so they load with an empty slot.
	var saved_crystal := String(d.get("crystal", ""))
	crystal = saved_crystal if saved_crystal in Items.TUNING_CRYSTALS else ""
	auto_restock = bool(d.get("auto_restock", true))  # saves from before #617 have no key
	overdrive = bool(d.get("overdrive", false))  # nor do those from before #879
	sparkle_left = clampf(float(d.get("sparkle_left", 0.0)), 0.0, SPARKLE_SECONDS)  # or #878
	burst_left = clampf(float(d.get("burst_left", 0.0)), 0.0, BURST_SECONDS)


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


## Power this machine draws at full speed: overdrive raises it (#879) and an azure or prism crystal cuts it (#243).
func power_use() -> float:
	var base := super() * (OVERDRIVE_POWER if overdrive else 1.0)
	return base * (1.0 - Items.CRYSTAL_POWER_CUT) if crystal in [Items.CRYSTAL_AZURE, Items.CRYSTAL_PRISM] else base


func _recipe() -> Dictionary:
	return Recipes.RECIPES.get(recipe, {})


## Input item -> how many the buffer holds of it: all that the queue still takes, or without a queue a few batches
## of the chosen recipe. The running batch counts, because its inputs leave the buffer when it is done.
func input_caps() -> Dictionary:
	var out := {}
	if queue.is_empty():
		var takes: Dictionary = _recipe().get("in", {})
		for item: String in takes:
			out[item] = maxi(INPUT_CAP_MIN, int(takes[item]) * INPUT_CAP_BATCHES)
	for entry in queue:
		var takes: Dictionary = Recipes.RECIPES[String(entry.recipe)]["in"]
		for item: String in takes:
			out[item] = int(out.get(item, 0)) + int(takes[item]) * _batches_left(entry)
	return out


func input_cap(item: String) -> int:
	return input_caps().get(item, 0)


## Asks for inputs once the buffer runs below half, then for enough to fill it. With a queue it asks for everything
## that is missing: half of a short queue can be less than one batch.
func wants() -> Dictionary:
	var out := {}
	var caps := input_caps()
	for item: String in caps:
		var have: int = inputs.get(item, 0)
		var cap: int = caps[item]
		if have * 2 < cap or (have < cap and not queue.is_empty()):
			out[item] = cap - have
	return out


## What one batch of the chosen recipe takes, {} without a recipe. With a queue also what its other recipes take; an
## item that several use counts as in the first of them.
func batch_inputs() -> Dictionary:
	if queue.is_empty():
		return _recipe().get("in", {})
	var out := {}
	for entry in queue:
		out.merge(Recipes.RECIPES[String(entry.recipe)]["in"])
	return out


## The level of `item` a Mk2 hub keeps this machine at: one batch on top of the buffer, which is the half-full mark
## below which `wants` asks. Iron ore for plates: 1 + 10 / 2 = 6, of at most 10.
## With a queue it is all that the queue still takes.
func restock_target(item: String) -> int:
	var cap := input_cap(item)
	if not queue.is_empty():
		return cap
	return mini(cap, int(batch_inputs().get(item, 0)) + cap / 2)


## The Mk2 hubs that reach this machine.
func _restock_hubs() -> Array[DroneHub]:
	var out: Array[DroneHub] = []
	for b: Building in world.buildings.values() if world != null else []:
		if b is DroneHub and (b as DroneHub).auto_restocks() and (b as DroneHub).in_range(self):
			out.append(b)
	return out


## Why no Mk2 hub can bring inputs now, NO_HUB when none reaches this machine; "" when one can.
func restock_problem() -> String:
	var why := NO_HUB
	for hub in _restock_hubs():
		why = world.logistics.restock_reason(hub, self)
		if why == "":
			break  # one hub that can stock it is enough
	return why


## "Auto-restock on", "off" or what is missing; "" when no Mk2 hub reaches this machine.
func restock_text() -> String:
	var why := restock_problem()
	if why == NO_HUB:
		return ""
	if not auto_restock:
		return "Auto-restock off"
	return "Auto-restock on" if why == "" else "Auto-restock: " + why


## Q: lets Mk2 drones bring inputs, or stops them.
func prev_interact(_player: Player) -> String:
	if _restock_hubs().is_empty():
		return ""
	auto_restock = not auto_restock
	return "%s: %s" % [display_name(), restock_text()]


## Shift+Q: overdrive on or off. Refused while the grid is short, since it would go off again at once.
func toggle_overdrive() -> String:
	if not overdrive and is_power_short():
		return NO_OVERDRIVE
	overdrive = not overdrive
	return "%s: overdrive %s" % [display_name(), "on" if overdrive else "off"]


## Shows the sparkle that a tap turns into a speed burst.
func start_sparkle() -> void:
	sparkle_left = SPARKLE_SECONDS


## Counts the sparkle and the burst down. A machine that stops loses its sparkle: only a running one shows it.
func _run_sparkle(dt: float) -> void:
	sparkle_left = maxf(sparkle_left - dt, 0.0) if status_state() == State.RUNNING else 0.0
	burst_left = maxf(burst_left - dt, 0.0)


func is_power_short() -> bool:
	return world != null and power_ratio() < LOW_POWER_RATIO


func status_text() -> String:
	return status()


## Operating state for status lamps and indicators.
func status_state() -> State:
	# link_text() is non-empty (NO_LINK_TEXT) only when a power user is unlinked.
	# `world and` skips only the power_ratio() grid lookup; link_text() still needs a world.
	if link_text() != "" or (world and power_ratio() <= 0.0):
		return State.NO_POWER
	if _queue_stopped:
		return State.IDLE
	if recipe == "":
		return State.IDLE
	if not has_inputs():
		return State.NO_INPUT
	if not output_has_room():
		return State.OUTPUT_FULL
	return State.RUNNING


func hums() -> bool:
	return status_state() == State.RUNNING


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
	return recipe != "" and missing_inputs().is_empty()


## The inputs that the buffer holds too few of for the next batch.
func missing_inputs() -> Array[String]:
	var out: Array[String] = []
	var takes: Dictionary = _recipe().get("in", {})
	for item: String in takes:
		if inputs.get(item, 0) < takes[item]:
			out.append(item)
	return out


func output_has_room() -> bool:
	var r := _recipe()
	if r.is_empty():
		return false
	for item: String in r.out:
		if storage.count(item) >= OUTPUT_MAX or not storage.can_add(item):
			return false
	return true


## The item that stops the machine: the one it misses, or its product when it is full. "" when neither does.
func stopped_item() -> String:
	match status_state():
		State.NO_INPUT:
			return missing_inputs()[0]
		State.OUTPUT_FULL:
			return _recipe().out.keys()[0]
	return ""


## What its warning sign shows: BOLT_SIGN without power, else the item that stops it, "" when it needs no sign.
func warning_sign() -> String:
	if status_state() == State.NO_POWER:
		return "" if is_done() else BOLT_SIGN
	return stopped_item()


## Game seconds to the next finished batch at the speed it has now, whole and from 1; 0 when it stands still.
func seconds_left() -> int:
	if status_state() != State.RUNNING:
		return 0
	return maxi(1, ceili((float(_recipe().time) - progress) / _work_rate()))


## Has it finished its queue, with nothing queued since?
func is_done() -> bool:
	return _queue_stopped


func working() -> bool:
	return not _queue_stopped and has_inputs() and output_has_room()


## Short reason the machine is idle, "" when it is running.
func status() -> String:
	if link_text() != "":
		return link_text()
	if _queue_stopped:
		return "Queue done"
	if recipe == "":
		return "No recipe"
	if not has_inputs():
		return "No input"
	if not output_has_room():
		return "Output full"
	if is_power_short():
		return "Low power"
	return ""


## A big colony runs hundreds of machines, so they take turns instead of all working in every frame.
func _process(delta: float) -> void:
	_waited += delta
	_waited_dt += GameClock.scaled(delta)
	_frame = (_frame + 1) % TURN_FRAMES
	if _frame != 0 and _waited < WAIT_MAX:
		return
	var since_last_turn := _waited_dt
	_waited = 0.0
	_waited_dt = 0.0
	_step(since_last_turn)


func _tick(dt: float) -> void:
	if overdrive and is_power_short():
		overdrive = false
	_run_sparkle(dt)
	if not queue.is_empty():
		var head_recipe: String = String(queue[0].recipe)
		if recipe != head_recipe:
			recipe = head_recipe
			progress = 0.0
		if not has_inputs():
			_starve_timer += dt
			progress = 0.0
			if _starve_timer >= QUEUE_STARVE_SECONDS and queue.size() > 1:
				var skipped: Dictionary = queue.pop_front()
				queue.append(skipped)
				recipe = String(queue[0].recipe)
				_starve_timer = 0.0
			return
		_starve_timer = 0.0
	if not working():
		progress = 0.0
		return
	progress += dt * _work_rate()
	var time: float = _recipe().time
	if progress < time:
		return
	progress -= time
	var r := _recipe()
	for item: String in r["in"]:
		inputs[item] -= r["in"][item]
		if world and world.stats:
			world.stats.record_used(item, r["in"][item])
	var extra := 1 if roll_bonus() else 0  # the violet crystal's bonus item, on top of each output
	for item: String in r.out:
		var amount: int = r.out[item] + extra
		storage.add(item, amount)
		if world:
			world.note_item(item)
			world.item_made.emit(item, amount)
	made += 1
	if not queue.is_empty():
		var head: Dictionary = queue[0]
		head.done = int(head.done) + 1
		if int(head.done) >= int(head.count):
			queue.pop_front()
			progress = 0.0
			_starve_timer = 0.0
			if not queue.is_empty():
				recipe = String(queue[0].recipe)
			else:
				_queue_stopped = true


## Seconds of recipe time done per game second.
func _work_rate() -> float:
	var boost := (OVERDRIVE_SPEED if overdrive else 1.0) * (BURST_SPEED if burst_left > 0.0 else 1.0)
	return power_ratio() * zone_mult * tend_mult() * crystal_speed_mult() * boost


func _run_clocks(dt: float) -> void:
	if status_state() == State.RUNNING:
		progress = minf(progress + dt * _work_rate(), float(_recipe().time))  # the host says when the batch is done


## Queues `count` (1..99) batches of `new_recipe`, or adds them to its entry when it is in the queue already. False when
## the queue holds MAX_QUEUE other recipes. A machine that runs nonstop on another recipe finishes its loaded batches
## first: they become the first entry.
func queue_recipe(new_recipe: String, count := 1) -> bool:
	if not Recipes.RECIPES.has(new_recipe):
		return false
	if Recipes.RECIPES[new_recipe].machine != machine_type():
		return false
	var add_n := clampi(count, QUEUE_COUNT_MIN, QUEUE_COUNT_MAX)
	for entry in queue:
		if String(entry.recipe) == new_recipe:
			_raise_count(entry, add_n)
			return true
	if queue.size() >= MAX_QUEUE:
		return false
	if queue.is_empty() and new_recipe != recipe:
		var loaded := 0 if _queue_stopped else _loaded_batches()
		if loaded > 0:
			queue.append({"recipe": recipe, "count": loaded, "done": 0})
		else:
			recipe = new_recipe
			progress = 0.0
	queue.append({"recipe": new_recipe, "count": add_n, "done": 0})
	_queue_stopped = false
	return true


## Why no batch of `new_recipe` can be queued, "" when one can.
func queue_problem(new_recipe: String) -> String:
	var queued := queued_batches(new_recipe)
	if queued >= QUEUE_COUNT_MAX:
		return "The queue holds %d of one recipe" % QUEUE_COUNT_MAX
	return "The queue holds %d recipes" % MAX_QUEUE if queued == 0 and queue.size() >= MAX_QUEUE else ""


## Adds batches to a queue entry, up to QUEUE_COUNT_MAX still to make. `count` has the same limit, so when the two
## don't fit under it together, `done` gives way.
func _raise_count(entry: Dictionary, add_n: int) -> void:
	var left := mini(QUEUE_COUNT_MAX, _batches_left(entry) + add_n)
	entry.count = mini(QUEUE_COUNT_MAX, int(entry.done) + left)
	entry.done = int(entry.count) - left


## Whole batches of the current recipe that the buffer holds, the running one included.
func _loaded_batches() -> int:
	var takes: Dictionary = _recipe().get("in", {})
	var out := QUEUE_COUNT_MAX if not takes.is_empty() else 0
	for item: String in takes:
		out = mini(out, int(inputs.get(item, 0)) / int(takes[item]))
	return out


## Everything inside, item -> count: the loaded materials, the items it made and the slotted crystal.
func held_items() -> Dictionary:
	var out := inputs.duplicate()
	for stack in storage.stacks():
		if stack != null:
			out[stack.id] = int(out.get(stack.id, 0)) + int(stack.count)
	if crystal != "":
		out[crystal] = int(out.get(crystal, 0)) + 1
	return out


## Batches of `of_recipe` that the queue still has to make.
func queued_batches(of_recipe: String) -> int:
	for entry in queue:
		if String(entry.recipe) == of_recipe:
			return _batches_left(entry)
	return 0


## Loaded items that nothing it makes now takes: they are left over from a recipe before.
func unused_inputs() -> Dictionary:
	var out := inputs.duplicate()
	for item: String in inputs:
		if inputs[item] == 0 or input_cap(item) > 0:
			out.erase(item)
	return out


## Is there a queue to empty or something left over to give back?
func can_clear() -> bool:
	return not queue.is_empty() or not unused_inputs().is_empty()


## Empties the queue; the machine goes on with its current recipe without a limit. What that recipe does not use goes
## back to `player`. Without a queue it only gives those items back.
func cancel_queue(player: Player = null) -> void:
	if not queue.is_empty():
		queue.clear()
		_starve_timer = 0.0
		_queue_stopped = false
	_return_inputs(player, _recipe().get("in", {}))


## Hands the buffered inputs to `player`, except the items in `keep`. What does not fit stays in the buffer.
func _return_inputs(player: Player, keep := {}) -> void:
	if player == null:
		return
	for item: String in inputs.keys():
		if keep.has(item):
			continue
		var left := player.inventory.add(item, int(inputs[item]))
		if left < int(inputs[item]):
			note_hand_work()
		inputs[item] = left
		if left == 0:
			inputs.erase(item)


func _batches_left(entry: Dictionary) -> int:
	return maxi(0, int(entry.count) - int(entry.done))


## Picks a recipe. Clears any active queue so `_tick` will not revert the player's choice.
## Buffered inputs go back to `player` (or stay in the buffer when it is full).
func set_recipe(new_recipe: String, player: Player = null) -> void:
	if new_recipe == recipe or not Recipes.RECIPES.has(new_recipe):
		return
	if Recipes.RECIPES[new_recipe].machine != machine_type():
		return
	queue.clear()
	_starve_timer = 0.0
	_queue_stopped = false
	_return_inputs(player)
	recipe = new_recipe
	progress = 0.0


## Puts one tuning crystal from `source` into the empty slot (#243). Refused when the slot is taken,
## the item is not a crystal, or `source` has none. Only one crystal fits, so the rest stay in `source`.
func slot_crystal(item: String, source: Inventory) -> bool:
	if crystal != "" or not item in Items.TUNING_CRYSTALS or source.count(item) < 1:
		return false
	source.remove(item, 1)
	crystal = item
	note_hand_work()
	if world != null:
		world.goal_event.emit("machine_tuned", 1)
	return true


## Takes the slotted crystal back into `dest`. It stays slotted when `dest` has no room, since
## Inventory.add(id, 1) either takes the crystal whole or leaves it. Returns the id taken, "" if none.
func remove_crystal(dest: Inventory) -> String:
	if crystal == "" or dest.add(crystal, 1) != 0:
		return ""
	var taken := crystal
	crystal = ""
	note_hand_work()
	return taken


## Speed multiplier from the slotted crystal: amber and prism add CRYSTAL_SPEED_BONUS, anything else 1.
func crystal_speed_mult() -> float:
	return (1.0 + Items.CRYSTAL_SPEED_BONUS) if crystal in [Items.CRYSTAL_AMBER, Items.CRYSTAL_PRISM] else 1.0


## Chance that a finished batch yields one extra item: violet gives CRYSTAL_BONUS_CHANCE, else 0.
func bonus_chance() -> float:
	return Items.CRYSTAL_BONUS_CHANCE if crystal == Items.CRYSTAL_VIOLET else 0.0


## Rolls the bonus for one finished batch. Draws from the RNG only when a violet crystal is slotted,
## so machines without one keep the same random sequence as before #243.
func roll_bonus() -> bool:
	var chance := bonus_chance()
	return chance > 0.0 and _rng.randf() < chance


## Fixes the bonus rolls from now on, so tests get the same sequence on every run.
func seed_rng(value: int) -> void:
	_rng.seed = value


## Recipes this machine could run right now (unlocked ones), in table order.
func available_recipes() -> Array[String]:
	var out: Array[String] = []
	for r in Recipes.for_machine(machine_type()):
		if world == null or Recipes.is_unlocked(r, world.seen_items):
			out.append(r)
	return out


func accepts_delivery(item: String) -> bool:
	return inputs.get(item, 0) < input_cap(item)


func deliver(item: String, amount: int) -> int:
	if not accepts_delivery(item):
		return amount
	var put: int = mini(amount, input_cap(item) - inputs.get(item, 0))
	inputs[item] = inputs.get(item, 0) + put
	return amount - put


## Only a recipe that runs on water takes it (`deliver` turns everything else down).
func rain_refill(amount: int) -> void:
	deliver("water", amount)


## Taps a sparkle and collects finished goods. Returns "" when there was neither, so the caller can open the panel.
func interact(player: Player) -> String:
	return " / ".join(Array([tap_sparkle(), take_output(player)]).filter(func(text: String) -> bool: return text != ""))


## Turns a waiting sparkle into double speed. Says so, "" without a sparkle.
func tap_sparkle() -> String:
	if sparkle_left <= 0.0:
		return ""
	sparkle_left = 0.0
	burst_left = BURST_SECONDS
	return "%s: double speed for %d s" % [display_name(), roundi(BURST_SECONDS)]


## Hands the finished goods to `player`. Says what it took, "" when there was nothing or no room for it.
func take_output(player: Player) -> String:
	var msgs: PackedStringArray = []
	for stack in storage.stacks():
		if stack == null:
			continue
		var moved := storage.transfer_to(player.inventory, stack.id, stack.count)
		if moved > 0:
			msgs.append("Took %d %s" % [moved, Items.item_name(stack.id)])
			note_hand_work()
	return " / ".join(msgs)


## Loads the inputs of the recipe, or of the whole queue, carried first, then from crates and silos. What goes in by hand
## starts a machine whose queue is done again, on its current recipe.
func load_interact(player: Player) -> String:
	var msgs: PackedStringArray = []
	var sources := player.stock_sources(cells())
	for item in _loadable(sources):
		var n: int = mini(Inventory.total_in(sources, item), input_cap(item) - inputs.get(item, 0))
		Inventory.take_across(sources, {item: n})
		inputs[item] = inputs.get(item, 0) + n
		msgs.append("Loaded %d %s" % [n, Items.item_name(item)])
		note_hand_work()
	if msgs.is_empty():
		return load_problem(player)
	_queue_stopped = false
	return " / ".join(msgs)


## What the load key would put in now: inputs `player` carries or has in storage, as far as there is room.
func loadable(player: Player) -> Array[String]:
	return _loadable(player.count_sources())


## Why the load key puts nothing in for `player`, "" when it does.
func load_problem(player: Player) -> String:
	if not loadable(player).is_empty():
		return ""
	if _queue_stopped and has_inputs():
		return "The queue is done. Queue more to go on"
	for item: String in input_caps():
		if accepts_delivery(item):
			return "No %s in your bag or crates" % Items.item_name(item).to_lower()
	return "Everything is loaded"


## Loads slot `slot` of the bag `from`, as much as there is room for, or slots it when it is a crystal. Says what it did.
func load_stack(from: Inventory, slot: int) -> String:
	var item: String = from.slots[slot].id
	var label := Items.item_name(item)
	if item in Items.TUNING_CRYSTALS:
		return "Slotted %s (%s)" % [label, Items.crystal_effect(item)] if slot_crystal(item, from) else "The crystal slot is taken"
	if input_cap(item) == 0:
		return "The %s does not use %s" % [display_name().to_lower(), label.to_lower()]
	var count := int(from.slots[slot].count)
	var loaded := count - deliver(item, count)
	if loaded == 0:
		return "No room for more %s" % label.to_lower()
	from.remove(item, loaded)
	note_hand_work()
	_queue_stopped = false
	return "Loaded %d %s" % [loaded, label]


## Inputs held by `sources` that the buffer still has room for.
func _loadable(sources: Array[Inventory]) -> Array[String]:
	var out: Array[String] = []
	for item: String in input_caps():
		if accepts_delivery(item) and Inventory.total_in(sources, item) > 0:
			out.append(item)
	return out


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
	if overdrive:
		s += "  [Overdrive]"
	if burst_left > 0.0:
		s += "  [Double speed %d s]" % ceili(burst_left)
	var restock := restock_text()
	if restock != "":
		s += "  [%s]" % restock
	return s + ("  [%s]" % why if why != "" else "")
