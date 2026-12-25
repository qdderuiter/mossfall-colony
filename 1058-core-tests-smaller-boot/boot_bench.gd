extends Node
## Seed 42: one first boot, then 5 rounds of one repeat boot per kind. Prints the time from before the scene is made
## until `_ready` returned. With `boot_steps=1`: one first boot and 5 whole repeat boots, each step timed.

const KINDS: Array[Array] = [
	[],
	["world", "players", "goals"],
	["world", "views", "players", "goals"],
	["world", "players", "goals", "camera", "lamps"],
]


func _ready() -> void:
	SaveSystem.dir = "user://bench_saves"
	GameSettings.path = "user://bench_saves/settings.cfg"
	WorldReuse.on = true
	PowerGrid.new_world_legacy = true
	BootClock.on = "boot_steps=1" in OS.get_cmdline_user_args()
	var boots: Array[Array] = [[]]
	for round in 5:
		boots.append_array([[]] if BootClock.on else KINDS)
	for i in boots.size():
		var only: Array[String] = []
		only.assign(boots[i])
		var began := Time.get_ticks_usec()
		var main: Node = load("res://scenes/main.tscn").instantiate()
		main.world_seed = 42
		main.build_only = only
		add_child(main)
		print("BOOT %d %.4f [%s] buildings=%d deposits=%d children=%d" % [i, (Time.get_ticks_usec() - began) / 1e6,
			", ".join(only) if not only.is_empty() else "all", main.world.buildings.size(), main.gen.deposits.size(), main.get_child_count()])
		await get_tree().process_frame
		main.free()
		await get_tree().process_frame
	get_tree().quit()
