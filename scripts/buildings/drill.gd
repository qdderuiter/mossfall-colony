class_name Drill
extends Building
## Sits on a deposit and mines it forever into its own storage. Every tier (drill, Mk2, Mk3; see the
## `upgrade` rows in Buildings) runs this script; the third action key (Q) upgrades it in place.

const INTERVAL := 2.5  # game seconds per item
const CAPACITY := 20
const SPIN_SPEED := 6.0  # bit radians per game second at full speed
const BEACON_MAT := "emit_beacon"  # model material that lights while the output is full
const THIN_AFTER := 200  # items a near deposit gives before it runs thin (#869)
const THIN_RATE := 0.25  # drill speed on a thin deposit: slower, never stopped
const FAR_CELLS := 30.0  # a deposit this far from the crash pod is a rich one
const FAR_THIN_MULT := 3  # ...and gives this many times as much before thinning

var deposit_type := "rock"
var _timer := 0.0


func _on_setup() -> void:
	storage = Inventory.new(1)


func _save_fields() -> Dictionary:
	return {"deposit_type": deposit_type, "timer": _timer}


func _load_fields(d: Dictionary) -> void:
	deposit_type = d.get("deposit_type", deposit_type)
	_timer = float(d.get("timer", 0.0))


func can_be_tended() -> bool:
	return true


func item_id() -> String:
	return Items.DEPOSITS[deposit_type].item


## PURITY key of the deposit under this drill.
func purity() -> String:
	return world.gen.purity_at(cell)


## Items this deposit gives at full speed.
func thin_after() -> int:
	var pod := world.find_building("crash_pod")
	var far := pod != null and Vector2(cell - pod.cell).length() >= FAR_CELLS
	return THIN_AFTER * (FAR_THIN_MULT if far else 1)


## True when so much has been drilled here that the deposit only trickles.
func is_thin() -> bool:
	return GameRules.thins_deposits(GameSession.rules) and int(world.drilled.get(cell, 0)) >= thin_after()


## Output multiplier from the tier, the deposit's purity and how worked out it is.
func rate_mult() -> float:
	return Buildings.def(id).rate * WorldGen.PURITY[purity()].mult * (THIN_RATE if is_thin() else 1.0)


func is_full() -> bool:
	return storage.count(item_id()) >= CAPACITY


## 0..1+: how fast the bit turns and ore comes up. 0 while the output is full.
func work_mult() -> float:
	return 0.0 if is_full() else power_ratio() * tend_mult()


func _tick(dt: float) -> void:
	dt *= work_mult()
	if dt == 0.0:
		return
	_timer += dt * rate_mult()
	while _timer >= INTERVAL and not is_full():
		_timer -= INTERVAL
		storage.add(item_id())
		if world:
			world.drilled[cell] = int(world.drilled.get(cell, 0)) + 1
		if world and world.stats:
			world.stats.record_made(item_id())
	if is_full():
		_timer = fmod(_timer, INTERVAL)  # no burst of saved-up ore after collecting


func spin_speed(node_name: String) -> float:
	return SPIN_SPEED * work_mult() if node_name == "anim_drill_bit" else 0.0


## The beacon stays lit, steady, for as long as the output is full.
func emission_scale(mat_name: String) -> float:
	if mat_name == BEACON_MAT:
		return 1.0 if is_full() else 0.0
	return super(mat_name)


func status_text() -> String:
	return "Output full" if is_full() else super()


## What Space and Q would do now: collect, and the next tier with its cost.
func use_hint(player: Player) -> String:
	var parts: PackedStringArray = []
	if storage.count(item_id()) > 0:
		parts.append("{use}: take the %s" % Items.item_name(item_id()).to_lower())
	var up := Buildings.upgrade_of(id)
	if not up.is_empty():
		parts.append("{prev}: %s, %s" % [Buildings.def(up.to).tier, Buildings.list_text(Buildings.price(up.cost))])
	return InputSetup.with_keys("   ".join(parts), player)


## Q: upgrade to the next tier. The footprint stays one cell, so there is no room to check.
func prev_interact(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if up.is_empty():
		return ""
	var short := player.pay_for(self, up.cost)
	if short != "":
		return short
	world.upgrade_building(self)
	PlacePulse.spawn(world, self)
	return "Upgraded to %s" % display_name()


func interact(player: Player) -> String:
	return collect_output(player, item_id(), "Drill is still working")


func info_text() -> String:
	return "%s (%s, %s x%.1f): %d/%d%s%s" % [display_name(), Items.item_name(item_id()), purity(), WorldGen.PURITY[purity()].mult,
		storage.count(item_id()), CAPACITY, "  FULL" if is_full() else "", "  Deposit thin" if is_thin() else ""]
