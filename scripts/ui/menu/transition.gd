class_name Transition
## Fades the screen to black, swaps the scene, then fades back in.

const GAME_SCENE := "res://scenes/main.tscn"
const PLANET_HEIGHT := 0.74  # where the loading planet sits, as a share of the screen height, under the tip

static var loading: LoadingPlanet  # the planet of the loading screen while a run is built behind it


static func go(from: Node, scene_path: String, duration := 0.35) -> void:
	if is_instance_valid(loading):  # a run is on its way: a second press would strand its cover on screen
		return
	var tree := from.get_tree()
	var loading_run := scene_path == GAME_SCENE
	var layer := cover(loading_run)
	var rect := layer.get_child(0) as ColorRect
	rect.modulate.a = 0.0
	tree.root.add_child(layer)
	var tw := layer.create_tween()
	tw.tween_property(rect, "modulate:a", 1.0, duration)
	tw.tween_callback(func(): tree.change_scene_to_file(scene_path))
	if not loading_run:
		tw.tween_interval(0.1)
		tw.tween_callback(_reveal.bind(layer, duration))
		return
	loading = LoadingPlanet.new()
	loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	loading.anchor_top = PLANET_HEIGHT
	loading.anchor_bottom = PLANET_HEIGHT
	rect.add_child(loading)
	loading.finished.connect(_reveal.bind(layer, duration), CONNECT_ONE_SHOT)


## Fades the cover away and frees it.
static func _reveal(layer: CanvasLayer, duration: float) -> void:
	loading = null
	var tw := layer.create_tween()
	tw.tween_property(layer.get_child(0), "modulate:a", 0.0, duration)
	tw.tween_callback(layer.queue_free)


## The black screen over a scene change, with a tip on it when `with_tip`. No colony is loaded yet, so
## only the always-unlocked tips show.
static func cover(with_tip: bool) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0.0, 0.0, 0.02)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(rect)
	if with_tip:
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		centre.add_child(TipViews.row(Tips.random({}), Tips.LOADING_PREFIX))
		rect.add_child(centre)
	return layer
