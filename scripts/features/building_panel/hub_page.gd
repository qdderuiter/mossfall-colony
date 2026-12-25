class_name HubPage
extends BuildingPage
## The page of a drone hub's panel: its upgrade, while there is one. The line under the name says what the drones do.

var hub: DroneHub
var upgrade := UpgradeBlock.new()
var _section: Control


func _init(p_screen: HubScreen) -> void:
	super(p_screen)
	hub = p_screen.building as DroneHub
	var rows := add_section()
	rows.add_child(upgrade)
	_section = rows.get_parent()
	bind(upgrade.button, p_screen.press_key.bind("prev"))


func refresh() -> void:
	var offer := hub.upgrade_offer(player)
	_section.visible = not offer.is_empty()
	if offer.is_empty():
		return
	var next: String = Buildings.upgrade_of(hub.id).to
	upgrade.show_offer(offer.title, "%d drones, and they also supply your machines" % Buildings.def(next).drones,
		offer.cost, player, icons)
	if GameClock.is_paused():
		upgrade.button.why = BuildingScreen.PAUSED


func state_text() -> String:
	return hub.status_line()


func state_color() -> Color:
	return MenuTheme.TEAL if hub.active_drones() > 0 and hub.power_ratio() > 0.0 else MenuTheme.SUN
