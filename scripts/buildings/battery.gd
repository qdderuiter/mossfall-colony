extends Building
## Stores spare power. The PowerGrid sets `charge`.

const CAPACITY := 600.0  # balance pass: two batteries and a burner carry a mid base through the night

var charge := 0.0


func _save_fields() -> Dictionary:
	return {"charge": charge}


func _load_fields(d: Dictionary) -> void:
	charge = float(d.get("charge", 0.0))


func battery_capacity() -> float:
	return CAPACITY


func info_text() -> String:
	return "Battery: %d / %d" % [roundi(charge), roundi(CAPACITY)]
