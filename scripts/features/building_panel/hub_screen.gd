class_name HubScreen
extends BuildingScreen
## The open panel of a drone hub (#1123). On a co-op client it asks the host.


static func open(player: Player, hub: DroneHub) -> void:
	if not player.show_on_client(Requests.View.HUB, hub.cell):
		player.screen = HubScreen.new(player, hub)


func make_page() -> BuildingPage:
	return HubPage.new(self)


func shortcut(frame: PlayerInput) -> void:
	if frame.pressed.has("prev"):
		press_key("prev")
