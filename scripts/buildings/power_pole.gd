class_name PowerPole
extends Building
## A power pole: joins buildings into a network (see PowerGrid). Draws a slim post, and its own power use is zero.


func info_text() -> String:
	return "Power pole: links poles within %d cells, buildings within %d" % [Buildings.POLE_LINK, Buildings.POLE_REACH]
