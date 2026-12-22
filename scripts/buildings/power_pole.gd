class_name PowerPole
extends Building
## A power pole: joins buildings into a network (see PowerGrid). Draws a slim post, and its own power use is zero.

const UNPOWERED_GLOW := 0.1  # share of the lamp's glow left without a power source


func info_text() -> String:
	return "Power pole: links poles within %d cells, buildings within %d" % [Buildings.POLE_LINK, Buildings.POLE_REACH]


## The lamp is lit only while the pole is on a network with a power source.
func emission_scale(_mat_name: String) -> float:
	return 1.0 if world.power.is_linked(self) else UNPOWERED_GLOW
