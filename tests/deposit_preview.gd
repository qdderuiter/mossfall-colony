extends "res://tests/screenshot.gd"
## Compare mineral GLBs in the demo before the runtime sprite migration (#98).
## Use screenshot.tscn arguments with demo=1. No gameplay or plant changes.

func _demo_base(main: Node) -> void:
	super._demo_base(main)
	var views: StopgapViews = main.views
	var world: World = main.world
	for cell: Vector2i in views.props._props:
		var sprite := views.props._props[cell] as Sprite3D
		if sprite == null:
			continue
		var kind: String = world.gen.deposits[cell].type
		if Items.is_tree(kind) or kind == "plant":
			continue
		var px := (Vector2(cell) + Vector2.ONE * 0.5) * World.TILE + (world.sprite_info(cell).jitter as Vector2)
		var model := ModelLoader.instance(Items.model_path(kind))
		model.position = Space.to_3d(px, views.terrain.height_at_px(px))
		views.add_child(model)
		sprite.hide()
