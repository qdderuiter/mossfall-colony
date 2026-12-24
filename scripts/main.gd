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
var goals: GoalTracker
var stats: Stats
var coop: Coop  # local co-op: devices, joining and leaving
var tutorial: Tutorial  # set in the tutorial level only, which is never saved
var playtime := 0.0  # real seconds this run has been played unpaused, over all its sessions
var seat := 0  # joined online: the slot of this screen's own colonist; 0 = the host or local play
var _loading: LoadingPlanet  # set behind a loading screen: _ready then lets frames through between its slow steps
var _slice_end := 0  # FrameBudget.loading_slice_end() of the loading-screen frame the build steps fill now


func _process(delta: float) -> void:
	if not GameClock.is_paused():
		playtime += delta
	light.comet_intensity = Weather.intensity_now("comet")
	light.eclipse_factor = Weather.intensity_now("eclipse")
	light.star_rain_intensity = Weather.intensity_now("star_rain")
	light.set_daylight(GameClock.daylight())
	if camera.player != null:
		var focus := Space.to_3d(camera.player.global_position)
		light.set_clouds(GameClock.elapsed, Vector2(focus.x, focus.z))
	var sky := Weather.haze_now()
	light.set_haze(sky.color, sky.strength)


## Without a loading screen this returns with the run built; with one it takes several frames and ends with
## `_loading.finish()`. The run stands still until then.
func _ready() -> void:
	_loading = Transition.loading if is_instance_valid(Transition.loading) else null
	if _loading != null:
		process_mode = Node.PROCESS_MODE_DISABLED  # a half-built run must not process or take input
	var save := GameSession.pending_load
	GameSession.pending_load = {}
	var intro_wanted := GameSession.play_intro
	GameSession.play_intro = false
	if GameSession.tutorial:
		GameSession.tutorial = false
		tutorial = Tutorial.new()
		tutorial.main = self
		add_child(tutorial)  # sets the rules the world is made with
	var same_screen := GameSession.same_screen and tutorial == null
	if tutorial == null:  # the new game after the tutorial still wants it
		GameSession.same_screen = false
	GameSession.menu_open = false
	InputSetup.set_menu_pad(false)
	GameClock.elapsed = 0.0
	GameClock.clear_speed_overrides()  # a seated player's 4x must not outlive the scene it was set in
	GameClock.set_speed_index(1 if _loading == null else 0)
	var menu_seed := GameSession.world_seed if tutorial == null else Tutorial.SEED
	var run_seed := world_seed if world_seed != 0 else menu_seed
	var s := int(save.world.seed) if not save.is_empty() else (run_seed if run_seed != 0 else randi())
	if not save.is_empty():
		GameSession.set_rules(save.world.get("rules", {}))  # no rules: Standard
		playtime = SaveSystem.playtime_of(save)
	# A save keeps the map it was made with; one from before the number has the first generator's.
	var gen_version := WorldGen.VERSION if save.is_empty() else int(save.world.get("gen_version", WorldGen.FIRST_VERSION))
	if _loading != null:
		PropView.load_models_ahead()  # read while the map is made below; `views.setup` takes them
	await _run_off_main(func() -> void:
		gen = WorldGen.made(s, int(GameSession.rules["map_size"]), float(GameSession.rules["resource_richness"]), gen_version), LOADED_WORLD_GEN)
	world.objects_parent = objects
	world.mirror_mode = bool(save.get("mirror", false))  # a run joined online (see NetSession); never in a save file
	var terrain_view := TerrainView.new()
	await _run_off_main(terrain_view.setup.bind(gen), LOADED_TERRAIN)  # most of the world build, and not in the tree yet
	await world.build(gen, terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_WORLD)
	if save.is_empty():
		var cid := GameSession.colony_identity()
		world.set_colony_identity(str(cid["name"]), int(cid["emblem"]), int(cid["palette"]))
		world.place_building("crash_pod", gen.spawn_cell)  # a save already holds the pod
		world.daily.place_board()
		world.letters.place_mailbox()
	else:
		world.restore(save.world)
		GameSession.set_colony_identity(world.colony_name, world.colony_emblem, world.colony_palette)
		GameClock.sync_day()
	$Terrain.add_child(world.terrain_view)
	light = WorldLight.new()
	add_child(light)
	add_child(AutoQuality.new())
	views = StopgapViews.new()
	add_child(views)
	await views.setup(world, world.terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_VIEWS)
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
	await _breathe()
	meadow = MeadowScatter.new()
	add_child(meadow)
	await meadow.setup(world, world.terrain_view, views.yard, get_tree() if _loading != null else null)
	await _breathe()
	shore_scatter = ShoreScatter.new()
	add_child(shore_scatter)
	await shore_scatter.setup(world, world.terrain_view, get_tree() if _loading != null else null)
	await _show_loaded(LOADED_COVER)
	footprints = FootprintView.new()
	add_child(footprints)
	footprints.setup(world, world.terrain_view, views.yard)
	forage_view = ForageView.new()
	add_child(forage_view)
	forage_view.setup(world, world.terrain_view)
	await _breathe()
	finds_view = FindsView.new()
	add_child(finds_view)
	finds_view.setup(world, world.terrain_view)
	poi_view = PoiView.new()
	add_child(poi_view)
	poi_view.setup(world, world.terrain_view)
	vent_view = VentView.new()
	add_child(vent_view)
	vent_view.setup(world, world.terrain_view)
	sky_drops_view = SkyDropsView.new()
	add_child(sky_drops_view)
	sky_drops_view.setup(world, world.terrain_view)
	forestry_view = ForestryView.new()
	add_child(forestry_view)
	forestry_view.setup(world, world.terrain_view)
	fauna_view = FaunaView.new()
	add_child(fauna_view)
	fauna_view.setup(world, world.terrain_view)
	await _breathe()
	milestone_decor = MilestoneDecor.new()
	add_child(milestone_decor)
	milestone_decor.setup(world, world.terrain_view, meadow)
	juice = Juice.new()
	add_child(juice)
	juice.setup(world, world.terrain_view)
	hud.juice = juice
	vein_sparkle = VeinSparkle.new()
	add_child(vein_sparkle)
	vein_sparkle.setup(world, views.props)
	seat = int(save.get("seat", 0))
	var own := _spawn_players(save)  # the camera, HUD and sound of this screen follow them
	await _breathe()
	stats = Stats.new()
	stats.name = "Stats"
	add_child(stats)
	stats.setup(world)
	world.stats = stats
	if not save.is_empty():
		stats.from_save(save.world.get("stats", {}))  # an old save has none: the buffers start empty
	goals = GoalTracker.new()
	goals.name = "Goals"
	add_child(goals)
	goals.setup(world)
	world.goals = goals
	if save.is_empty():
		goals.refresh()
	else:
		goals.from_save(save.world.get("goals", {}))  # an old save has none: starts empty, builds tick quietly
	var sleep := NightSleep.new()
	sleep.name = "NightSleep"
	add_child(sleep)
	sleep.setup(world)
	world.sleep = sleep
	hud.set_goals(goals)
	hud.set_stats(stats)
	if not save.is_empty() and hud.world_map != null:
		hud.world_map.load_pins(save.get("map_pins", []))
	camera = CameraRig.new()
	camera.player = own
	camera.terrain = world.terrain_view
	var rect := world.map_rect()
	camera.limit = Rect2(Space.to_3d(rect.position).x, Space.to_3d(rect.position).z,
		rect.size.x * Space.PX_TO_M, rect.size.y * Space.PX_TO_M)
	add_child(camera)
	juice.camera = camera
	status_lamps = StatusLamps.new()
	status_lamps.name = "StatusLamps"
	add_child(status_lamps)
	status_lamps.setup(world, world.terrain_view, camera)
	hud.status_lamps = status_lamps
	settler_bubbles = SettlerBubbles.new()
	settler_bubbles.name = "SettlerBubbles"
	add_child(settler_bubbles)
	settler_bubbles.setup(world, camera, status_lamps)
	await _breathe()
	world.colony.wishes.granted.connect(_on_wish_granted)
	var weather_fx := WeatherFx.new()
	weather_fx.name = "WeatherFx"
	weather_fx.camera = camera
	weather_fx.terrain = world.terrain_view
	weather_fx.world = world
	add_child(weather_fx)
	await _breathe()
	own.travel.arrived.connect(camera.snap_to_target)
	var beacon_fade := BeaconFade.new()  # one player only: the one the camera follows
	beacon_fade.name = "BeaconFade"
	beacon_fade.travel = own.travel
	add_child(beacon_fade)
	var ambience := Ambience.new()
	ambience.name = "Ambience"
	ambience.world = world
	ambience.player = own
	ambience.camera = camera
	add_child(ambience)
	await _breathe()
	var music := Music.new()
	music.name = "Music"
	add_child(music)
	await _breathe()
	pause_menu = PauseMenu.new()
	pause_menu.main = self
	add_child(pause_menu)
	coop = Coop.new()
	coop.name = "Coop"
	coop.same_screen = same_screen
	add_child(coop)
	coop.setup(self)
	world.sleep.coop = coop
	coop.left_from_save(save.get("left_players", {}))  # an old save has none
	coop.away_from_save(save.get("away_players", {}))  # likewise
	coop.set_aside_player_2()
	var sleep_fade := SleepFade.new()
	sleep_fade.name = "SleepFade"
	sleep_fade.sleep = world.sleep
	add_child(sleep_fade)
	var dawn_card := DawnCard.new()  # after the pause menu, so it gets a key first
	dawn_card.name = "DawnCard"
	add_child(dawn_card)
	dawn_card.toggled.connect(hud.event_dialog.set_covered)
	world.sleep.dawn.connect(dawn_card.open)
	creative_panel = CreativePanel.new()  # after the pause menu, so Esc closes it first
	creative_panel.name = "CreativePanel"
	creative_panel.main = self
	add_child(creative_panel)
	photo_mode = PhotoMode.new()  # last, so it gets every key first while open
	photo_mode.name = "PhotoMode"
	photo_mode.main = self
	add_child(photo_mode)
	await _breathe()
	var intro: IntroPlayback = null
	if intro_wanted and save.is_empty() and GameSettings.play_intro:
		intro = IntroPlayback.new(self)
		add_child(intro)  # builds the cinematic, which then waits on its black first frame
	if _loading != null:
		await _settle_views(intro.opening_closer() if intro != null else 1.0)
	# no frame from here on: one would let the run play unseen under the loading screen
	GameClock.day_started.connect(_on_day_started)
	if GameSession.host_online and tutorial == null:
		GameSession.host_online = false  # loading another save ends the session and does not open a new one
		var open := _open_to_steam if GameSession.host_on_steam else _open_to_network
		open.call_deferred()  # the session node can't join the root while the scene is being set up
	print("World seed: ", s)
	if _loading != null:
		process_mode = Node.PROCESS_MODE_INHERIT
		GameClock.set_speed_index(1)
	if intro != null:
		intro.play()
	if tutorial != null:
		tutorial.begin(own)
	if _loading != null:
		_loading.finish()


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
		# A loaded save may already hold a local player 2; a friend would then be refused as full.
		var note := "The colony is full, so a friend can't join" if coop.free_index() == 0 \
				else "A friend can join from Co-op"
		text = "Hosting on port %d. %s" % [session.bound_port(), note]
	_announce_hosting(text)


