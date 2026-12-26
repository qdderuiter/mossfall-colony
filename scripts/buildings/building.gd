class_name Building
extends StaticBody2D
## Base for everything the player can place. Subclasses override the hooks
## below. The model on screen is built by BuildingView in 3D; nothing here is drawn.

## Drone delivery order among places that accept an item: machines, silos, crates.
const RANK_MACHINE := 0
const RANK_SILO := 1
const RANK_CRATE := 2
enum State { RUNNING, NO_INPUT, OUTPUT_FULL, NO_POWER, IDLE, STORAGE_NEARLY_FULL, STORAGE_FULL }
const NO_LINK_TEXT := "No power link"
const BOLT_SIGN := "bolt"  # warning_sign() of a building without power, not an item id
const HINT_SEPARATOR := " · "
const NAME_MAX := 24  # characters a player can write on a sign, crate, silo or beacon
const TEND_BONUS := 1.25  # speed multiplier while a settler stands at the machine
const HAND_OFF_SECONDS := 1.0  # game seconds per item pushed into an adjacent building
const PRIORITY_LOW := 0  # drone delivery priority of a storage: low, normal, high
const PRIORITY_NORMAL := 1
const PRIORITY_HIGH := 2
const PRIORITY_NAMES: Array[String] = ["low", "normal", "high"]
const REQUEST_TARGETS: Array[int] = [5, 10, 20]  # target counts the request key steps through
## The `to_save` fields that are running timers: they change all the time, so BuildingStream does not send them for that.
const CLOCKS: Array[String] = ["timer", "progress", "starve_timer", "charge", "left", "growth"]

var id := ""
var cell := Vector2i.ZERO  # anchor: the top-left cell of the footprint
var rot := 0  # quarter turns, 0..3
var size := Vector2i.ONE  # footprint in cells after rotation
var world: World
var storage: Inventory  # items others can take out (drills, smelters, crates)
var tended_by: Settler = null  # the settler assigned to work here (see Colony.assign_job)
var zone_mult := 1.0  # zone bonus (sunny, spring, fertile) fixed when it is placed
var request := {}  # {item, count}: ask drones to keep this many of an item here; {} = no request
var drawn: Array[Dictionary] = []  # build cost taken from storage, so it can go back: {cell, item, count}
var paint_color := ""  # normalized 6-digit hex without '#', or "" for the model's default accent (#244)
var custom_name := ""  # what a player wrote on it (see `can_name`), "" = none
var _hand_off_timer := 0.0
var _shape: CollisionShape2D


func setup(p_id: String, p_cell: Vector2i, p_world: World, p_rot := 0) -> void:
	id = p_id
	cell = p_cell
	world = p_world
	rot = posmod(p_rot, 4)
	_shape = CollisionShape2D.new()
	_shape.shape = RectangleShape2D.new()
	_shape.position = Vector2(0, -4)
	add_child(_shape)
	_fit_footprint()
	zone_mult = Buildings.zone_mult(id, world.gen, cells())
	_on_setup()


## Turns this building into `p_id` where it stands (same anchor and rotation). World.upgrade_building
## owns the map bookkeeping around it.
func change_id(p_id: String) -> void:
	id = p_id
	_fit_footprint()


func _fit_footprint() -> void:
	size = Buildings.size_of(id, rot)
	(_shape.shape as RectangleShape2D).size = Vector2(size.x * World.TILE - 8, size.y * World.TILE - 16)


func _on_setup() -> void:
	pass


## What removing this building gives back.
func build_cost() -> Dictionary:
	return Buildings.price(Buildings.total_cost(id))


## Every map cell the building covers.
func cells() -> Array[Vector2i]:
	return Buildings.footprint(id, cell, rot)


## Does this building ever draw power? Only then may `power_use` be above 0; it can be 0 for a while.
func uses_power() -> bool:
	return Buildings.def(id).get("power", 0) > 0


## Power this building needs to run at full speed.
func power_use() -> float:
	return Buildings.def(id).get("power", 0)


## Power this building adds to the grid right now. Above 0 only for an `is_power_source`.
func power_output() -> float:
	return 0.0


func battery_capacity() -> float:
	return 0.0


## 0..1: how fast this building runs, given the power network it belongs to (0 with no link).
func power_ratio() -> float:
	return 1.0 if power_use() == 0 else world.power.ratio_of(self)


## Does this building make or store power, so a network around it can run machines?
func is_power_source() -> bool:
	return Buildings.def(id).get("power_make", 0) > 0 or battery_capacity() > 0.0


