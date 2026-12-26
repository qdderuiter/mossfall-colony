extends Node3D
## Sets up a run: generates the world, spawns the player, wires the HUD. The game logic lives in
## the hidden 2D `Logic` layer (World, Objects with the players and buildings); everything
## you see is 3D: terrain chunks, sun, camera and the stop-gap views. A run starts new, or from
## `GameSession.pending_load` (a save); this node also writes saves and owns the pause menu.

const HOST_TOAST_SECONDS := 8.0  # long enough to read the port out to a friend
# share of the load done after each step, for the loading screen (#725)
const LOADED_WORLD_GEN := 0.1
const LOADED_TERRAIN := 0.42
const LOADED_WORLD := 0.48
const LOADED_VIEWS := 0.57
const LOADED_COVER := 0.88

@export var world_seed := 0  # 0 = random each run
## Names of the `_steps` to build, with what those need. Empty builds the whole run, as the game does; the tutorial and
## an online session need all of it.
var build_only: Array[String] = []

@onready var world: World = $Logic/World
@onready var objects: Node2D = $Logic/Objects
@onready var hud = $HUD

var gen: WorldGen
var camera: CameraRig
var light: WorldLight
var views: StopgapViews
var cable_view: CableView
var meadow: MeadowScatter
var shore_scatter: ShoreScatter
var footprints: FootprintView
var forage_view: ForageView
var finds_view: FindsView
var poi_view: PoiView
var survey_case_view: SurveyCaseView
var vent_view: VentView
var sky_drops_view: SkyDropsView
var forestry_view: ForestryView
var fauna_view: FaunaView
var milestone_decor: MilestoneDecor
var juice: Juice
var vein_sparkle: VeinSparkle
var status_lamps: StatusLamps
var settler_bubbles: SettlerBubbles
var pause_menu: PauseMenu
var photo_mode: PhotoMode
var creative_panel: CreativePanel
var tuning_panel: TuningPanel  # null in a release build
var goals: GoalTracker
var stats: Stats
var coop: Coop  # this screen's devices and the seats of players on other machines
var tutorial: Tutorial  # set in the tutorial level only, which is never saved
var playtime := 0.0  # real seconds this run has been played unpaused, over all its sessions
var seat := 0  # joined online: the slot of this screen's own colonist; 0 = the host or local play
var _loading: LoadingPlanet  # set behind a loading screen: _ready then lets frames through between its slow steps
var _save := {}  # while the run is built: the save it starts from, {} for a new run
var _built := false  # the boot reached its end; until then nothing is saved
var _own: Player  # the first player on this screen: the camera, HUD and sound follow them
var _intro_wanted := false
var _intro: IntroPlayback  # built by the last step, played once the run is done
var _slice_end := 0  # FrameBudget.loading_slice_end() of the loading-screen frame the build steps fill now


func _init() -> void:
	BootClock.start()


func _process(delta: float) -> void:
	if not GameClock.is_paused():
		playtime += delta
	if light == null:
		return
	light.comet_intensity = Weather.intensity_now("comet")
	light.eclipse_factor = Weather.intensity_now("eclipse")
	light.star_rain_intensity = Weather.intensity_now("star_rain")
	light.set_daylight(GameClock.daylight())
	if camera != null and camera.player != null:
		var focus := Space.to_3d(camera.player.global_position)
		light.set_clouds(GameClock.elapsed, Vector2(focus.x, focus.z))
	var sky := Weather.haze_now()
	light.set_haze(sky.color, sky.strength)


