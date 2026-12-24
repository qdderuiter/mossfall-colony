class_name Transition
## Fades the screen to black, swaps the scene, then fades back in.

const GAME_SCENE := "res://scenes/main.tscn"
const BACKGROUND := Color(0.0, 0.0, 0.02)  # also application/boot_splash/bg_color, so the splash has no seam
const LOGO_HEIGHT := 0.25  # where the logo sits, as a share of the screen height, above the tip
const PLANET_HEIGHT := 0.74  # the same for the loading planet, under the tip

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
	if not loading_run:
		tw.tween_callback(func(): tree.change_scene_to_file(scene_path))
		tw.tween_interval(0.1)
		tw.tween_callback(_reveal.bind(layer, duration))
		return
	ResourceLoader.load_threaded_request(GAME_SCENE)
	tw.tween_callback(_open_run.bind(tree))
	loading = LoadingPlanet.new()
	place(loading, PLANET_HEIGHT, rect)
	loading.finished.connect(_reveal.bind(layer, duration), CONNECT_ONE_SHOT)


## Swaps to the game scene once it is loaded. Another thread loads it from the start of the fade, because that
## takes about a second and the loading planet stood still for it.
static func _open_run(tree: SceneTree) -> void:
	tree.change_scene_to_packed(await loaded_run(tree))


## The game scene that `go` asked for, after as many frames as its load takes.
static func loaded_run(tree: SceneTree) -> PackedScene:
	while ResourceLoader.load_threaded_get_status(GAME_SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	return ResourceLoader.load_threaded_get(GAME_SCENE) as PackedScene


## Adds `control` to `rect`, centred on `height` as a share of the screen height.
static func place(control: Control, height: float, rect: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	control.anchor_top = height
	control.anchor_bottom = height
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH  # text gets its real width only once it is in the tree
	control.grow_vertical = Control.GROW_DIRECTION_BOTH
	rect.add_child(control)


## Fades the cover away and frees it.
static func _reveal(layer: CanvasLayer, duration: float) -> void:
	if loading != null:  # a run is ready
		MenuMusic.fade_out()
	loading = null
	var tw := layer.create_tween()
	tw.tween_property(layer.get_child(0), "modulate:a", 0.0, duration)
	tw.tween_callback(layer.queue_free)


## The black screen over a scene change, with the logo and a tip on it when `with_tip`. No colony is loaded yet, so
## only the always-unlocked tips show.
static func cover(with_tip: bool) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = BACKGROUND
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(rect)
	if with_tip:
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		centre.add_child(TipViews.row(Tips.random({}, not GameSession.tutorial), Tips.LOADING_PREFIX, true))
		rect.add_child(centre)
		place(GameLogo.new(), LOGO_HEIGHT, rect)
	return layer