## "No power link" for a machine that is in no network with a power source, "" otherwise.
func link_text() -> String:
	if uses_power() and not world.power.is_linked(self):
		return NO_LINK_TEXT
	return ""


func display_name() -> String:
	return Buildings.def(id).name


## Can a settler technician speed this building up? Machines, drills and pumps say yes.
func can_be_tended() -> bool:
	return false


## Speed multiplier: TEND_BONUS (times the tender's mood) while the assigned settler stands within a cell of the footprint,
## else the Field tune perk of a player standing there, else 1.
func tend_mult() -> float:
	if tended_by != null and is_instance_valid(tended_by) and tended_by.is_tending(self):
		return (TEND_BONUS + SettlerTraits.tend_bonus(tended_by.traits, id)) * Mood.work_speed(tended_by)
	var tuner := _field_tuner()
	return tuner.perk("field_tune", 1.0) if tuner != null else 1.0


## The player with Field tune standing within a cell of the footprint, else null.
func _field_tuner() -> Player:
	if not can_be_tended() or not is_inside_tree():
		return null
	var around := Rect2i(cell, size).grow(1)
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.perk("field_tune", 1.0) > 1.0 and around.has_point(world.cell_of(p.global_position)):
			return p
	return null


## "Tended by Mira (+25% Green thumb)" while someone works here, "" otherwise.
func tended_text() -> String:
	if tended_by != null and is_instance_valid(tended_by) and tended_by.is_tending(self):
		var bonus := SettlerTraits.bonus_text(tended_by.traits, id)
		return "Tended by " + tended_by.settler_name + (" (%s)" % bonus if bonus != "" else "")
	var tuner := _field_tuner()
	if tuner != null:
		return "Tuned by %s (+%d%%)" % [tuner.colonist_name, roundi((tuner.perk("field_tune", 1.0) - 1.0) * 100.0)]
	return ""


## "+25% sunny flat" while a zone bonus is active, for info lines.
func bonus_text() -> String:
	return Buildings.zone_bonus_text(id, world.gen, cells())


## False for a building the paint tool leaves alone.
func can_paint() -> bool:
	return true


## True when this building has a custom paint colour applied.
func has_paint() -> bool:
	return paint_color != ""


## The building's custom paint colour, or Color.WHITE when unset.
func get_paint_color() -> Color:
	return Color.from_string("#" + paint_color, Color.WHITE) if paint_color != "" else Color.WHITE


## Sets this building's accent paint colour (hex string or "" to reset) and notifies views.
func set_paint(hex: String) -> void:
	paint_color = ModelLoader.normalize_paint_hex(hex)
	if world != null:
		world.building_painted.emit(self)


## Can a player write a name on this building?
func can_name() -> bool:
	return false


## The player's name for this building, "" when it has none.
func given_name() -> String:
	return custom_name


## An empty text clears the name.
func set_given_name(text: String) -> void:
	custom_name = clean_name(text)


## One line of at most NAME_MAX characters, e.g. "  North\nore " becomes "North ore".
static func clean_name(raw: String) -> String:
	return raw.replace("\r", "").replace("\n", " ").replace("\t", " ").strip_edges().left(NAME_MAX).strip_edges()


## What the name tag says: the player's name, else the building's.
func tag_name() -> String:
	var given := given_name()
	return given if given != "" else str(Buildings.def(id).name)


## The building as plain JSON-safe data (id, cell, rotation, storage and the subclass fields).
## Nothing in it points at a node, so a saved game can rebuild the building from it.
func to_save() -> Dictionary:
	var d := {"id": id, "cell": [cell.x, cell.y], "rot": rot}
	if storage != null:
		d["storage"] = storage.to_save()
	if not request.is_empty():
		d["request"] = request.duplicate()
	if not drawn.is_empty():
		d["drawn"] = drawn.map(func(s: Dictionary) -> Dictionary:
			return {"cell": [s.cell.x, s.cell.y], "item": s.item, "count": s.count})
	if paint_color != "":
		d["paint"] = paint_color
	if given_name() != "":
		d["name"] = given_name()
	d.merge(_save_fields())
	return d


## Restores the state of a freshly placed building from `to_save` data.
func from_save(d: Dictionary) -> void:
	if storage != null and d.has("storage"):
		storage.from_save(d.storage)
	var r = d.get("request", {})
	request = {"item": str(r.item), "count": int(r.count)} if r is Dictionary and r.has("item") and r.has("count") else {}
	drawn.clear()
	for s: Dictionary in d.get("drawn", []):
		drawn.append({"cell": Vector2i(int(s.cell[0]), int(s.cell[1])), "item": str(s.item), "count": int(s.count)})
	# World places the model before restoring its state, so refresh its live accent too.
	var saved_paint := ModelLoader.normalize_paint_hex(d.get("paint", ""))
	if saved_paint != paint_color:
		set_paint(saved_paint)
	if can_name():
		set_given_name(str(d.get("name", "")))  # a missing key clears it, e.g. a name the host removed
	_load_fields(d)