## The run as a list of steps, in the order they are built. That order carries meaning: of two nodes the later one gets
## a key first, and a step may use what an earlier one made.
## `needs` names the earlier steps whose parts a step uses. A part that is not built stays null.
## Each step returns true at its end. A script error returns early, so `_ready` can tell and stop the boot.
func _steps() -> Array[Dictionary]:
	return [
		{"name": "world", "needs": [], "build": _build_world},
		{"name": "light", "needs": ["world"], "build": _build_light},
		{"name": "views", "needs": ["world"], "build": _build_views},
		{"name": "traffic", "needs": ["views"], "build": _build_traffic},
		{"name": "cover", "needs": ["views"], "build": _build_cover},
		{"name": "map_views", "needs": ["views"], "build": _build_map_views},
		{"name": "decor", "needs": ["cover"], "build": _build_decor},
		{"name": "effects", "needs": ["views"], "build": _build_effects},
		{"name": "players", "needs": ["world"], "build": _build_players},
		{"name": "goals", "needs": ["world"], "build": _build_goals},
		{"name": "camera", "needs": ["players"], "build": _build_camera},
		{"name": "lamps", "needs": ["camera"], "build": _build_lamps},
		{"name": "weather", "needs": ["camera"], "build": _build_weather},
		{"name": "travel", "needs": ["camera"], "build": _build_travel},
		{"name": "sound", "needs": ["camera"], "build": _build_sound},
		{"name": "pause_menu", "needs": ["world"], "build": _build_pause_menu},
		{"name": "coop", "needs": ["views", "players", "goals", "pause_menu"], "build": _build_coop},
		{"name": "sleep", "needs": ["goals"], "build": _build_sleep},
		{"name": "creative", "needs": ["players"], "build": _build_creative},  # after the pause menu, so Esc closes it first
		{"name": "tuning", "needs": ["players"], "build": _build_tuning},
		{"name": "photo", "needs": ["camera"], "build": _build_photo},  # last of the panels, so it gets every key first while open
		{"name": "intro", "needs": ["light", "views", "effects", "camera", "sound"], "build": _build_intro},
	]


## The steps this boot builds: all of them, or those in `build_only` with everything they need.
func _wanted_steps() -> Array[Dictionary]:
	var steps := _steps()
	if build_only.is_empty():
		return steps
	var names := build_only.duplicate()
	var wanted: Array[Dictionary] = []
	for i in range(steps.size() - 1, -1, -1):  # backwards: a step needs only earlier ones
		if steps[i].name in names:
			names.append_array(steps[i].needs)
			wanted.push_front(steps[i])
	for step_name in names:
		assert(wanted.any(func(step: Dictionary) -> bool: return step.name == step_name), "the run has no step '%s'" % step_name)
	return wanted


## Without a loading screen this returns with the run built; with one it takes several frames and ends with
## `_loading.finish()`. The run stands still until then.
func _ready() -> void:
	BootClock.step("scene and HUD")
	_loading = Transition.loading if is_instance_valid(Transition.loading) else null
	if _loading != null:
		process_mode = Node.PROCESS_MODE_DISABLED  # a half-built run must not process or take input
	_save = GameSession.pending_load
	GameSession.pending_load = {}
	_intro_wanted = GameSession.play_intro
	GameSession.play_intro = false
	if GameSession.tutorial:
		GameSession.tutorial = false
		tutorial = Tutorial.new()
		tutorial.main = self
		add_child(tutorial)  # sets the rules the world is made with
	GameSession.menu_open = false
	InputSetup.set_menu_pad(false)
	Tuning.load_at_start(get_tree().current_scene == self)  # not a run a test or a tool builds
	GameClock.elapsed = 0.0
	GameClock.clear_speed_overrides()  # a seated player's 4x must not outlive the scene it was set in
	GameClock.set_speed_index(1 if _loading == null else 0)
	for step in _wanted_steps():
		var build: Callable = step.build
		if await build.call() != true:
			return  # a script error ended the step: like one here, it ends the boot
	# no frame from here on: one would let the run play unseen under the loading screen
	GameClock.day_started.connect(_on_day_started)
	if GameSession.host_online and tutorial == null:
		GameSession.host_online = false  # loading another save ends the session and does not open a new one
		_open_to_network.call_deferred()  # the session node can't join the root while the scene is being set up
	BootClock.step("intro")
	print("World seed: ", gen.seed_value)
	BootClock.finish()
	_save = {}
	_built = true
	if _loading != null:
		process_mode = Node.PROCESS_MODE_INHERIT
		GameClock.set_speed_index(1)
	if _intro != null:
		_intro.play()
	if tutorial != null:
		tutorial.begin(_own)
	if _loading != null:
		_loading.finish()


