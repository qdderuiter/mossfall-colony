extends Building
## Stores spare power. The PowerGrid sets `charge`.

const CAPACITY := 600.0  # balance pass: two batteries and a burner carry a mid base through the night

var charge := 0.0


func _on_setup() -> void:
	box_height = 30.0


func _save_fields() -> Dictionary:
	return {"charge": charge}


func _load_fields(d: Dictionary) -> void:
	charge = float(d.get("charge", 0.0))


func battery_capacity() -> float:
	return CAPACITY


func info_text() -> String:
	return "Battery: %d / %d" % [roundi(charge), roundi(CAPACITY)]


func _draw() -> void:
	draw_box(Color(0.35, 0.32, 0.30), box_height, 34, 22)
	var f := charge / CAPACITY
	draw_rect(Rect2(-10, -44, 20, 30), Color(0.15, 0.12, 0.1))
	draw_rect(Rect2(-10, -44 + 30 * (1.0 - f), 20, 30 * f), Color(1.0, 0.78, 0.3, 0.9))
