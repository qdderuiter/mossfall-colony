extends Control
## A HUD panel that only the `hud` test's extra root holds. Its `order` is the one of found_panel.gd.

const HUD_PANEL := {"name": "StubTiedPanel", "when": "start", "order": 30, "closes_on": "p1_cancel"}


func _init() -> void:
	visible = false


func close() -> void:
	visible = false
