class_name Transition
## Fades the screen to black, swaps the scene, then fades back in.

static func go(from: Node, scene_path: String, duration := 0.35) -> void:
	var tree := from.get_tree()
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0.0, 0.0, 0.02, 0.0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(rect)
	tree.root.add_child(layer)
	var tw := layer.create_tween()
	tw.tween_property(rect, "color:a", 1.0, duration)
	tw.tween_callback(func(): tree.change_scene_to_file(scene_path))
	tw.tween_interval(0.1)
	tw.tween_property(rect, "color:a", 0.0, duration)
	tw.tween_callback(layer.queue_free)