## Lets invited Steam friends join this run, and says on screen whether that worked.
func _open_to_steam() -> void:
	var problem: String = await NetSession.of(get_tree()).host_steam(self)
	if problem != "":
		_announce_hosting("%s, so nobody can join this run" % problem)
	elif coop.free_index() == 0:
		_announce_hosting("Open on Steam. The colony is full, so a friend can't join")
	else:
		_announce_hosting("Open on Steam. Invite friends from the pause menu")


func _announce_hosting(text: String) -> void:
	if coop.aside_note != "":  # there is one toast, and this one replaces it
		text += "\n" + coop.aside_note
	hud.show_message(text, HOST_TOAST_SECONDS)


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
	settler_bubbles.say(s, text)


# --- Saving and loading -------------------------------------------------------

## The whole run as JSON-safe data: the world, every player (present or left) and the line the slot list shows.
func save_data() -> Dictionary:
	var list: Array[Dictionary] = []
	var players := get_tree().get_nodes_in_group("players")
	players.sort_custom(func(a: Player, b: Player) -> bool: return a.player_index < b.player_index)
	for p: Player in players:
		list.append(p.to_save())
	return {"world": world.snapshot(), "playtime": playtime, "players": list, "left_players": coop.left_to_save(), "map_pins": hud.world_map.pins_to_save() if hud != null and hud.world_map != null else [],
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
	var ok := SaveSystem.write(slot, coop.park_remotes(save_data())) == OK
	hud.show_message("Saved" if ok else "Could not save")
	return ok


## Saves into the autosave slot (also used by F5, dawn and quitting).
func autosave() -> bool:
	return save_to(SaveSystem.AUTOSAVE)


## Starts over from `d` (a SaveSystem.read result) by reloading the scene.
func load_data(d: Dictionary) -> void:
	GameSession.pending_load = d
	GameSession.same_screen = coop.same_screen  # the two at this screen load it together
	get_tree().reload_current_scene()


## Loads a slot, or says it can't.
func load_slot(slot: int) -> void:
	var d := SaveSystem.read(slot)
	if d.is_empty():
		hud.show_message("Nothing to load")
		return
	load_data(d)
