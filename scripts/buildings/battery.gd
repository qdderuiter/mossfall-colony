extends Building
## Stores spare power. The PowerGrid sets `charge`.

static var CAPACITY: float:  # balance pass: two batteries and a burner carry a mid base through the night
	get:
		return Tuning.num("battery_capacity")

var charge := 0.0


func _save_fields() -> Dictionary:
	return {"charge": charge}


func _load_fields(d: Dictionary) -> void:
	charge = float(d.get("charge", 0.0))


func _tick(_dt: float) -> void:
	charge = minf(charge, CAPACITY)  # tuned down; the grid only caps a linked network


func battery_capacity() -> float:
	return CAPACITY


func info_text() -> String:
	return "Battery: %d / %d" % [roundi(charge), roundi(CAPACITY)]
