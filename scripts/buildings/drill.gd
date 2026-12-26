class_name Drill
extends Building
## Sits on a deposit and mines it forever into its own storage. Every tier (drill, Mk2, Mk3; see the
## `upgrade` rows in Buildings) runs this script; its panel (or Q) upgrades it in place.

static var INTERVAL: float:  # game seconds per item
	get:
		return Tuning.num("drill_interval")
const CAPACITY := 20
const SPIN_SPEED := 6.0  # bit radians per game second at full speed
const BEACON_MAT := "emit_beacon"  # model material that lights while the output is full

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


## Output multiplier from the tier and the deposit's purity.
func rate_mult() -> float:
	return Buildings.def(id).rate * WorldGen.PURITY[purity()].mult


func is_full() -> bool:
	return storage.count(item_id()) >= CAPACITY


## 0..1+: how fast the bit turns and ore comes up. 0 while the output is full.
func work_mult() -> float:
	return 0.0 if is_full() else power_ratio() * tend_mult()


## Linked to no power, or to a network that gives it none.
func lacks_power() -> bool:
	return power_ratio() <= 0.0


## 0..1: how far the next ore is.
func progress_ratio() -> float:
	return clampf(_timer / INTERVAL, 0.0, 1.0)


## Game seconds to the next ore at the speed it has now, whole and from 1; 0 when it stands still.
func seconds_left() -> int:
	var speed := rate_mult() * work_mult()
	return 0 if speed <= 0.0 else maxi(1, ceili((INTERVAL - _timer) / speed))


## The item its warning sign shows: the ore while the output is full, else "".
func stopped_item() -> String:
	return item_id() if is_full() else ""


## What its warning sign shows: BOLT_SIGN without power, else the ore while it is full, else "".
func warning_sign() -> String:
	return BOLT_SIGN if lacks_power() else stopped_item()


func _tick(dt: float) -> void:
	dt *= work_mult()
	if dt == 0.0:
		return
	_timer += dt * rate_mult()
	while _timer >= INTERVAL and not is_full():
		_timer -= INTERVAL
		storage.add(item_id())
		if world and world.stats:
			world.stats.record_made(item_id())
	if is_full():
		_timer = fmod(_timer, INTERVAL)  # no burst of saved-up ore after collecting


func hums() -> bool:
	return not is_full() and power_ratio() > 0.0


func spin_speed(node_name: String) -> float:
	return SPIN_SPEED * work_mult() if node_name == "anim_drill_bit" else 0.0


## The beacon stays lit, steady, for as long as the output is full.
func emission_scale(mat_name: String) -> float:
	if mat_name == BEACON_MAT:
		return 1.0 if is_full() else 0.0
	return super(mat_name)


func status_text() -> String:
	return "Output full" if is_full() else super()


## Q: upgrade to the next tier. The footprint stays one cell, so there is no room to check.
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


func interact(player: Player) -> String:
	return collect_output(player, item_id(), "Drill is still working")


func info_text() -> String:
	return "%s (%s, %s x%.1f): %d/%d%s" % [display_name(), Items.item_name(item_id()), purity(), WorldGen.PURITY[purity()].mult,
		storage.count(item_id()), CAPACITY, "  FULL" if is_full() else ""]
