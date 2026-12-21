extends Node
## THROWAWAY (#522): does a seated player who leaves let go of their 4x clock override?
func _ready() -> void:
	SaveSystem.dir = "user://spike_saves"
	var main := SpikeColony.new_main(self)
	await get_tree().process_frame
	GameClock.elapsed = GameClock.DAY_LENGTH * (18.0 / 24.0 - GameClock.START_TIME)
	var world: World = main.world
	world.note_item("wood")
	var p: Player = main.spawn_player(2, Color.WHITE, Color.WHITE)
	var bench := world.place_building("bench", SpikeColony._near(world, "bench", world.gen.spawn_cell))
	print("sit: ", p.try_sit(bench), " | speed seated ", GameClock.speed(), " overrides ", GameClock._speed_overrides)
	main.coop.leave(2)
	await get_tree().process_frame
	await get_tree().process_frame
	print("RESULT after leave: speed ", GameClock.speed(), " overrides ", GameClock._speed_overrides, " players ", main.coop.players().size())
	print("RESULT saved players ", main.save_data().players.size(), " kept in Coop._left ", main.coop._left.size())
	get_tree().quit()