## The map, the ground and the world on it, with the first buildings or those of the save.
func _build_world() -> bool:
	var menu_seed := GameSession.world_seed if tutorial == null else Tutorial.SEED
	var run_seed := world_seed if world_seed != 0 else menu_seed
	var s := int(_save.world.seed) if not _save.is_empty() else (run_seed if run_seed != 0 else randi())
	if not _save.is_empty():
		GameSession.set_rules(_save.world.get("rules", {}))  # no rules: Standard
		playtime = SaveSystem.playtime_of(_save)
	# A save keeps the map it was made with; one from before the number has the first generator's.
	var gen_version := WorldGen.VERSION if _save.is_empty() else int(_save.world.get("gen_version", WorldGen.FIRST_VERSION))
	if _loading != null:
		PropView.load_models_ahead()  # read while the map is made below; `views.setup` takes them
	await _run_off_main(func() -> void:
		gen = WorldGen.made(s, int(GameSession.rules["map_size"]), float(GameSession.rules["resource_richness"]), gen_version), LOADED_WORLD_GEN)
	BootClock.step("map")
	world.objects_parent = objects
	world.mirror_mode = bool(_save.get("mirror", false))  # a run joined online (see NetSession); never in a save file
	var terrain_view := TerrainView.new()
	await _run_off_main(terrain_view.setup.bind(gen), LOADED_TERRAIN)  # most of the world build, and not in the tree yet
	BootClock.step("terrain")
	await world.build(gen, terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_WORLD)
	if _save.is_empty():
		var cid := GameSession.colony_identity()
		world.set_colony_identity(str(cid["name"]), int(cid["emblem"]), int(cid["palette"]))
		world.place_building("crash_pod", gen.spawn_cell)  # a save already holds the pod
		world.daily.place_board()
		world.letters.place_mailbox()
		SignalSpire.stand_broken(world)
	else:
		world.restore(_save.world)
		SignalSpire.stand_broken(world, _saved_player_cells(_save))  # saves from before #854 may have none
		GameSession.set_colony_identity(world.colony_name, world.colony_emblem, world.colony_palette)
		GameClock.sync_day()
	$Terrain.add_child(world.terrain_view)
	BootClock.step("first buildings or save, terrain into the tree")
	return true


func _build_light() -> bool:
	light = WorldLight.new()
	add_child(light)
	add_child(AutoQuality.new())
	BootClock.step("light")
	return true


func _build_views() -> bool:
	views = StopgapViews.new()
	add_child(views)
	await views.setup(world, world.terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_VIEWS)
	BootClock.step("views")
	return true


## Roads, trucks, the trade ship and the power cables.
func _build_traffic() -> bool:
	var road_view := RoadView.new()
	add_child(road_view)
	road_view.setup(world, world.terrain_view)
	var truck_view := TruckView.new()
	add_child(truck_view)
	truck_view.setup(world.terrain_view)
	var trade_ship_view := TradeShipView.new()
	add_child(trade_ship_view)
	trade_ship_view.setup(world)
	trade_ship_view.landed.connect(func() -> void: hud.show_message("A trade ship has landed at your pad"))
	cable_view = CableView.new()
	add_child(cable_view)
	cable_view.setup(world, world.terrain_view)
	cable_view.poles_turned.connect(views.buildings.turn_poles)
	BootClock.step("road, truck, trade ship and cable views")
	await _breathe()
	return true


## The plants and stones that cover the ground.
func _build_cover() -> bool:
	meadow = MeadowScatter.new()
	add_child(meadow)
	await meadow.setup(world, world.terrain_view, views.yard, get_tree() if _loading != null else null)
	BootClock.step("meadow")
	await _breathe()
	shore_scatter = ShoreScatter.new()
	add_child(shore_scatter)
	await shore_scatter.setup(world, world.terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_COVER)
	BootClock.step("shore")
	return true


## What lies, grows and walks on the map: footprints, wild plants, finds, sites, vents, sky drops, saplings and animals.
func _build_map_views() -> bool:
	footprints = FootprintView.new()
	add_child(footprints)
	footprints.setup(world, world.terrain_view, views.yard)
	forage_view = ForageView.new()
	add_child(forage_view)
	forage_view.setup(world, world.terrain_view)
	BootClock.step("footprint and forage views")
	await _breathe()
	finds_view = FindsView.new()
	add_child(finds_view)
	finds_view.setup(world, world.terrain_view)
	BootClock.step("finds view")
	poi_view = PoiView.new()
	add_child(poi_view)
	poi_view.setup(world, world.terrain_view)
	BootClock.step("site view")
	survey_case_view = SurveyCaseView.new()
	add_child(survey_case_view)
	survey_case_view.setup(world, world.terrain_view)
	vent_view = VentView.new()
	add_child(vent_view)
	vent_view.setup(world, world.terrain_view)
	BootClock.step("vent view")
	sky_drops_view = SkyDropsView.new()
	add_child(sky_drops_view)
	sky_drops_view.setup(world, world.terrain_view)
	forestry_view = ForestryView.new()
	add_child(forestry_view)
	forestry_view.setup(world, world.terrain_view)
	BootClock.step("sky drop and forestry views")
	fauna_view = FaunaView.new()
	add_child(fauna_view)
	fauna_view.setup(world, world.terrain_view)
	BootClock.step("fauna view")
	await _breathe()
	return true


