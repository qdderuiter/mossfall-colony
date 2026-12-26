class_name GardenScreen
extends BuildingScreen
## The open panel of a garden plot (#1124). Its static methods are what use and its buttons do; on a co-op client each
## asks the host.

var plot: GardenPlot:
	get:
		return building as GardenPlot


static func open(player: Player, p: GardenPlot) -> void:
	if not player.show_on_client(Requests.View.GARDEN, p.cell):
		player.screen = GardenScreen.new(player, p)


## The use key in front of `p`: harvests a ripe bed, else opens the panel.
static func use(player: Player, p: GardenPlot) -> void:
	take_or_open(player, p, func() -> String: return p.interact(player) if p.is_ripe() else "",
		func() -> String: return "", open.bind(player, p))


static func harvest(player: Player, p: GardenPlot) -> void:
	if not player.ask_host(Requests.Act.TAKE, [p.cell]) and p.is_ripe():
		player.message.emit(p.interact(player))


## Sows `crop` with a seed from the player's own bag.
static func plant(player: Player, p: GardenPlot, crop: String) -> void:
	if player.ask_host(Requests.Act.PLANT, [p.cell, crop]):
		return
	var sources: Array[Inventory] = [player.inventory]
	if p.plant(crop, sources):
		player.message.emit("Planted %s" % Crops.CROPS[crop].name.to_lower())


func make_page() -> BuildingPage:
	return GardenPage.new(self)
