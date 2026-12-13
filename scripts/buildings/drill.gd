class_name Drill
extends Building
## Sits on a deposit and mines it forever into its own storage.

const INTERVAL := 2.5  # game seconds per item
const CAPACITY := 20
const SPIN_SPEED := 6.0  # bit radians per game second at full speed
const BEACON_MAT := "emit_beacon"  # model material that lights while the output is full

var deposit_type := "rock"
var _timer := 0.0
var _spin := 0.0


func _on_setup() -> void:
	storage = Inventory.new(1)
	box_height = 30.0


func _save_fields() -> Dictionary:
	return {"deposit_type": deposit_type, "timer": _timer}


func _load_fields(d: Dictionary) -> void:
	deposit_type = d.get("deposit_type", deposit_type)
	_timer = float(d.get("timer", 0.0))


func can_be_tended() -> bool:
	return true


func item_id() -> String:
	return Items.DEPOSITS[deposit_type].item


func is_full() -> bool:
	return storage.count(item_id()) >= CAPACITY


## 0..1+: how fast the bit turns and ore comes up. 0 while the output is full.
func work_mult() -> float:
	return 0.0 if is_full() else power_ratio() * tend_mult()


func _tick(dt: float) -> void:
	dt *= work_mult()
	if dt == 0.0:
		return
	_spin += dt * SPIN_SPEED
	_timer += dt
	if _timer >= INTERVAL:
		_timer -= INTERVAL
		storage.add(item_id())
		if world and world.stats:
			world.stats.record_made(item_id())


func spin_speed(node_name: String) -> float:
	return SPIN_SPEED * work_mult() if node_name == "anim_drill_bit" else 0.0


## The beacon stays lit, steady, for as long as the output is full.
func emission_scale(mat_name: String) -> float:
	if mat_name == BEACON_MAT:
		return 1.0 if is_full() else 0.0
	return super(mat_name)


func status_text() -> String:
	return "Output full" if is_full() else super()


func use_hint(_player: Player) -> String:
	return "Space: take the %s" % Items.item_name(item_id()).to_lower() if storage.count(item_id()) > 0 else ""


func interact(player: Player) -> String:
	return collect_output(player, item_id(), "Drill is still working")


func info_text() -> String:
	return "Drill (%s): %d/%d%s" % [Items.item_name(item_id()), storage.count(item_id()), CAPACITY, "  FULL" if is_full() else ""]


func _draw() -> void:
	# ore patch underneath
	draw_set_transform(Vector2(0, 8), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, 28, Items.DEPOSITS[deposit_type].color)
	draw_set_transform(Vector2.ZERO)
	draw_box(Buildings.def(id).color, box_height, 40, 26)
	# spinning bit on top
	var top := Vector2(0, -32)
	for k in 3:
		var a := _spin + k * TAU / 3.0
		draw_line(top, top + Vector2(cos(a) * 14, sin(a) * 6), Color(0.3, 0.3, 0.32), 4)
	draw_circle(top, 5, Color(0.2, 0.2, 0.22))
	# fill indicator
	var f := float(storage.count(item_id())) / CAPACITY
	draw_rect(Rect2(-18, 12, 36, 4), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(-18, 12, 36 * f, 4), Color(1, 0.4, 0.3) if is_full() else Items.item_color(item_id()))