func _build_decor() -> bool:
	milestone_decor = MilestoneDecor.new()
	add_child(milestone_decor)
	milestone_decor.setup(world, world.terrain_view, meadow)
	BootClock.step("milestone decor")
	return true


func _build_effects() -> bool:
	juice = Juice.new()
	add_child(juice)
	juice.setup(world, world.terrain_view)
	hud.juice = juice
	vein_sparkle = VeinSparkle.new()
	add_child(vein_sparkle)
	vein_sparkle.setup(world, views.props)
	BootClock.step("juice and vein sparkle")
	return true


func _build_players() -> bool:
	seat = int(_save.get("seat", 0))
	_own = _spawn_players(_save)
	BootClock.step("players")
	await _breathe()
	return true


## Statistics, the colony log and sleeping through the night.
func _build_goals() -> bool:
	stats = Stats.new()
	stats.name = "Stats"
	add_child(stats)
	stats.setup(world)
	world.stats = stats
	if not _save.is_empty():
		stats.from_save(_save.world.get("stats", {}))  # an old save has none: the buffers start empty
	goals = GoalTracker.new()
	goals.name = "Goals"
	add_child(goals)
	goals.setup(world)
	world.goals = goals
	if _save.is_empty():
		goals.refresh()
	else:
		goals.from_save(_save.world.get("goals", {}))  # an old save has none: starts empty, builds tick quietly
	var sleep := NightSleep.new()
	sleep.name = "NightSleep"
	add_child(sleep)
	sleep.setup(world)
	world.sleep = sleep
	hud.set_goals(goals)
	hud.set_stats(stats)
	if not _save.is_empty() and hud.world_map != null:
		hud.world_map.load_pins(_save.get("map_pins", []))
	BootClock.step("stats, goals and sleep")
	return true


func _build_camera() -> bool:
	camera = CameraRig.new()
	camera.player = _own
	camera.terrain = world.terrain_view
	var rect := world.map_rect()
	camera.limit = Rect2(Space.to_3d(rect.position).x, Space.to_3d(rect.position).z,
		rect.size.x * Space.PX_TO_M, rect.size.y * Space.PX_TO_M)
	add_child(camera)
	if juice != null:
		juice.camera = camera
	BootClock.step("camera")
	return true


## The lamps over the machines and the speech bubbles of the settlers.
func _build_lamps() -> bool:
	status_lamps = StatusLamps.new()
	status_lamps.name = "StatusLamps"
	add_child(status_lamps)
	status_lamps.setup(world, world.terrain_view, camera)
	hud.status_lamps = status_lamps
	settler_bubbles = SettlerBubbles.new()
	settler_bubbles.name = "SettlerBubbles"
	add_child(settler_bubbles)
	settler_bubbles.setup(world, camera, status_lamps)
	BootClock.step("status lamps and settler bubbles")
	await _breathe()
	world.colony.wishes.granted.connect(_on_wish_granted)
	return true


func _build_weather() -> bool:
	var weather_fx := WeatherFx.new()
	weather_fx.name = "WeatherFx"
	weather_fx.camera = camera
	weather_fx.terrain = world.terrain_view
	weather_fx.world = world
	add_child(weather_fx)
	BootClock.step("weather effects")
	await _breathe()
	return true


## Beacon trips: the camera goes along, and the screen fades.
func _build_travel() -> bool:
	_own.travel.arrived.connect(camera.snap_to_target)
	var beacon_fade := BeaconFade.new()  # one player only: the one the camera follows
	beacon_fade.name = "BeaconFade"
	beacon_fade.travel = _own.travel
	add_child(beacon_fade)
	BootClock.step("beacon fade")
	return true


func _build_sound() -> bool:
	var ambience := Ambience.new()
	ambience.name = "Ambience"
	ambience.world = world
	ambience.player = _own
	ambience.camera = camera
	add_child(ambience)
	BootClock.step("ambience")
	await _breathe()
	var music := Music.new()
	music.name = "Music"
	add_child(music)
	BootClock.step("music")
	await _breathe()
	return true


func _build_pause_menu() -> bool:
	pause_menu = PauseMenu.new()
	pause_menu.main = self
	add_child(pause_menu)
	BootClock.step("pause menu")
	return true


