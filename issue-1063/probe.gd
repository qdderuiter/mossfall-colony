extends Node
## Prints what this build's HUD holds after a boot.


func _ready() -> void:
	print("template=%s editor=%s debug=%s" % [OS.has_feature("template"), OS.has_feature("editor"), OS.is_debug_build()])
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	for i in 3:
		await get_tree().process_frame
	var hud: CanvasLayer = main.get_node("HUD")
	var panels := 0
	for child in hud.get_children():
		var script: Script = child.get_script()
		var is_panel := script != null and script.get_script_constant_map().has("HUD_PANEL")
		panels += int(is_panel)
		var id := str(child.name)
		print("child %02d %s%s" % [child.get_index(), "(unnamed %s)" % id.get_slice("@", 1) if id.begins_with("@") else id, "  panel " + script.resource_path if is_panel else ""])
	print("panels: ", panels)
	get_tree().quit()
