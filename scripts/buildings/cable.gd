class_name Cable
extends Building
## One cell of ground power cable. It joins what stands against its sides (see PowerGrid) and is drawn by CableView.


## Lies flat on the ground: people walk over it.
func _on_setup() -> void:
	collision_layer = 0
	collision_mask = 0


## CableView draws the whole route, and most cells are a plain run with no junction band to recolour.
func can_paint() -> bool:
	return false


func info_text() -> String:
	return "Power cable: %s" % ("powered" if world.power.is_linked(self) else "no power source")
