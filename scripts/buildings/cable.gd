class_name Cable
extends Building
## One cell of ground power cable. It joins whatever it touches (see PowerGrid) and is drawn by CableView.


## Lies flat on the ground: people walk over it.
func _on_setup() -> void:
	collision_layer = 0
	collision_mask = 0


func info_text() -> String:
	return "Power cable: %s" % ("powered" if world.power.is_linked(self) else "no power source")
