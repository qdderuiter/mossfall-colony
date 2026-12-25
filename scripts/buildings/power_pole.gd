class_name PowerPole
extends Building
## A power pole: joins buildings into a network (see PowerGrid). A lattice pylon (CableView turns it to
## its line and hangs the wires), and its own power use is zero.


func hums() -> bool:
	return world.power.is_linked(self)


func info_text() -> String:
	return "Power pole: links poles within %d cells, buildings within %d" % [Buildings.POLE_LINK, Buildings.POLE_REACH]
