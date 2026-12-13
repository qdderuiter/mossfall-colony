class_name Building
extends StaticBody2D
## Base for everything the player can place. Subclasses override the hooks
## below. Placeholder art: an angled box drawn in code.

## Drone delivery order among places that accept an item: machines, silos, crates, hubs.
const RANK_MACHINE := 0
const RANK_SILO := 1
const RANK_CRATE := 2
const RANK_HUB := 3
const NO_LINK_TEXT := "No power link"
const TEND_BONUS := 1.25  # speed multiplier while a settler stands at the machine

var id := ""
var cell := Vector2i.ZERO  # anchor: the top-left cell of the footprint
var rot := 0  # quarter turns, 0..3
var size := Vector2i.ONE  # footprint in cells after rotation
var world: World
var storage: Inventory  # items others can take out (drills, smelters, crates)
var box_height := 34.0
var tended_by: Settler = null  # the settler assigned to work here (see Colony.assign_job)
var zone_mult := 1.0  # zone bonus (sunny, spring, fertile) fixed when it is placed


func setup(p_id: String, p_cell: Vector2i, p_world: World, p_rot := 0) -> void:
	id = p_id
	cell = p_cell
	world = p_world
	rot = posmod(p_rot, 4)
	size = Buildings.size_of(id, rot)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(size.x * World.TILE - 8, size.y * World.TILE - 16)
	shape.shape = rect
	shape.position = Vector2(0, -4)
	add_child(shape)
	zone_mult = Buildings.zone_mult(id, world.gen, cells())
	_on_setup()


func _on_setup() -> void:
	pass


## Every map cell the building covers.
func cells() -> Array[Vector2i]:
	return Buildings.footprint(id, cell, rot)


## Power this building needs to run at full speed.
func power_use() -> float:
	return Buildings.def(id).get("power", 0)


## Power this building adds to the grid right now.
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
	if Buildings.def(id).get("power", 0) > 0 and not world.power.is_linked(self):
		return NO_LINK_TEXT
	return ""


func display_name() -> String:
	return Buildings.def(id).name


## Can a settler technician speed this building up? Machines, drills and pumps say yes.
func can_be_tended() -> bool:
	return false


## Speed multiplier: TEND_BONUS while the assigned settler stands within a cell of the footprint, else 1.
func tend_mult() -> float:
	if tended_by != null and is_instance_valid(tended_by) and tended_by.is_tending(self):
		return TEND_BONUS + SettlerTraits.tend_bonus(tended_by.traits, id)
	return 1.0


## "Tended by Mira (+25% Green thumb)" while someone works here, "" otherwise.
func tended_text() -> String:
	if tended_by != null and is_instance_valid(tended_by) and tended_by.is_tending(self):
		var bonus := SettlerTraits.bonus_text(tended_by.traits, id)
		return "Tended by " + tended_by.settler_name + (" (%s)" % bonus if bonus != "" else "")
	return ""


## "+25% sunny flat" while a zone bonus is active, for info lines.
func bonus_text() -> String:
	return Buildings.zone_bonus_text(id, world.gen, cells())


## The building as plain JSON-safe data (id, cell, rotation, storage and the subclass fields).
## Nothing in it points at a node, so a saved game can rebuild the building from it.
func to_save() -> Dictionary:
	var d := {"id": id, "cell": [cell.x, cell.y], "rot": rot}
	if storage != null:
		d["storage"] = storage.to_save()
	d.merge(_save_fields())
	return d


## Restores the state of a freshly placed building from `to_save` data.
func from_save(d: Dictionary) -> void:
	if storage != null and d.has("storage"):
		storage.from_save(d.storage)
	_load_fields(d)


## Subclasses return their own state here (plain numbers, strings, arrays, dictionaries).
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
	return "Took %d %s" % [moved, label if label else Items.item_name(item)]


## Called when a player presses use on this building. Returns a short message.
func interact(_player: Player) -> String:
	return ""


## What Space will do for `player` right now, as a short line for the HUD tag ("" when nothing special).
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
	_tick(GameClock.scaled(delta))
	queue_redraw()


func _tick(_dt: float) -> void:
	pass


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height)


## Draws an angled-view block: shadow, front face, lit top.
func draw_box(color: Color, height: float, width: float = World.TILE - 10, depth: float = World.TILE - 24) -> void:
	var w := width / 2.0
	var bottom := depth / 2.0
	draw_set_transform(Vector2(4, bottom - 2), 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, w + 4, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO)
	var front_top := bottom - height
	draw_rect(Rect2(-w, front_top, width, height), color.darkened(0.25))
	draw_rect(Rect2(-w, front_top - depth, width, depth), color.lightened(0.1))
	draw_rect(Rect2(-w, front_top - depth, width, depth + height), color.darkened(0.5), false, 2.0)
