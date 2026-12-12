class_name Drill
extends Building
## Sits on a deposit and mines it forever into its own storage.

const INTERVAL := 2.5  # game seconds per item
const CAPACITY := 20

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


func _tick(dt: float) -> void:
	if is_full():
		return
	dt *= power_ratio() * tend_mult()
	_spin += dt * 6.0
	_timer += dt
	if _timer >= INTERVAL:
		_timer -= INTERVAL
		storage.add(item_id())


func interact(player: Player) -> String:
	var have := storage.count(item_id())
	if have == 0:
		return "Drill is still working"
	var left := player.inventory.add(item_id(), have)
	storage.remove(item_id(), have - left)
	return "Took %d %s" % [have - left, Items.item_name(item_id())] if have > left else "Inventory full"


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
