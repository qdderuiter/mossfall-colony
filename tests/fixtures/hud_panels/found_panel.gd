extends Control
## A HUD panel that only the `hud` test's extra root holds.

const HUD_PANEL := {"name": "StubFoundPanel", "when": "start", "order": 30, "closes_on": "p1_cancel"}


func _init() -> void:
	visible = false


## The panel this HUD built.
static func of(hud: Node) -> Control:
	return hud.get_node("StubFoundPanel")


func close() -> void:
	visible = false