func _build_coop() -> bool:
	coop = Coop.new()
	coop.name = "Coop"
	add_child(coop)
	coop.setup(self)
	world.sleep.coop = coop
	coop.away_from_save(_save.get("away_players", {}))  # an old save has none
	BootClock.step("coop")
	return true


## What the screen shows of a slept night: the dimming, and the summary at dawn.
func _build_sleep() -> bool:
	var sleep_fade := SleepFade.new()
	sleep_fade.name = "SleepFade"
	sleep_fade.sleep = world.sleep
	add_child(sleep_fade)
	var dawn_card := DawnCard.new()  # after the pause menu, so it gets a key first
	dawn_card.name = "DawnCard"
	add_child(dawn_card)
	dawn_card.toggled.connect(hud.event_dialog.set_covered)
	world.sleep.dawn.connect(dawn_card.open)
	BootClock.step("sleep fade and dawn card")
	return true


func _build_creative() -> bool:
	creative_panel = CreativePanel.new()
	creative_panel.name = "CreativePanel"
	creative_panel.main = self
	add_child(creative_panel)
	BootClock.step("creative panel")
	return true


func _build_tuning() -> bool:
	tuning_panel = TuningPanel.attach(self)
	BootClock.step("tuning panel")
	return true


func _build_photo() -> bool:
	photo_mode = PhotoMode.new()
	photo_mode.name = "PhotoMode"
	photo_mode.main = self
	add_child(photo_mode)
	BootClock.step("photo mode")
	await _breathe()
	return true


## The intro of a new game, and the last work behind the loading screen.
func _build_intro() -> bool:
	if _intro_wanted and _save.is_empty() and GameSettings.play_intro:
		_intro = IntroPlayback.new(self)
		add_child(_intro)  # builds the cinematic, which then waits on its black first frame
	if _loading != null:
		await _settle_views(_intro.opening_closer() if _intro != null else 1.0)
	return true


## Runs `work` as `FrameBudget.off_main` does, then shows `loaded` on the loading screen.
func _run_off_main(work: Callable, loaded: float) -> void:
	await FrameBudget.off_main(work, get_tree() if _loading != null else null)
	await _show_loaded(loaded)


func _show_loaded(share: float) -> void:
	if _loading != null:
		_loading.progress = share
		await _next_frame()


## Hands the loading screen a frame once the build steps since the last one have used up their share of it.
func _breathe() -> void:
	if _loading != null and FrameBudget.passed(_slice_end):
		await _next_frame()


func _next_frame() -> void:
	await get_tree().process_frame
	_slice_end = FrameBudget.loading_slice_end()


## Does behind the loading screen what the first frame of the run would otherwise do in view of the player: moves
## every rock, tree and machine to the detail tier the first picture asks for, which loads the far models, and lays
## the glimmer on the veins. `closer` is how many times nearer than the game camera that picture is taken. Each
## step gets a frame of its own.
func _settle_views(closer: float) -> void:
	await _breathe()
	views.set_view(Space.px_per_metre(camera) * closer, LodRule.view_forward(camera))
	await _next_frame()
	vein_sparkle.lay_out()


## Lets another player join this run, and says on screen whether that worked. Tests pass a free port on loopback.
func _open_to_network(port := NetSession.DEFAULT_PORT, bind_ip := "*") -> void:
	var session := NetSession.of(get_tree())
	var text := "Could not open port %d, so nobody can join this run" % port
	if session.host_run(self, port, bind_ip) == OK:
		var note := "The colony is full, so a friend can't join" if coop.free_index() == 0 \
				else "A friend can join from Multiplayer"
		text = "Hosting on port %d. %s" % [session.bound_port(), note]
	hud.show_message(text, HOST_TOAST_SECONDS)


