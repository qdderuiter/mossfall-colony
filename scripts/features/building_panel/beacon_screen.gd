class_name BeaconScreen
extends BuildingScreen
## The open panel of a waypoint beacon (#1126): the other beacons, each with a Travel button. On a co-op client it asks
## the host.

var beacon: Beacon


func _init(owner: Player, b: Beacon) -> void:
	super(owner, b)
	beacon = b


static func open(player: Player, b: Beacon) -> void:
	if not player.show_on_client(Requests.View.BEACON, b.cell):
		player.screen = BeaconScreen.new(player, b)


func make_page() -> BuildingPage:
	return BeaconPage.new(self)


## A Travel button: the panel closes and the trip starts.
func travel(to: Beacon) -> void:
	close()
	if not player.ask_host(Requests.Act.TRAVEL, [beacon.cell, to.cell]):
		player.message.emit(player.travel.start(player, beacon, to))