## Subclasses return their own state here (plain numbers, strings, arrays, dictionaries).
## Called once the building is off the map, before it is freed.
func on_removed() -> void:
	pass


func _save_fields() -> Dictionary:
	return {}


func _load_fields(_d: Dictionary) -> void:
	pass


## A {item: count} dictionary with counts as ints (JSON turns every number into a float).
static func counts_from(d: Dictionary) -> Dictionary:
	var out := {}
	for k: String in d:
		out[k] = int(d[k])
	return out


## Single-product machines share the same collection and overflow rules.
func collect_output(player: Player, item: String, empty_message: String, label := "") -> String:
	var have := storage.count(item)
	if have == 0:
		return empty_message
	var moved := storage.transfer_to(player.inventory, item, have)
	if moved == 0:
		return "Inventory full, store something in a crate first"
	note_hand_work()
	return "Took %d %s" % [moved, label if label else Items.item_name(item)]


## A player has just put something into this drill or machine, or taken something out, by hand.
func note_hand_work() -> void:
	if world != null:
		world.goal_event.emit(Goals.HAND_WORK, 1)


## Called when a player presses use on this building: take, never load. Returns a short message.
func interact(_player: Player) -> String:
	return ""


## Called when a player presses the load key: put carried items in, never take. Returns a short message.
func load_interact(_player: Player) -> String:
	return ""


## What Space and the load key will do for `player` right now, as a short line for the HUD tag ("" when nothing special).
func use_hint(_player: Player) -> String:
	return ""


## Called when a player presses the second action key (R) on this building. Returns a short message.
func alt_interact(_player: Player) -> String:
	return ""


## One line shown when a player looks at this building.
func info_text() -> String:
	return display_name()


## Can a drone take items from here?
func has_output() -> bool:
	return storage != null and not storage.slots.all(func(s): return s == null)


## Items this building asks drones to bring: item -> how many it has room for and wants now.
func wants() -> Dictionary:
	return {}


## Items a request slot asks for: item -> units still missing up to the target (empty without a request).
func request_wants() -> Dictionary:
	if request.is_empty() or not accepts_delivery(request.item):
		return {}
	var missing: int = request.count - request_have(request.item)
	return {request.item: missing} if missing > 0 else {}


## Everything drones are asked to bring here: the machine's own needs and the request slot.
func all_wants() -> Dictionary:
	var out := wants()
	var asked := request_wants()
	for item: String in asked:
		out[item] = maxi(out.get(item, 0), asked[item])
	return out


## Units of `item` held here that count toward a request.
func request_have(item: String) -> int:
	return storage.count(item) if storage != null else 0


## Items the request key can pick from.
func request_candidates() -> Array[String]:
	var out: Array[String] = []
	for item: String in Items.ITEMS:
		if world.seen_items.has(item):
			out.append(item)
	return out


## Steps the request slot: none, then each candidate item at each target count, then none again.
func cycle_request() -> String:
	var items := request_candidates()
	if items.is_empty():
		return "Nothing to request yet"
	if request.is_empty():
		request = {"item": items[0], "count": REQUEST_TARGETS[0]}
	else:
		var t := REQUEST_TARGETS.find(request.count)
		var i := items.find(request.item)
		if t + 1 < REQUEST_TARGETS.size():
			request.count = REQUEST_TARGETS[t + 1]
		elif i + 1 < items.size():
			request = {"item": items[i + 1], "count": REQUEST_TARGETS[0]}
		else:
			request = {}
	return request_text()


func request_text() -> String:
	return "Request: %d %s" % [request.count, Items.item_name(request.item)] if not request.is_empty() else "No request"


## Called when a player presses the request key (Shift + the second action key). Returns a short message.
func request_interact(_player: Player) -> String:
	return cycle_request() if can_request() else ""


## Can this building hold a request slot (machines, crates and silos)?
func can_request() -> bool:
	return false