func _saved_player_cells(save: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for saved: Dictionary in save.get("players", []):
		if saved.has("x") and saved.has("y"):
			cells.append(world.cell_of(Vector2(float(saved.x), float(saved.y))))
	return cells


## Player 1 (chosen on the character select screen) or every player in the save. Returns the first one on this screen.
func _spawn_players(save: Dictionary) -> Player:
	var saved: Array = save.get("players", [])
	if saved.is_empty():
		var c1 := GameSession.character_for(1)
		var starter := spawn_player(1, c1.suit, c1.accent)
		return starter
	var first: Player = null
	var seats: Array = save.get("seats", [])  # only a joined run has it: a slot may be empty in between
	for i in saved.size():
		var pd: Dictionary = saved[i]
		var index := int(seats[i]) if i < seats.size() else i + 1
		GameSession.set_character(index, str(pd.get("character", Characters.PRESETS[0].id)))
		var c := GameSession.character_for(index)
		var p := spawn_player(index, c.suit, c.accent)
		p.from_save(pd)
		if first == null and is_on_screen(p.player_index):
			first = p
	return first


func spawn_player(index: int, suit: Color, accent: Color) -> Player:
	var p := Player.new()
	p.name = "Player%d" % index
	p.player_index = index
	p.suit_color = suit
	p.accent_color = accent
	p.world = world
	p.owns_screen = index == (seat if seat != 0 else 1)
	p.add_to_group("players")
	p.global_position = world.center_of(gen.spawn_cell + Vector2i(0, 1)) + Vector2((index - 1) * 40, 8)
	p.settler_bark_requested.connect(_on_settler_bark)
	objects.add_child(p)
	if is_on_screen(index):
		hud.add_player(p)
	if views != null:
		views.add_player(p)
	if coop != null:  # a player joining mid-run; the run's first players are adopted in Coop.setup
		coop.adopt(p)
	return p


## Is slot `index` played at this screen? False for the other side of an online run.
func is_on_screen(index: int) -> bool:
	if seat != 0:
		return index == seat
	return coop == null or not coop.remotes.has(index)


func _unhandled_input(event: InputEvent) -> void:
	if GameSession.menu_open or GameSession.typing:
		return
	if event.is_action_pressed("quick_save"):
		autosave()
	elif event.is_action_pressed("quick_load") and tutorial == null:  # the tutorial leads to a new game
		if SaveSystem.read(SaveSystem.AUTOSAVE).is_empty():
			hud.show_message("No quick save yet")
		else:
			load_slot(SaveSystem.AUTOSAVE)


func _on_day_started(_day: int) -> void:
	autosave()


## A settler's wish came true: a thank-you bubble over them and a toast.
func _on_wish_granted(s: Settler, w: Dictionary) -> void:
	var thanks: String = w.thanks
	settler_bubbles.say(s, thanks)
	hud.show_message("%s: %s. %s" % [s.settler_name, thanks, Wishes.reward_text(w)])


## Sitting near a settler triggers a short speech bubble bark.
func _on_settler_bark(s: Settler, text: String) -> void:
	if settler_bubbles != null:
		settler_bubbles.say(s, text)


# --- Saving and loading -------------------------------------------------------

## The whole run as JSON-safe data: the world, every player and the line the slot list shows.
func save_data() -> Dictionary:
	var list: Array[Dictionary] = []
	var players := get_tree().get_nodes_in_group("players")
	players.sort_custom(func(a: Player, b: Player) -> bool: return a.player_index < b.player_index)
	for p: Player in players:
		list.append(p.to_save())
	return {"world": world.snapshot(), "playtime": playtime, "players": list, "map_pins": hud.world_map.pins_to_save() if hud != null and hud.world_map != null else [],
		"summary": {"day": GameClock.day_number(),
		"minutes": GameClock.minutes_of_day(), "buildings": world.buildings.size(),
		"settlers": world.colony.settlers.size(),
		"colony_name": world.colony_name,
		"colony_flag": {"emblem": world.colony_emblem, "palette": world.colony_palette}}}


## Writes the run into `slot` and tells the player.
func save_to(slot: int) -> bool:
	if world.mirror_mode:
		return false
	if tutorial != null:
		hud.show_message(Tutorial.NOT_SAVED)
		return false
	if not _built:  # what is there of the run must not replace the save it came from
		hud.show_message("Could not save")
		return false
	var ok := SaveSystem.write(slot, coop.park_remotes(save_data()) if coop != null else save_data()) == OK
	hud.show_message("Saved" if ok else "Could not save")
	return ok


## Saves into the autosave slot (also used by F5, dawn and quitting).
func autosave() -> bool:
	return save_to(SaveSystem.AUTOSAVE)


## Starts over from `d` (a SaveSystem.read result) by reloading the scene.
func load_data(d: Dictionary) -> void:
	GameSession.pending_load = d
	get_tree().reload_current_scene()


## Loads a slot, or says it can't.
func load_slot(slot: int) -> void:
	var d := SaveSystem.read(slot)
	if d.is_empty():
		hud.show_message("Nothing to load")
		return
	load_data(d)
