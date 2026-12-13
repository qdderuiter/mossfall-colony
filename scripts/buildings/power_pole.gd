class_name PowerPole
extends Building
## A power pole: joins buildings into a network (see PowerGrid). Draws a slim post, and its own power use is zero.


func _on_setup() -> void:
	box_height = 40.0


func info_text() -> String:
	return "Power pole: links poles within %d cells, buildings within %d" % [Buildings.POLE_LINK, Buildings.POLE_REACH]


func _draw() -> void:
	draw_box(Color(0.55, 0.55, 0.58), box_height, 8, 8)