## Called when a player presses the third action key (Q) on this building: upgrades it when it has a next tier (on
## the same footprint, so there is no room to check). Returns a short message.
func prev_interact(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if up.is_empty():
		return ""
	var short := player.payment.pay_for(self, up.cost)
	if short != "":
		return short
	world.upgrade_building(self)
	PlacePulse.spawn(world, self)
	return "Upgraded to %s" % display_name()


## What one upgrade press buys here now, "" for nothing. A press names it, so that it buys only what its player saw.
func next_upgrade() -> String:
	return Buildings.upgrade_of(id).get("to", "")


## What Q would upgrade here, for the upgrade card: {} or {"title", "cost" (as charged), "blocked" (why not, or "")}.
func upgrade_offer(_player: Player) -> Dictionary:
	var up := Buildings.upgrade_of(id)
	if up.is_empty():
		return {}
	return {"title": "Upgrade to %s" % Buildings.def(up.to).tier, "cost": Buildings.price(up.cost), "blocked": ""}


## Drone delivery priority among storages (PRIORITY_*).
func delivery_priority() -> int:
	return PRIORITY_NORMAL


## Items drones may take from here, item -> count. Producers offer their storage; crates only
## when a machine asks (see Logistics), so `has_output` stays false for them.
func output_counts() -> Dictionary:
	var out := {}
	if storage == null:
		return out
	for s in storage.slots:
		if s != null:
			out[s.id] = out.get(s.id, 0) + s.count
	return out


## Does this building have something drones can pick up (producer or storage)?
func has_offer() -> bool:
	return not output_counts().is_empty() and (has_output() or is_storage())


## Does this storage take this item first (a silo with a matching filter)?
func prefers_item(_item: String) -> bool:
	return false


## Removes up to `amount` of one item from storage. Returns how many were taken.
func take_item(item: String, amount: int) -> int:
	return storage.remove(item, amount) if storage != null else 0


## Short status for the HUD tag: "No input", "Output full" ... "" when all is well.
func status_text() -> String:
	return ""


## Current operating state for status lamps and indicators.
func status_state() -> State:
	return State.IDLE


## Is this building running, so its machine loop can be heard (Sfx)? Silent unless a subclass says so.
func hums() -> bool:
	return false


## Plain storage (crates, the pod) gets deliveries only after machines that use the item.
func is_storage() -> bool:
	return false


## Where a delivery of an item ranks among the places that accept it (lower is first).
func storage_rank() -> int:
	return RANK_CRATE if is_storage() else RANK_MACHINE


## Can a drone deliver here?
func accepts_delivery(_item: String) -> bool:
	return false


func deliver(item: String, amount: int) -> int:
	return amount  # returns leftover


func storage_text() -> String:
	if storage == null:
		return ""
	var parts: PackedStringArray = []
	for s in storage.slots:
		if s != null:
			parts.append("%d %s" % [s.count, Items.item_name(s.id)])
	return "empty" if parts.is_empty() else ", ".join(parts)


## Multiplier on the exported emission of the model material `mat_name` (an `emit_*` slot).
## Buildings override this to light windows at night, glow with charge and so on.
func emission_scale(_mat_name: String) -> float:
	return 1.0


## Radians per second the model node `node_name` (an `anim_*` node) turns around its local Z axis.
func spin_speed(_node_name: String) -> float:
	return 0.0


func _process(delta: float) -> void:
	_step(GameClock.scaled(delta))


func _step(dt: float) -> void:
	if world != null and world.mirror_mode:
		if GameClock.following_host:
			_run_clocks(dt)
		return
	_tick(dt)
	hand_off(dt)


## Pushes this building's output into an edge-adjacent building, one item per HAND_OFF_SECONDS.
func hand_off(dt: float) -> void:
	if not GameSettings.adjacent_handoff or not has_output():
		_hand_off_timer = 0.0
		return
	_hand_off_timer += dt
	while _hand_off_timer >= HAND_OFF_SECONDS:
		if not world.logistics.push_adjacent(self):
			_hand_off_timer = 0.0  # nothing takes it: don't save up a burst for later
			return
		_hand_off_timer -= HAND_OFF_SECONDS


func _tick(_dt: float) -> void:
	pass


## A co-op client: moves the progress a player sees on between the host's updates, and nothing else.
func _run_clocks(_dt: float) -> void:
	pass


## Rain brought `_amount` units of water; buildings that hold or use water take what fits.
func rain_refill(_amount: int) -> void:
	pass


## The `emit_*` material whose glow also drives a small light at the model's `lamp_*` node, or "" for no light.
func lamp_material() -> String:
	return ""


## Steam to put at the model's `emit_steam` node, or null.
func make_steam() -> CPUParticles3D:
	return null


## Code-built art for a building without a model file, or null.
func stopgap_model() -> Node3D:
	return null


## Adds one coloured piece of a stopgap model to `root`; a glowing one emits its own colour.
func _part(root: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3, glows := false) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = glows
	mat.emission = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	root.add_child(mi)
	return mi
