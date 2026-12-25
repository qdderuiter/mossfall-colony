extends Node
## 1 first boot and 5 repeat boots of seed 42. Prints the time from before the scene is made until `_ready` returned.

func _ready() -> void:
	SaveSystem.dir = "user://bench_saves"
	GameSettings.path = "user://bench_saves/settings.cfg"
	WorldReuse.on = true
	PowerGrid.new_world_legacy = true
	var clock: GDScript = load("res://scripts/core/boot_clock.gd") if ResourceLoader.exists("res://scripts/core/boot_clock.gd") else null
	if clock != null:
		clock.on = "boot_steps=1" in OS.get_cmdline_user_args()
	for i in 6:
		var began := Time.get_ticks_usec()
		var main: Node = load("res://scenes/main.tscn").instantiate()
		main.world_seed = 42
		add_child(main)
		print("BOOT %d %.4f buildings=%d deposits=%d" % [i, (Time.get_ticks_usec() - began) / 1e6, main.world.buildings.size(), main.gen.deposits.size()])
		await get_tree().process_frame
		main.free()
		await get_tree().process_frame
	get_tree().quit()
