extends Node
## Saves a screenshot of the game after a few seconds. Needs a display (not --headless):
##   godot --path . res://tests/screenshot.tscn -- out=/tmp/shot.png seed=42 zoom=1.25
## Optional: char=<preset id> to play as that colonist, walk=<left|right|up|down>,
## mine=<left|right|up|down> to swing at the nearest deposit from that side; with at=<x>,<y> from that cell instead.
## photo=<filter index> enters photo mode (dof=0, photo_tilt=, photo_yaw=, photo_roll= adjust the view); with photo_save=1
## `out` gets the picture photo mode saves, one per filter for photo=0,1,2,3.
## help=1 opens the H help panel. pause=1 opens the pause menu (Esc).
## keys=p1_use:J,p1_build:I rebinds those actions before the run starts.
## tips=1 (with pause=1) opens the Tips page. settings_tab=2 (with pause=1) opens Settings on that tab; rebind=p1_build then presses Z for that action.
## paused=1 gives no input and stops the clock without a menu, e.g. with region=shore.
## region=<plains|jungle|highlands|shore> to start in the busiest spot of that region.
## wind_strength=<metres> to preview foliage motion (day 0.03, dust storm 0.08).
## at=<x>,<y> stands the player on that cell. picked=1 picks every wild plant on screen first.
## ghost=<building id> starts placing it in front of the player (ghost_bad=1: on water, ghost_deposit=<type|none>: target deposit or empty ground, rot=<0..3>, turns=<n>: press rotate n times).
## drill_name=0 and drill_icon=0 turn off the matching DRILL DEPOSIT gameplay setting for the shot (not saved).
## reach=<n> (with ghost) puts a power pole far from the crash pod and the ghost n cells east of it. Leave the clock running (no speed=0),
## so the cursor follows the player to the faced cell.
## cables=<laid|ghost|bad> builds two linked poles with machines, a powered cable run and one without a source, on open
## ground; ghost holds a cable from a smelter to a crate, bad ends it on open ground. Without the building only the poles stand.
## cables=<turbine|turbine_laid> is a cable from a pole to the free cell behind a wind turbine, being laid or laid.
## cables=line is three poles in a slanting line with a smelter at one end.
## fish=1 stands at the nearest lake shore with a rod and casts, so the float is on the water.
## charge=<0..1> (with fish=1) holds the cast power bar that full instead; catch=<fish item> opens its catch card.
## cast=0 (with fish=1) leaves the line in: the player only stands at the shore with the rod.
## scan=<0..1> (or scan=1 for 0.17) equips a scanner, fires a pulse and steps the 1.2 s ring decal to that fraction.
## ore=<deposit type> (with scan=) picks that mineral before the pulse. picker=1 then opens the ore list with its key.
## drag=<n> (with ghost) drag-places a row of n buildings to the right, then leaves the ghost after the row.
## settlers=<n> (with demo=1) adds a habitat with n settlers; at night they are indoors and the windows glow.
## sleep=1 (with settlers=1, which leaves a bed free) puts player 1 to bed; elapsed=432 is 22:00, elapsed=605 is 04:00.
## rules=<preset id> starts the run with those GameRules, e.g. rules=creative.
## charter=ask|workshop|garden|survey (with settlers=<n>) opens the colony charter choice, or starts with that charter.
## card=settler|visitor (with settlers=<n>) opens the settler card of the first settler, or of a new visitor waiting in the yard.
## mood=happy|unhappy (with card=settler) feeds or starves that settler; happy also furnishes its home.
## decor=1 (with settlers=<n>) puts a lamp post, bench, planter and fountain round that habitat.
## reward=1 (with settlers=3) grants three settlers their wish and stands the three reward decorations by the player.
## marks=<n> (with settlers=<n>) has a prospector mark n deposits, for the HUD deposit list.
## work=1 (with settlers=<n>) opens the Work panel.
## home=cottage|lodge (with settlers=<n>) upgrades that habitat; bed=1 puts a bed upgrade in the lodge; face=1 stands
## the player at its left wall so the upgrade hint shows. pantry=<n> fills its pantry, hungry=1 leaves its settlers hungry,
## home_bag=1 puts 6 biomass, 6 glass and 4 iron plate in the bag and home_panel=1 presses use on the home.
## vent=open|built stands the player below the geothermal vent nearest the crash pod and marks every vent seen (for the
## map pins; log=1 opens the journal on its Vents tab); built adds a tap on it and a hot spring beside it. It prints the cell, for an at= Before shot.
## spire_parts=<n> stands the player by the Signal spire with n parts in; -1 leaves its base broken.
## spire=<0..1> (with demo=1) stands the player by the Signal spire, fully stocked and charged that far (1 = signal sent).
## garden=1 (with demo=1) adds three garden plots at the seed, sprout and ripe stages. garden=all lays out nine on open ground
## instead (a row per crop, a column per stage) and stands the player between them.
## forestry=1 (with paused=1) puts a sprout, a young tree and a stump just below the player.
## rover=1 (with demo=1) parks a rover by the player; rover=drive puts the player in it. A revision without the rover ignores it.
## roads=1 (with demo=1) lays roads through the demo base: a long run, a crossing, a tee, corners, ends and a 2x2 patch.
## trade=1 (with demo=1) puts a trade pad with the ship landed beside the demo base; trade=panel also opens the offers.
## depots=1 (with demo=1) puts two depots on open ground near the demo base, joined by a road with a loaded truck on it, and
## stands the player beside them (depots=blocked takes a road cell out); a revision without the building shows only the road.
## turbine=1 (with demo=1) adds a wind turbine beside the player; on a revision without the building it adds nothing.
## buddy=1 gives the player the buddy bot; on a revision without it this adds nothing.
## hart=graze|flee|rest stands the player near a Luminant Hart, paused, with the Hart in that state (which=<n> picks one).
## beacons=1 (with demo=1) stands the player at the beacon "Home base" with 3 power cells and three others: "North mine"
## 34 tiles away, "Lake camp" 60 and "Old crater" about 45 without power. beacon_panel=1 then presses use on it.
## fuelled=1 (with demo=1) puts a burning burner with 3:30 of fuel beside the player and coal and wood in the bag;
## burner_panel=1 then presses use on it. burner_empty=1 leaves it without fuel.
## beacon=1 (with demo=1) adds two waypoint beacons beside the player; on a revision without the building it adds nothing.
## buddy_bag=1 (with demo=1) puts the buddy bot, with ore and coal in its bag, beside the player and presses use on it;
## buddy_bag=face only stands the player in front of it, for the tag over it.
## unlinked=1 puts a smelter with no power link beside the player, paused, with the plug marker under its
## "No power link" tag, beside its status lamp; on a revision without the marker model it adds nothing.
## drill_full=1 (with demo=1) fills the demo drill to capacity: the beacon lights and the "Output full" tag shows.
## face_drill=1 (with demo=1) stands the player beside the demo drill, facing it, so its tag and card show.
## drill_mk=<2|3> (with demo=1) upgrades the demo drill to that tier.
## drill_link=1 (with demo=1) puts the whole demo base on one power grid, so its drill drills.
## drill_panel=1 (with demo=1 face_drill=1) puts 14 ore in the demo drill and opens its panel.
## hub=<full|mk2> puts the player beside a drone hub with a crate near it: full has no room left for the plates a smelter holds,
## mk2 has an upgraded hub with nothing to carry. hub_panel=1 then presses use on the hub. Runs on a revision without the panel.
## restock=<smelter|hub|upgrade> builds a stocked silo, a Mk2 drone hub and empty smelters on open ground, with the player facing
## that building; frames=230 catches the first loads in the air. restock=upgrade keeps the plain hub and aims the Mk2 card at it. On a revision without the Mk2 it places the plain hub.
## machine_panel=<1|empty|recipes> (with demo=1) opens the panel of the demo smelter with two recipes queued, with none, or on its
## recipe screen; machine=<fabricator|refinery> opens that machine's instead, with every recipe unlocked.
## machine_tag=<running|stopped|full|done> (with demo=1) stands the player at the demo smelter in that state, for the tag over it.
## stopped_base=1 builds smelters that miss ore, one that is full, one that runs and a full drill round the nearest iron,
## all on one grid, with the player facing one that misses ore.
## bottlenecks=1 presses the bottleneck view key; on a revision without the view it does nothing.
## crate_panel=<face|open> (with demo=1) stands the player at a fresh crate holding a few stacks, or a silo with
## crate_id=silo; open presses use on it.
## pod=<face|open> puts a few stacks in the crash pod and stands the player beside it; open presses use on it.
## plot=<empty|growing|ripe> stands the player at a garden plot in that state with seeds in the bag; plot_panel=1 presses
## use on it (a ripe bed is opened, not harvested). A revision without the panel only shows the plot.
## goals=<n> marks the first n goals done; log=1 opens the colony log (L); toast=<n> shows the notice of goal n finishing,
## stored=<n> has drones store n iron plates for 'hands_off' just before the shot (goals=7 makes it current). away=<x>,<y> moves
## the player there first; chapter=0 keeps the chapter title off.
## chapter=<n> adds the title of that finished chapter. line=<open|folded> sets the goal line; ui_scale=<factor> scales the UI.
## stats=<items|power|colony> opens the G stats panel after a made-up day and a half of production (item=<id> selects an item).
## build_menu=1 opens the build bar (tab=<gather|make|power|base> focuses that group, focus=<building id> one card; build_all=1 lists every building).
## build_paint=1 (with build_menu=1) opens the Paint group of the build bar; build_place=<id> picks that building in it and holds the ghost.
## tasks=done finishes the daily tasks, so the bulletin board has rewards to claim.
## gifts=claimed marks every delivered postcard's gift claimed, leaving the mail unread.
## paint=1 (with demo=1) applies a different swatch to each demo machine before opening the dock.
## handoff=1 (with demo=1) adds a full drill, a smelter and a crate in a row, and a smelter ghost beside the crate.
## paste=1 (with demo=1) Shift-drags over part of the demo base and pastes it beside the player with Ctrl+V, with
## materials for some of the pieces; on a revision without copy and paste only the base shows.
## xray=0 turns the see-through colonist outline off.
## remove=<building id> stands the player next to a fresh one, facing it, and presses the remove key; on a revision
## without the confirm question the building is simply gone.
## ghost_short=1 (with ghost) empties the bag, so the ghost says what is missing.
## pickup=<item>:<n> shows the "+n item" floating label over the player.
## behind=1 (with colony=1) stands the player right behind the silo, hidden by it from the camera.
## dismiss_events=1 presses OK on every queued event popup, so the sky behind it shows.
## sky_frames=<n> (with weather=supply_drop|meteor_shower dismiss_events=1) then lets n frames pass; sky_away=<cells> stands
## the player that far below the first thing that falls. Without sky_away it also runs on a revision without sky drops.
## hover=gear<n> or hover=<item id> rests the mouse on that gear slot, or on that item put in the first inventory slot.
## names=1 turns "always show names" on for the shot (not saved).
## labels=1 (with demo=1) puts a named sign post, crate, silo and two beacons beside the player; on a revision without
## names it places what that revision has, unnamed.
## write=1 (with demo=1 labels=1) opens the naming field on the sign post; write=map opens the world map instead.
## crate_labels=1 builds a row of crates and a silo, each filtered to (so labelled with) a different item, on the
## paused game at noon, with those items in the bag and three buildings in the hotbar (#611).
## colony=1 builds the reference colony (docs/art-direction/reference.png) round the crash pod, on the paused
## game at noon (elapsed defaults to NOON_ELAPSED): silo near 57% of the width, the player left of it, two solar
## panels and a battery in front, the drone hub behind. clean=1 hides the HUD (every CanvasLayer), name tags and
## the build ghost right before the capture; everything else is identical to the HUD-on shot.
## perf=1 also writes <out>.json beside the PNG: Performance/RenderingServer monitors (draw calls, primitives, memory),
## the average frame time over the last frames (lavapipe is software: only compare runs on the same machine) and scene counts.
## rare=<type|1> stands the player beside the rare vein of that type (1: any) nearest the pod; rare=all also makes every
## rock and ore a rare vein, the worst case for the glimmer's frame cost. No input is pressed.
## zooms=1.25,2.0 captures each zoom in one launch (out=a.png -> a_z1.25.png, a_z2.0.png); clean=both saves the
## HUD shot and a "_clean" one. Together they replace four launches with one: Godot boot and world setup run once.
## stand_in=<model> (with colony=1) shows that 2x2 model from assets/models/buildings beside the colony, for a model whose
## building is not in the game yet (e.g. stand_in=kitchen).
## stage=<1|2|3> (with colony=1) adds three habitats and what that colony stage asks for (Milestones); on a revision without
## stages it adds the same homes and settlers, with no decoration.
## halt=1 stops the clock after machine_tag= has staged its scene, so the pause card shows over it.
## tutorial=<1..11|done> plays the tutorial level from that step (combine with mine=right for 5, build_menu=1 focus=crate for 7, keys=toggle_zones for 3);
## smelter=1 (for 9 and 10) stands the player facing a smelter two cells right of the pod, loaded for 10; smelter=panel presses use on it.
## done shows its last card. pad=1 plugs in a gamepad and names its controls, as after a press on it.
## tests/capture_colony.sh renders the four comparison shots (zoom 1.25 and 2.0, HUD and clean) plus meta.json.

const FORESTRY_ROW := 3  # sprout, young tree, stump
## Reference colony layout, in cells relative to the crash pod's cell: [building, rotation, anchor offset].
## Only buildings that exist in the build menu.
const COLONY_LAYOUT: Array = [
	["silo", 0, Vector2i(-5, 1)],
	["drone_hub", 0, Vector2i(-4, -1)],
	["smelter", 0, Vector2i(-3, 0)],
	["solar", 0, Vector2i(-3, 2)],
	["solar", 0, Vector2i(-2, 2)],
	["battery", 0, Vector2i(-1, 2)],
	["crate", 0, Vector2i(-7, 2)],
	["burner_gen", 1, Vector2i(-6, 3)],
]
const RUNNING_RECIPES: Array[String] = ["iron_plate", "copper_wire", "glass", "gold_bar"]  # running=N cycles through these smelter recipes
const RUNNING_COLUMNS := 6
const RUNNING_SPACING := Vector2i(3, 3)  # cells between running=N smelters
const RUNNING_ORIGIN := Vector2i(-17, 4)  # cells from the crash pod to the first running=N smelter
## Item each crate of the crate_labels=1 row is filtered to, then the silo's.
const CRATE_LABEL_ITEMS: Array[String] = ["iron_ore", "iron_plate", "copper_wire", "wood", "glass"]
const CRATE_LABEL_SILO_ITEM := "regolith"
const CRATE_LABEL_STOCK := 12  # of each item, in its crate and in the bag
const RESTOCK_RECIPES: Array[String] = ["copper_wire", "gold_bar", "iron_plate"]  # one restock= smelter each, so each cargo has its colour
const RESTOCK_CENTRE := Vector2i(6, 0)  # cells from the west end of the clear strip to the hub
const RESTOCK_STOCK := 40  # units of every input in the restock= silo
const TURBINE_OFFSET := Vector2i(-5, -1)  # cells from the demo drill: left of the player, clear of the base
const GARDEN_OFFSET := Vector2i(-6, -1)  # cells from the demo drill: left of the player
const GARDEN_GROWTH: Array[float] = [0.1, 0.6, 1.0]  # share of the growth days per demo plot
const GARDEN_GRID_STEP := 3  # cells between garden=all plots, so each keeps a walkway
const GARDEN_GRID_STAND := Vector2i(2, 5)  # the walkway cell, from the first plot, where the player stands
const GARDEN_GRID_SEARCH := 30  # cells round the demo drill searched for open ground
## labels=1: [building, written name, cells from the demo drill]
const LABEL_DEMO: Array[Array] = [["sign_post", "Home sweet home", Vector2i(-3, 1)], ["crate", "Spare rock", Vector2i(-4, 3)],
	["silo", "Ore overflow", Vector2i(-7, 2)], ["beacon", "Frost camp", Vector2i(-5, 0)], ["beacon", "North mine", Vector2i(1, -2)]]
const PASTE_DEMO_FROM := Vector2i(1, -1)  # paste=1: the drag over the demo base, in cells from the player
const PASTE_DEMO_TO := Vector2i(5, 1)
const PASTE_DEMO_STAND := Vector2i(-1, 4)  # cells from where the player copied to where they paste
const PASTE_DEMO_BAG := {"regolith": 40, "iron_plate": 14, "iron_ore": 10}
const ROAD_DEMO: Array[Rect2i] = [Rect2i(-8, 3, 15, 1), Rect2i(-5, 0, 1, 7), Rect2i(-5, 6, 5, 1),
	Rect2i(1, 3, 1, 3), Rect2i(6, 0, 1, 4), Rect2i(-8, 4, 2, 2)]
const DEPOT_DEMO_BLOCK := Vector2i(11, 6)  # open cells the depots=1 route needs
const DEPOT_DEMO_FAR := 9  # cells from the first depot to the second
const TRADE_DEMO_HOURS := 36.0  # noon of day 2, with the ship down
const TRADE_DEMO_PAD := Vector2i(4, 5)  # the pad and a row to stand in
const DEPOT_DEMO_ROW := 3  # the road's line in the block, one below the depots' feet
const DEPOT_DEMO_STOCK := {"iron_ore": 200, "coal": 60}
const DEPOT_DEMO_DRIVE := 3.4  # game seconds of hauling before the shot: loaded and on the way
const BEACON_OFFSETS: Array[Vector2i] = [Vector2i(-4, 1), Vector2i(1, -2)]  # cells from the demo drill
## Where the player stands, in cells from the centre of the crash pod's cell (just left of the silo).
const TOAST_HOLD := 1.5  # the age in seconds that shows a message toast fully faded in
const COLONY_PLAYER := Vector2(-5.9, 1.6)
const COLONY_SLACK := 2  # cells a building may move from its listed anchor when that is blocked
const HANDOFF_WIDTH := 7  # cells the handoff=1 row needs, ghost included
const UNLINKED_MODEL := "res://assets/models/buildings/power_unlinked.glb"
# metres from the smelter's centre: above its roof, right of the status lamp, below the status tag
const UNLINKED_MARKER_AT := Vector3(0.75, 1.75, -0.27)
const UNLINKED_REACH := 12  # cells round the crash site searched for a spot with no power
const BEHIND_GAP := 0.4  # cells north of a building's top edge where behind=1 puts the player
const VENT_STAND := Vector2i(1, 4)  # vent=: cells from the vent anchor to the player
const PICK_RADIUS := 12.0  # cells around the player that picked=1 strips
const HOME_ROW := Vector2i(-5, 6)  # open meadow south of the seed-42 colony
const HOME_SPACING := 3  # cells, wide enough for the Lodge
const NOON_ELAPSED := 144.9  # game seconds: (0.5 - GameClock.START_TIME) * DAY_LENGTH
const ZOOM_SETTLE_FRAMES := 3  # frames after a zoom change before capturing (shadows and LODs catch up)

const STAND_IN_BUILDING := "depot"  # 2x2 with no far model; it clears the ground and lends its place
const STAND_IN_ANCHOR := Vector2i(-9, 0)  # cells from the crash pod: left of the player, clear of the crate
const STAGE_GOALS := 9  # colony log goals done with stage=<n>; the first stage asks for them
const STAGE_HOMES: Array[Vector2i] = [Vector2i(4, -6), Vector2i(-2, -5), Vector2i(4, 3)]  # cells from the crash pod
const STAGE_PLAYER := Vector2(2.6, -0.6)  # cells from the crash pod: the view is then centred on the homes
const STAGE_SETTLERS: Array[int] = [0, 2, 3, 6]  # residents that bring the colony to that stage

const HART_VIEW_OFFSET := Vector2(-3.5, 1.0)  # cells from the Hart to the player
const HART_FLEE_TICKS := 25  # 0.1 s fauna steps: past the alert, a few strides into the gallop
const HART_POSE_TIME := {"graze": 4.0, "flee": 0.3, "rest": 3.0}  # seconds into the clip that shows the pose
const SPLIT_PLATES := 3  # output waiting in the split=1 smelter
const SPLIT_ORE := 4  # ore carried beside it
var args := {}
var lineup: Array[Node3D] = []
var _demo_battery: Building


func _exit_tree() -> void:
	if is_instance_valid(_demo_battery):
		_demo_battery.free()


func _ready() -> void:
	SaveSystem.dir = "user://screenshot_saves"  # a capture past midnight autosaves: keep the real saves safe
	GameSettings.path = "user://screenshot_settings.cfg"  # never touch the real user://settings.cfg
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	if args.has("char"):  # preset id, e.g. char=juno
		GameSession.set_character(1, args.char)
	if args.has("rules"):
		GameSession.apply_preset(str(args.rules))
	if args.has("wind_strength"):
		RenderingServer.global_shader_parameter_set("wind_strength", float(args.wind_strength))
	for pair in str(args.get("keys", "")).split(",", false):
		InputSetup.rebind(pair.get_slice(":", 0), OS.find_keycode_from_string(pair.get_slice(":", 1)))
	GameSession.tutorial = args.has("tutorial")
	ControlHints.pad_in_use = args.get("pad", "0") == "1"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = int(args.get("seed", "42"))
	add_child(main)
	await get_tree().process_frame
	# A habitat opens the charter choice (#936) over the frame: only charter=ask leaves it, charter=<id> picks one
	var charter: Charter = main.world.charter
	charter.from_save(args.get("charter", ""))
	charter.deferred = args.get("charter", "") != "ask"
	if ControlHints.pad_in_use:
		Input.joy_connection_changed.emit(0, true)  # as if one was plugged in
	if args.has("tutorial"):
		main.tutorial.step = Tutorial.STEPS.size() - 1 if args.tutorial == "done" else int(args.tutorial) - 1
		if args.tutorial == "done":  # the last lesson: pause, then go on
			GameClock.set_speed_index(0)
			await get_tree().process_frame
			await get_tree().process_frame
			GameClock.set_speed_index(1)
	var cam: CameraRig = main.camera
	cam.base_zoom = float(args.get("zoom", "1.25"))
	if args.has("cam_yaw"):
		cam.target_yaw_deg = float(args.cam_yaw)
	var colony: bool = args.get("colony", "0") == "1"
	GameSettings.always_names = args.get("names", "0") == "1"
	GameSettings.drill_deposit_name = args.get("drill_name", "1") == "1"
	GameSettings.drill_deposit_icon = args.get("drill_icon", "1") == "1"
	if args.has("hint_size"):
		GameSettings.hint_text_size = String(args.hint_size)
	if args.has("pins"):  # pins=iron_plate,glass,circuit: pin recipes for the HUD checklist (#392)
		var pin_ids: Array[String] = []
		for pid: String in String(args.pins).split(",", false):
			pin_ids.append(pid.strip_edges())
		GameSettings.set_pinned_recipes(pin_ids, false)
		if main.hud != null and main.hud.pinned_panel != null:
			main.hud.pinned_panel.refresh()
	if args.has("hint_size"):
		GameSettings.hint_text_size = String(args.hint_size)
	if args.get("xray", "1") == "0":  # xray=0 drops the see-through colonist outline, for before/after shots
		for mi in ModelLoader.mesh_instances(main):
			mi.material_overlay = null
	GameClock.elapsed = float(args.get("elapsed", str(NOON_ELAPSED) if colony else "0"))
	if args.has("region"):
		_go_to_region(main, args.region)
	if args.has("at"):  # at=x,y: stand on this cell, e.g. beside a wild plant
		var xy: PackedStringArray = args.at.split(",")
		main.get_node("Logic/Objects/Player1").global_position = main.world.center_of(Vector2i(int(xy[0]), int(xy[1])))
	if args.has("rare"):
		stand_by_rare_vein(main, str(args.rare))
	# The colony has its survey map unless case= is set: 1 stands beside the case (#476), m presses M there, take picks
	# it up, open picks it up and opens the map.
	var survey_case := str(args.get("case", ""))
	main.world.survey_map.from_save(survey_case == "")
	if survey_case != "":
		await _survey_case(main, survey_case)
	if args.get("picked", "0") == "1":
		_pick_nearby(main)
	if args.get("vein", "0") == "1":  # vein=1: a vein extractor in the nearest iron vein
		_zone_demo(main, "vein_extractor", "vein", "iron")
	elif args.get("dome", "0") == "1":  # dome=1: a grow dome in the nearest fertile zone
		_zone_demo(main, "grow_dome", "fertile", "")
	elif colony:  # no input: the paused scene stays identical between shots
		var placed := place_colony(main.world, main.get_node("Logic/Objects/Player1"))
		if args.get("behind", "0") == "1":  # behind=1: the player stands right behind (screen-above) the silo
			_stand_behind(main.world, main.get_node("Logic/Objects/Player1"), placed, "silo")
		if args.has("stand_in"):
			_demo_stand_in(main, str(args.stand_in))
		if args.has("stage"):
			_demo_stage(main, int(args.stage))
		if args.has("running"):  # running=N: N powered, stocked smelters in a grid left of the pod, each badged with its output (#517)
			place_running_machines(main.world, int(args.running))
		GameClock.set_speed_index(0)
	elif args.get("crate_labels", "0") == "1":
		_demo_crate_labels(main)
		GameClock.set_speed_index(0)
	elif args.get("unlinked", "0") == "1":
		_demo_unlinked(main)
		GameClock.set_speed_index(0)
	elif args.has("hart"):
		_demo_hart(main, args.hart)
	elif args.get("paused", "0") == "1":
		GameClock.set_speed_index(0)
	elif args.get("demo", "0") == "1":
		_demo_base(main)
		if args.has("rover") and Buildings.DEFS.has("rover"):
			_demo_rover(main, str(args.rover) == "drive")
	elif args.get("demo", "0") == "pump":  # a shore pump at the nearest lake edge
		_demo_pump(main)
	elif args.get("fish", "0") == "1":
		_demo_fishing(main)
	elif args.has("mine"):  # mine=right|left|up|down: stand next to the nearest deposit and mine it
		_stand_by_deposit(main, args.mine)
		Input.action_press("p1_use")
	elif args.has("walk"):  # walk=right, walk=down ... holds that direction
		Input.action_press("p1_" + args.walk)
	elif args.get("build_menu", "0") == "1" or args.has("ghost") or args.has("pickups") or args.has("at") or args.has("rare") or args.has("split") or args.has("restock") or args.has("remove") or args.has("vent") or args.has("plot") or args.has("pod") or args.has("spire_parts") or args.has("stopped_base") or args.has("hub") or args.has("trunk") or args.has("buddy_bag") or args.has("smelter") or args.has("case"):
		pass  # no input: the panel, ghost or pickup scatter is set up below
	else:
		Input.action_press("p1_use")
	if args.has("smelter"):
		await _tutorial_smelter(main, str(args.smelter))
	if args.has("vent"):
		_demo_vent(main, str(args.vent))
	if args.get("zones", "0") == "1":  # zones=1 shows the zone overlay and names
		main.world.terrain_view.zone_overlay_user = true
	if args.get("drones", "0") == "1":  # drones=1: two overlapping drone hubs, a crate in range and one outside
		_demo_drone_ranges(main)
	if args.has("spire_parts"):
		_demo_spire(main, int(args.spire_parts), 0.0)
	if args.has("restock"):
		_demo_restock(main, args.restock)
	if args.has("hub"):
		_demo_hub(main, args.hub, args.get("hub_panel", "0") == "1")
	if args.get("beacons", "0") == "1":
		_demo_beacons(main, args.get("beacon_panel", "0") == "1")
	if args.get("fuelled", "0") == "1" or args.get("burner_empty", "0") == "1":
		_demo_burner(main, args.get("fuelled", "0") == "1", args.get("burner_panel", "0") == "1")
	if args.has("buddy_bag"):
		await _demo_buddy_bag(main, args.buddy_bag != "face")
	if args.has("trunk"):
		_demo_trunk(main, args.trunk == "panel")
	if args.has("goals"):
		_mark_goals(main, int(args.goals))
	if args.get("log", "0") == "1":
		main.get_node("Logic/Objects/Player1").log_open = true
	if args.get("gifts", "") == "claimed":
		main.world.letters.update()
		for id: String in main.world.letters.delivered:
			main.world.letters.claimed[id] = true
	if args.get("mailbox", "0") == "1":
		main.world.letters.update()
		var p1_mail: Player = main.get_node("Logic/Objects/Player1")
		MailboxScreen.open(p1_mail, 0)
	if args.get("mailbox_log", "0") == "1":
		main.world.letters.update()
		var p1_log: Player = main.get_node("Logic/Objects/Player1")
		p1_log.log_open = true
		main.hud.colony_log.set_journal_tab("letters")
	if args.has("stats"):
		_demo_stats(main, str(args.stats), str(args.get("item", "iron_plate")))
	if args.get("help", "0") == "1":  # help=1 opens the H help panel
		main.hud._help.visible = true
	if args.has("machine_panel"):
		_open_machine_panel(main, str(args.machine_panel), str(args.get("machine", "smelter")))
	if args.get("stopped_base", "0") == "1":
		_stopped_base(main)
	if args.get("bottlenecks", "0") == "1":
		var view := InputEventAction.new()
		view.action = "toggle_bottlenecks"
		view.pressed = true
		Input.parse_input_event(view)
	if args.has("crate_panel"):
		_face_crate(main, str(args.crate_panel), str(args.get("crate_id", "crate")))
	if args.has("pod"):
		_face_pod(main, str(args.pod))
	if args.has("plot"):
		_face_plot(main, str(args.plot), args.get("plot_panel", "0") == "1")
	if args.has("machine_tag"):
		_face_machine(main, str(args.machine_tag))
	if args.get("halt", "0") == "1":  # stops the clock as the pause key does, over whatever was just set up
		GameClock.set_speed_index(0)
	if args.get("recipe_book", "0") == "1":
		main.hud.recipe_book.open({"iron_ore": true})
	if args.get("world_map", "0") == "1":
		var p1: Player = main.get_node("Logic/Objects/Player1")
		main.hud.world_map.open(main.world, p1, null)
	if args.get("pause", "0") == "1":
		main.pause_menu.open()
		if args.get("tips", "0") == "1":
			main.pause_menu._show_tips()
		if args.has("settings_tab"):
			main.pause_menu._show_settings(int(args.settings_tab))
		if args.has("rebind"):
			_press_z_for(main.pause_menu, str(args.rebind))
	if args.get("build_menu", "0") == "1":
		await _open_build_menu(main)
	if args.has("cables"):
		_show_cables(main, str(args.cables))
	elif args.has("reach"):
		_start_reach_ghost(main, args.ghost, int(args.reach))
	elif args.has("ghost"):
		_start_ghost(main, args.ghost)
	for i in int(args.get("turns", "0")):  # turns=<n> presses the rotate key n times, unlike rot= which sets the turn
		Input.action_press("p1_rotate")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("p1_rotate")
		await get_tree().physics_frame
	if args.has("remove"):
		await _press_remove(main, str(args.remove))
	if args.get("ghost_short", "0") == "1":  # empties the bag, so the ghost says what is missing
		var bag: Inventory = main.get_node("Logic/Objects/Player1").inventory
		bag.slots.fill(null)
	if args.get("handoff", "0") == "1":
		_demo_hand_off(main)
	if args.get("paste", "0") == "1":
		await _demo_paste(main)
	if args.has("pickups"):
		_spawn_test_pickups(main, int(args.pickups))
	# homes=base|tiers previews the static assets before the gameplay hookup. props=1 stages the six props in front.
	if args.has("homes"):
		var player: Player = main.get_node("Logic/Objects/Player1")
		var centre: Vector2 = main.world.center_of(main.world.gen.spawn_cell + HOME_ROW)
		player.global_position = centre + Vector2.DOWN * World.TILE * HOME_SPACING
		var homes := ["habitat", "cottage", "lodge"]
		for i in homes.size():
			var id: String = "habitat_" + homes[i] if i > 0 and args.homes == "tiers" else "habitat"
			var home := ModelLoader.instance("res://assets/models/buildings/%s.glb" % id)
			main.add_child(home)
			var pos := centre + Vector2.RIGHT * (i - 1) * World.TILE * HOME_SPACING
			home.position = Space.to_3d(pos, main.world.terrain_view.height_at_px(pos))
			if args.homes == "base" and i > 0:
				var tier := Buildings.def(homes[i])
				home.scale = tier.get("model_scale", Vector3.ONE)
				BuildingView.tint_model(home, tier.get("tint", Color.WHITE))
		if args.get("props", "0") == "1":
			const PROPS := ["bed_small", "table", "shelf", "bench", "planter", "lamp_post"]
			const ROW_OFFSET := 2.0  # cells south of the homes, clear of the porches
			for i in PROPS.size():
				var prop := ModelLoader.instance("res://assets/models/buildings/%s.glb" % PROPS[i])
				main.add_child(prop)
				var offset := Vector2(i - (PROPS.size() - 1) / 2.0, ROW_OFFSET)
				var pos := centre + offset * World.TILE
				prop.position = Space.to_3d(pos, main.world.terrain_view.height_at_px(pos))
	if args.has("lineup"):
		_settler_lineup(main)
	_demo_gear(main)
	if args.get("tasks", "") == "done":
		_finish_daily_tasks(main.world)
	if args.get("forestry", "0") == "1":
		_demo_forestry(main)
	if args.get("split", "0") == "1":  # split=1: face a smelter with plates to take and ore to load
		_face_loadable_smelter(main)
	if args.get("buddy", "0") == "1" and main.get_node("Logic/Objects/Player1").has_method("add_buddy"):
		main.get_node("Logic/Objects/Player1").add_buddy()
	if args.has("scan"):
		var sp: Player = main.get_node("Logic/Objects/Player1")
		if sp.inventory.count(Scanner.ITEM) == 0:
			sp.inventory.add(Scanner.ITEM)
		if args.get("lens", "0") == "1":
			sp.inventory.add(Scanner.LENS_ITEM)
	_apply_zoom(cam, float(args.get("zoom", "1.25")))
	if args.has("weather"):  # weather=<event id> [weather_at=<hours after its start, negative = before>]
		_set_weather(args.weather, float(args.get("weather_at", "4")))
	main.meadow.finish_pending()  # the buildings staged above get their soil and cover now, not over the next frames
	var frame_total := 0.0
	var frame_n := 0
	var frames := int(args.get("frames", "90"))
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		if i >= frames / 2:  # the second half: loading and first-use stalls are over
			frame_total += float(Time.get_ticks_usec() - t0) / 1000.0
			frame_n += 1
	if args.get("dismiss_events", "0") == "1":
		while main.hud.event_dialog.is_open:
			main.hud.event_dialog.dismiss()
		for i in ZOOM_SETTLE_FRAMES * 4:  # let the unpaused particles get going
			await get_tree().process_frame
	if args.has("sky_frames"):
		await _watch_sky_drop(main, int(args.sky_frames))
	if args.has("event_dialog"):  # event_dialog=<fog|meteor_shower> opens that Weather EventDialog (#442)
		var ev_id: String = str(args.event_dialog)
		if Weather.EVENTS.has(ev_id):
			var row: Dictionary = Weather.EVENTS[ev_id]
			var tip := str(row.get("tip", ""))
			var note_raw := str(row.note)
			var note := note_raw.left(1).to_upper() + note_raw.substr(1)
			var body := "%s. %s" % [note, tip] if tip != "" else note + "."
			var icon := "☀" if ev_id == "clear_spell" else ("☁" if ev_id == "fog" or ev_id == "rain" else ("✦" if ev_id == "meteor_shower" or ev_id == "aurora" else ("❀" if ev_id == "jungle_bloom" else "▲")))
			var col := Color(0.96, 0.72, 0.24) if not bool(row.get("good", false)) else Color(0.42, 0.88, 0.82)
			main.hud.event_dialog.enqueue({"key": "%s:1:warn" % ev_id, "id": ev_id, "phase": "warn",
				"title": "%s approaching" % str(row.name), "body": body, "icon": icon, "color": col}, true)
		await get_tree().process_frame
	if args.has("ui_scale"):  # ui_scale=1.25 gives the 1280x720 layout
		get_window().content_scale_factor = float(args.ui_scale)
	if args.has("line"):  # line=open or line=folded sets the goal line and drops the notices over it
		main.hud.goal_overlay.toasts.clear()
		main.hud.goal_overlay.open_choice = args.line == "open"
		await get_tree().process_frame
	if args.has("toast"):  # shown last, because toasts run on real time and slow frames would expire it
		var g: Dictionary = Goals.GOALS[int(args.toast) - 1]
		main.hud.goal_overlay._on_goal_done(g, g.get("reward", {}))
		if args.has("chapter"):
			main.hud.goal_overlay.toasts[0].chapter = int(args.chapter)
		main.hud.goal_overlay.toasts[0].age = GoalOverlay.TOAST_SECONDS * 0.5  # fully faded in, whatever the frame time
		await get_tree().process_frame
	if args.has("stored"):  # late, so the finished goal's tick and notice are still up in the shot
		if args.has("away"):  # away=x,y: the player walks off to that cell, so the goal's place is out of view
			var cell: PackedStringArray = str(args.away).split(",")
			main.get_node("Logic/Objects/Player1").global_position = main.world.center_of(Vector2i(int(cell[0]), int(cell[1])))
			(main.camera as CameraRig).snap_to_target()
		main.world.goal_event.emit(Goals.STORED_PLATE, int(args.stored))
		await get_tree().create_timer(GoalMarker.SEARCH_SECONDS + 0.2).timeout
		if not main.hud.goal_overlay.toasts.is_empty():
			main.hud.goal_overlay.toasts[0].age = GoalOverlay.TOAST_SECONDS * 0.5
			main.hud.goal_overlay.toasts[0].chapter = int(args.get("chapter", main.hud.goal_overlay.toasts[0].chapter))
		await get_tree().process_frame
	if args.has("msg"):  # msg=<text> shows that bottom toast (burner=1 faces an empty burner for the status toast)
		main.hud.show_message(args.msg)
	if args.get("burner", "0") == "1":
		_face_empty_burner(main)
	if args.has("msg") or args.get("burner", "0") == "1":
		await get_tree().process_frame
		_hold_messages(main)  # fully faded in, whatever the frame time
		if args.get("burner", "0") == "1":
			main.hud._info_time[0] = TOAST_HOLD
		await get_tree().process_frame
	if args.has("pickup"):  # late, because the label lives one game second
		var pick: PackedStringArray = str(args.pickup).split(":")
		main.juice.record_pickup(pick[0], int(pick[1]), main.get_node("Logic/Objects/Player1"), false)
		await get_tree().process_frame
		await get_tree().process_frame
	if args.has("scan"):
		var sp: Player = main.get_node("Logic/Objects/Player1")
		var raw := float(args.scan)
		var frac := 0.17 if is_equal_approx(raw, 1.0) else clampf(raw, 0.02, 0.95)
		GameClock.set_speed_index(0)
		if args.has("ore"):
			sp.scanner.choice = str(args.ore)
		sp.trigger_scan()
		var dt := frac * Scanner.RING_DURATION
		sp.scanner.tick(dt, main.world)
		main.world.terrain_view.step_scan_rings(dt)
		_hold_messages(main)
		main.hud._panel.queue_redraw()
		main.hud.deposit_list.refresh()
		await get_tree().process_frame
		await get_tree().process_frame
	if args.has("picker"):
		Input.action_press("p1_scan_ore")
		for i in 2:
			await get_tree().physics_frame
		Input.action_release("p1_scan_ore")
		for i in 3:
			await get_tree().process_frame
	if args.has("pause_banner"):  # pause_banner=<reason> triggers an event pause so the HUD pause banner shows (#386)
		GameClock.pause_for_event(str(args.pause_banner).replace("_", " "))
		await get_tree().process_frame
		await get_tree().process_frame
	if args.has("speed"):  # speed=<0|1|2|3> sets GameClock speed index for speed chip captures (#384)
		GameClock.set_speed_index(int(args.speed))
		if main.hud != null:
			main.hud._speed_pulse_t = 0.0
		await get_tree().process_frame
		await get_tree().process_frame
	if args.get("alerts_demo", "0") == "1":  # alerts_demo=1 shows warn/info alerts and short/low-battery/unlinked power (#383)
		await _demo_alerts_and_power(main)
	if args.has("hover"):
		await _hover_bar(main, str(args.hover))
	var out_path: String = args.get("out", "/tmp/shot.png")
	if args.get("creative_panel", "0") == "1":  # creative_panel=1 (with rules=creative) opens the F1 tools; map=1 reveals and opens the world map
		main.creative_panel.toggle()
		if args.get("map", "0") == "1":
			main.creative_panel.reveal_map()
			main.hud.world_map.open(main.world, main.hud.players[0])
	if args.has("photo"):  # photo=<filter index>: photo mode with that filter; dof=0, photo_tilt=, photo_yaw=, photo_roll= adjust it
		_demo_photo(main)
	var frame_ms := frame_total / maxi(frame_n, 1)
	var zooms: PackedStringArray = str(args.get("zooms", "")).split(",", false)
	if not lineup.is_empty() and args.has("sizes"):
		await _capture_species(main, out_path)
	elif zooms.is_empty():
		await _capture_variants(main, out_path, frame_ms)
	else:  # zooms=1.25,2.0: one launch, one world, a capture per zoom
		for z in zooms:
			_apply_zoom(cam, float(z))
			if cam.photo_active:
				cam.photo_zoom_by(float(z) / cam.photo_zoom)
			for i in ZOOM_SETTLE_FRAMES:
				await get_tree().process_frame
			if args.get("alerts_demo", "0") == "1":
				_pin_demo_power(main.world, main.hud.status_block)
			await _capture_variants(main, _variant_path(out_path, "z" + z), frame_ms)
	get_tree().quit()


func _hover_bar(main: Node, what: String) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
	var bar: InventoryBar = main.hud.bars[0]
	var at := Vector2.ZERO
	if what.begins_with("gear"):
		at = bar.gear_rect(int(what.trim_prefix("gear"))).get_center()
	else:
		p.inventory.slots[0] = {"id": what, "count": 1}
		p.inventory.changed.emit()
		at = bar.slot_rect(0).get_center()
	bar.get_viewport().warp_mouse(bar.get_global_transform_with_canvas() * at)
	for i in ZOOM_SETTLE_FRAMES:
		await get_tree().process_frame


## Sets camera zoom to `target_z`; with `no_sit_zoom=1`, cancels CameraRig.SIT_ZOOM so Before/After sit shots match.
func _apply_zoom(cam: CameraRig, target_z: float) -> void:
	var seated := cam.player != null and cam.player.is_sitting()
	if seated and args.get("no_sit_zoom", "0") == "1":
		cam.base_zoom = target_z / CameraRig.SIT_ZOOM
		cam.snap_to_target()
		cam.zoom = target_z
	else:
		cam.base_zoom = target_z
		cam.snap_to_target()


## Stages warn + info alerts (full drill, idle smelter, full crate) and short / low-battery / unlinked power (#383).
func _demo_alerts_and_power(main: Node) -> void:
	var world: World = main.world
	GameClock.set_speed_index(0)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			var drill := world.place_building("drill", c) as Drill
			drill.storage.add(drill.item_id(), Drill.CAPACITY)
			break
	var sm := world.find_building("smelter") as Machine
	if sm != null:
		sm.set_recipe("iron_plate")
		sm.inputs.clear()
	var crate := world.find_building("crate")
	if crate != null:
		for slot in crate.storage.slots.size():
			crate.storage.add("iron_ore", Inventory.STACK_MAX)
	var strip: AlertStrip = main.hud.alert_strip
	strip.set_process(false)
	strip.world = world
	strip.board.update(world, GameClock.elapsed)
	strip.board.update(world, GameClock.elapsed + 2.0)  # clear machine_idle cooldown
	strip.shown = strip.board.shown()
	var rows := (strip.shown.rows as Array).size() + (1 if strip.shown.more > 0 else 0)
	strip.size = Vector2(rows * (AlertStrip.ICON + AlertStrip.GAP) - AlertStrip.GAP if rows > 0 else 0.0, AlertStrip.ICON)
	strip.position = Vector2(AlertStrip.POS.x, strip._top_edge())
	strip.queue_redraw()
	main.hud.set_process(false)
	_pin_demo_power(world, main.hud.status_block)
	await get_tree().process_frame
	await get_tree().process_frame


func _pin_demo_power(world: World, block: StatusBlock) -> void:
	world.power.supply = 4.0
	world.power.demand = 20.0
	world.power.ratio = 0.2
	world.power.capacity = 600.0
	world.power.unlinked = 2
	var demo := PowerGrid.new()
	demo.supply = 4.0
	demo.demand = 20.0
	demo.ratio = 0.2
	demo.capacity = 600.0
	demo.unlinked = 2
	if not is_instance_valid(_demo_battery):
		_demo_battery = load("res://scripts/buildings/battery.gd").new()
	_demo_battery.charge = 60.0  # 10%, below StatusBlock.LOW_BATTERY (0.2)
	demo._batteries.append(_demo_battery)
	block.grid = demo
	block.set_process(false)
	block._process(0.0)
	block.get_parent().call("_update_weather")  # the HUD is stopped: move its chips onto the taller block


## Picks every wild plant within a screen of player 1, to show the bare versions.
func _pick_nearby(main: Node) -> void:
	var world: World = main.world
	var here: Vector2i = world.cell_of(main.get_node("Logic/Objects/Player1").global_position)
	for cell: Vector2i in world.forage.plants:
		if Vector2(cell - here).length() < PICK_RADIUS:
			world.pick_plant(cell)


## lineup=variants shows the four settlers in the same clearing as the original lineup.
func _settler_lineup(main: Node) -> void:
	const ROW_OFFSET := Vector2i(0, 2)
	var player: Player = main.get_node("Logic/Objects/Player1")
	var centre: Vector2 = main.world.center_of(main.world.gen.spawn_cell + HOME_ROW)
	player.global_position = centre + Vector2(ROW_OFFSET) * World.TILE
	const SPACING := 1.5  # tiles between subjects so horns stay outside neighbouring crops
	for i in Characters.SETTLER_SPECIES.size():
		var path := Characters.MODEL if args.lineup == "base" else Characters.settler_model(Characters.SETTLER_NAMES[i])
		var model := ModelLoader.instance(path)
		main.add_child(model)
		var pos := centre + Vector2.RIGHT * (i - (Characters.SETTLER_SPECIES.size() - 1) / 2.0) * SPACING * World.TILE
		model.position = Space.to_3d(pos, main.world.terrain_view.height_at_px(pos))
		var anim := ModelLoader.find_animation_player(model)
		anim.play(str(args.get("anim", "idle")))
		if args.has("anim"):
			anim.advance(float(args.get("t", "0.2")))
			anim.pause()
		lineup.append(model)


## sizes=256,128,64 captures at native resolution with one fixed scale per row.
func _capture_species(main: Node, path: String) -> void:
	const FRAME_METRES := 1.85
	const CENTRE_HEIGHT := 1.0
	var cam: CameraRig = main.camera
	_hide_overlays(main)
	cam.set_process(false)
	# Face the light to keep expressions visible at the gameplay pitch.
	cam.rotate_y(PI)
	for subject in lineup:
		subject.rotation.y = PI
	var centre := lineup[0].position.lerp(lineup[-1].position, 0.5)
	cam.position = centre + Vector3.UP * CENTRE_HEIGHT + cam.basis.z * CameraRig.DISTANCE
	for value in str(args.sizes).split(","):
		var pixels := int(value)
		cam.size = FRAME_METRES * get_viewport().get_visible_rect().size.y / pixels
		for frame in ZOOM_SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		var row := Image.create_empty(pixels * lineup.size(), pixels, false, shot.get_format())
		for i in lineup.size():
			var focus := cam.unproject_position(lineup[i].position + Vector3.UP * CENTRE_HEIGHT)
			var crop := Rect2i(Vector2i(focus) - Vector2i.ONE * (pixels / 2), Vector2i.ONE * pixels)
			row.blit_rect(shot, crop, Vector2i.RIGHT * pixels * i)
		row.save_png(_variant_path(path, value))


## A sprout, a young tree and a stump in a row on open ground below the player.
func _demo_forestry(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var here := world.cell_of(p.global_position)
	var made := 0
	for dy in range(1, 6):
		for dx in range(-4, 5, 2):
			var c := here + Vector2i(dx, dy)
			if made >= FORESTRY_ROW or not world.forestry.can_plant(c):
				continue
			if made < FORESTRY_ROW - 1:
				world.forestry.plant(c)
				world.forestry.saplings[c] = Forestry.GROW_DAYS * Forestry.YOUNG_FROM * made
				world.forestry.changed.emit(c)
			else:
				world.forestry.fell(c)
			made += 1


## tasks=done: every task on the bulletin board is finished and waits to be claimed.
func _finish_daily_tasks(world: World) -> void:
	world.daily.update()
	for task in world.daily.tasks:
		task.progress = task.count


## gear=<tier> dresses every player in that tier of every gear slot; bag=1 then fills most of the inventory, leaving
## a spare piece of gear in it. Both work on a revision without gear, for before/after shots.
## spares=1 (with bag=1) puts every upgrade item in the first inventory slots.
func _demo_gear(main: Node) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
	if args.has("gear") and p.has_method("wear"):
		for slot: String in ["tool", "backpack", "boots"]:
			p.call("wear", slot, int(args.gear))
	if args.get("bag", "0") != "1":
		return
	var items := ["regolith", "iron_ore", "iron_plate", "copper_wire", "glass", "wood", "biomass"]
	if Items.ITEMS.has("boots_2"):
		items.insert(1, "boots_2")
	for i in mini(items.size() * 2, p.inventory.slots.size() - 2):
		p.inventory.slots[i] = {"id": items[i % items.size()], "count": 1 if items[i % items.size()] == "boots_2" else 50 - i * 2}
	if args.get("spares", "0") == "1":
		var spare := 0
		for slot: String in Gear.GEAR:
			for tier in range(1, Gear.max_tier(slot) + 1):
				p.inventory.slots[spare] = {"id": Gear.row(slot, tier).item, "count": 1}
				spare += 1
	p.inventory.changed.emit()
	for item: String in Items.ITEMS:  # every recipe shows in an open machine panel
		main.world.note_item(item)


func _demo_photo(main: Node) -> void:
	var photo: PhotoMode = main.photo_mode
	photo.depth_of_field = args.get("dof", "1") == "1"
	photo.open()
	photo.set_filter(int(args.photo))  # a list (0,1,2,3) picks the last here; photo_save=1 saves every one
	var cam: CameraRig = main.camera
	cam.photo_orbit(Vector2(float(args.get("photo_yaw", "0")), float(args.get("photo_tilt", "0"))))
	cam.photo_roll_by(float(args.get("photo_roll", "0")))


## The pictures photo mode itself saves, one per filter in `photo`: a.png -> a_f1.png when there are several.
func _save_photos(photo: PhotoMode, path: String) -> void:
	PhotoMode.dir = "user://screenshot_saves/photos"
	var filters: PackedStringArray = str(args.photo).split(",", false)
	for filter in filters:
		photo.set_filter(int(filter))
		await photo.take()
		var saved := DirAccess.get_files_at(PhotoMode.dir)
		saved.sort()
		var file := PhotoMode.dir.path_join(saved[-1])
		DirAccess.copy_absolute(file, path if filters.size() == 1 else _variant_path(path, "f" + filter))
		DirAccess.remove_absolute(file)


## Saves the HUD shot, the clean shot, or both (clean=both) at `path`; clean=both adds "_clean" to the second.
func _capture_variants(main: Node, path: String, frame_ms: float) -> void:
	var mode: String = args.get("clean", "0")
	if mode != "1":
		await _capture(main, path, frame_ms)
	if mode == "1" or mode == "both":
		var hidden := _hide_overlays(main)
		await get_tree().process_frame
		await _capture(main, _variant_path(path, "clean") if mode == "both" else path, frame_ms)
		for n: Node in hidden:  # back on, so the next zoom's HUD shot has its HUD
			n.set("visible", true)
		await get_tree().process_frame


## Saves the next drawn frame as `path` (and `<path>.json` with perf=1).
func _capture(main: Node, path: String, frame_ms: float) -> void:
	if args.get("photo_save", "0") == "1":
		await _save_photos(main.photo_mode, path)
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	if args.get("perf", "0") == "1":
		var report := PerfReport.collect(main, frame_ms)
		var f := FileAccess.open(path.get_basename() + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "\t"))


## "shots/a.png" + "z2.0" -> "shots/a_z2.0.png".
static func _variant_path(path: String, suffix: String) -> String:
	return path.get_basename() + "_" + suffix + "." + path.get_extension()


## Places an unfuelled burner generator next to player 1 and points the player at it, for the status toast.
func _face_empty_burner(main: Node) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell: Vector2i = main.world.cell_of(p.global_position) + Vector2i(2, 0)
	main.world.place_building("burner_gen", cell)
	p.target_cell = cell


func _demo_burner(main: Node, fuelled: bool, open_panel: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _free_spot(world, "burner_gen", world.cell_of(p.global_position) + Vector2i(1, 0))
	var burner := world.place_building("burner_gen", cell) as BurnerGen
	if fuelled:
		burner.deliver("coal", 7)
	p.inventory.add("coal", 8)
	p.inventory.add("wood", 20)
	p.global_position = world.center_of(cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	p.target_cell = cell
	if open_panel:
		p.use_building(burner, ["use"], false)


## Player 1 faces the buddy bot, which carries two stacks, and with `press` presses use once.
func _demo_buddy_bag(main: Node, press: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _free_spot(world, "crate", world.cell_of(p.global_position) + Vector2i(1, 0))
	p.global_position = world.center_of(cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	p.inventory.add("wood", 20)
	var bot: BuddyBot = p.add_buddy()
	bot.global_position = world.center_of(cell)
	bot.bag.add("iron_ore", 12)
	bot.bag.add("coal", 7)
	for i in 10:
		await get_tree().physics_frame
	if not press:
		return
	Input.action_press("p1_use")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("p1_use")


## trunk=1 faces player 1 to a rover with a few stacks in its trunk; trunk=panel also presses use.
func _demo_trunk(main: Node, open_panel: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.note_item("rover_kit")
	var cell := _free_spot(world, "rover", world.cell_of(p.global_position) + Vector2i(1, 0))
	var rover := world.place_building("rover", cell) as Rover
	for stack: Array in [["iron_ore", 50], ["iron_ore", 22], ["wood", 35], ["glass", 6]]:
		rover.storage.add(stack[0], stack[1])
	p.inventory.add("biomass", 12)
	p.inventory.add("coal", 8)
	p.global_position = world.center_of(cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	p.target_cell = cell
	if open_panel:
		p.use_building(rover, ["use"], false)


## A smelter right of player 1 holding output, with ore in the pockets, so the tag shows both keys.
func _face_loadable_smelter(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell: Vector2i = world.cell_of(p.global_position) + Vector2i(2, 0)
	world.gen.deposits.erase(cell)
	var smelter := world.place_building("smelter", cell) as Machine
	smelter.storage.add("iron_plate", SPLIT_PLATES)
	p.inventory.add("iron_ore", SPLIT_ORE)
	p.global_position = world.center_of(cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	p.target_cell = cell  # a paused player does not look ahead on its own
	GameClock.set_speed_index(0)


## A power pole that links `m` to the demo base's panels. Not on `keep_free`.
func _power_machine(world: World, m: Machine, keep_free := Player.NO_CELL) -> void:
	for r in range(1, Buildings.POLE_REACH + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cell := m.cell + Vector2i(dx, dy)
				if cell != keep_free and world.placement_error("power_pole", cell) == "":
					world.place_building("power_pole", cell)
					return


func _face_crate(main: Node, state: String, id: String) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var near := world.cell_of(p.global_position)
	var cell := Vector2i(-1, -1)
	for r in range(2, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if cell.x < 0 and world.placement_error(id, c) == "" and world.colony.is_open(c + Vector2i.LEFT):
					cell = c
	var crate := world.place_building(id, cell)
	for stack: Array in [["iron_plate", 50], ["iron_plate", 12], ["copper_wire", 30], ["glass", 8], ["wood", 24]]:
		world.note_item(stack[0])
		crate.storage.add(stack[0], stack[1])
	p.inventory.clear()
	p.inventory.add("copper_wire", 6)
	p.inventory.add("regolith", 14)
	p.global_position = world.center_of(cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	if state == "open":
		p.use_building(crate, ["use"], false)


func _face_pod(main: Node, state: String) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var pod := world.find_building("crash_pod")
	for stack: Array in [["iron_ore", 12], ["iron_plate", 8], ["copper_wire", 4], ["wood", 24]]:
		world.note_item(stack[0])
		pod.storage.add(stack[0], stack[1])
	p.inventory.clear()
	p.inventory.add("regolith", 14)
	var cells := pod.cells()
	var left := cells[0]
	for c in cells:
		if c.x < left.x or (c.x == left.x and c.y > left.y):
			left = c
	p.global_position = world.center_of(left + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	if state == "open":
		p.use_building(pod, ["use"], false)


func _open_machine_panel(main: Node, state: String, id: String) -> void:
	var world: World = main.world
	var m := world.find_building(id) as Machine
	if m == null:
		return
	_power_machine(world, m)
	for item: String in ["iron_ore", "copper_ore", "regolith", "wood"] if id == "smelter" else Items.ITEMS.keys():
		world.note_item(item)
	if state != "empty":
		var list := m.available_recipes()
		m.queue_recipe("iron_plate" if id == "smelter" else list[0], 10)
		m.queue_recipe("copper_wire" if id == "smelter" else list[-1], 5)
		m.queue[0].done = 3
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.open_panel(m)
	if state == "recipes":
		p.screen.view = MachineScreen.RECIPES


## Player 1 left of a garden plot by the crash pod, facing it.
func _face_plot(main: Node, state: String, open: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	for y in range(3, 12):
		for x in range(3, 12):
			var c: Vector2i = world.find_building("crash_pod").cell + Vector2i(x, y)
			if world.placement_error("garden_plot", c) != "" or not world.gen.is_walkable(c + Vector2i.LEFT) \
					or world.building_at(c + Vector2i.LEFT) != null:
				continue
			var plot := world.place_building("garden_plot", c) as GardenPlot
			if state != "empty":
				plot.crop = "sun_bean"
				plot.growth = plot.days_needed() * (1.0 if state == "ripe" else 0.5)
			p.inventory.add("moss_berry_seed", 2)
			p.inventory.add("sun_bean_seed", 1)
			p.global_position = world.center_of(c + Vector2i.LEFT)
			p.facing = Vector2.RIGHT
			p.target_cell = c
			if open:
				const SCREEN := "res://scripts/features/building_panel/garden_screen.gd"
				if ResourceLoader.exists(SCREEN):
					(load(SCREEN) as GDScript).call("open", p, plot)
			return


## Player 1 beside the demo smelter, facing it, while it runs, misses ore, is full or has finished its queue.
func _face_machine(main: Node, state: String) -> void:
	var world: World = main.world
	var m := world.find_building("smelter") as Machine
	if m == null:
		return
	m.set_recipe("iron_plate")
	m.inputs = {} if state == "stopped" else {"iron_ore": 6}
	m.storage.clear()
	m.storage.add("iron_plate", {"running": 2, "full": 2 * Machine.OUTPUT_MAX}.get(state, 0))
	m._queue_stopped = state == "done"
	var p: Player = main.get_node("Logic/Objects/Player1")
	for side: Vector2i in [Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if world.gen.is_walkable(m.cell + side) and world.building_at(m.cell + side) == null:
			p.global_position = world.center_of(m.cell + side)
			p.facing = Vector2(-side)
			p.target_cell = m.cell
			_power_machine(world, m, m.cell + side)
			return


## A full drill on the nearest iron with smelters round it: two miss ore, one is full and one runs. Player 1 faces
## one that misses ore.
func _stopped_base(main: Node) -> void:
	var world: World = main.world
	var iron := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and (iron.x < 0 or c.distance_to(world.gen.spawn_cell) < iron.distance_to(world.gen.spawn_cell)):
			iron = c
	world.power.legacy_shared_grid = true  # one shared grid, so nothing needs a pole
	var drill := world.place_building("drill", iron) as Drill
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	for offset: Vector2i in [Vector2i(-6, 0), Vector2i(-6, 2), Vector2i(-6, 4), Vector2i(6, 0)]:
		world.place_building("solar", _free_spot(world, "solar", iron + offset))
	var smelters: Array[Machine] = []
	for entry: Array in [[Vector2i(-3, 2), "iron_plate"], [Vector2i(0, 2), "copper_wire"], [Vector2i(3, 2), "iron_plate"], [Vector2i(3, -1), "iron_plate"]]:
		var m := world.place_building("smelter", _free_spot(world, "smelter", iron + entry[0])) as Machine
		m.set_recipe(entry[1])
		smelters.append(m)
	smelters[2].inputs = {"iron_ore": 5}
	smelters[2].storage.add("iron_plate", Machine.OUTPUT_MAX)
	smelters[3].inputs = {"iron_ore": 10}
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(smelters[0].cell + Vector2i.DOWN * smelters[0].size.y)
	p.facing = Vector2.UP
	p.target_cell = smelters[0].cell


## Hides every visible CanvasLayer (HUD, name tags, pause menu) and build ghost, for the clean capture.
## Returns what it hid, so clean=both can show it again.
func _hide_overlays(main: Node) -> Array[Node]:
	var hidden: Array[Node] = []
	for n in main.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			hidden.append(n)
	for g in get_tree().get_nodes_in_group("build_ghosts"):
		if (g as Node3D).visible:
			(g as Node3D).visible = false
			hidden.append(g)
	return hidden


## Places COLONY_LAYOUT round the crash pod and stands the player left of the silo. Returns the buildings placed.
static func place_colony(world: World, player: Player) -> Array[Building]:
	var placed: Array[Building] = []
	var spawn := world.gen.spawn_cell
	for entry: Array in COLONY_LAYOUT:
		var id: String = entry[0]
		var anchor: Vector2i = spawn + (entry[2] as Vector2i)
		var spot := Vector2i(-1, -1)  # the listed anchor, else the nearest free one (a rock may sit there)
		for r in range(0, COLONY_SLACK + 1):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c := anchor + Vector2i(dx, dy)
					if spot.x < 0 and maxi(absi(dx), absi(dy)) == r and world.placement_error(id, c, entry[1]) == "":
						spot = c
		if spot.x >= 0:
			placed.append(world.place_building(id, spot, entry[1]))
	player.global_position = world.center_of(spawn) + COLONY_PLAYER * World.TILE
	player.facing = Vector2.DOWN
	return placed


## Puts the 2x2 building model `model_name` on the free spot nearest STAND_IN_ANCHOR, in place of a real building's own model.
func _demo_stand_in(main: Node, model_name: String) -> void:
	var world: World = main.world
	for r in range(0, UNLINKED_REACH):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cell := world.gen.spawn_cell + STAND_IN_ANCHOR + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) < r or world.placement_error(STAND_IN_BUILDING, cell) != "":
					continue
				world.place_building(STAND_IN_BUILDING, cell)
				var own := main.find_child("Building_%s_%d_%d" % [STAND_IN_BUILDING, cell.x, cell.y], true, false) as Node3D
				var model := ModelLoader.instance("res://assets/models/buildings/%s.glb" % model_name)
				model.position = own.position
				own.get_parent().add_child(model)
				own.hide()
				return
	push_warning("screenshot: no room for the %s model" % model_name)


## `count` powered smelters on a grid beside the crash pod, each stocked for its recipe so the status lamp shows RUNNING (#517).
static func place_running_machines(world: World, count: int) -> Array[Machine]:
	var placed: Array[Machine] = []
	world.power.legacy_shared_grid = true  # one shared grid, so the smelters need no cables
	world.power.ratio = 1.0
	for i in count:
		var recipe: String = RUNNING_RECIPES[i % RUNNING_RECIPES.size()]
		world.note_item(recipe)
		var anchor := world.gen.spawn_cell + RUNNING_ORIGIN + Vector2i(i % RUNNING_COLUMNS, i / RUNNING_COLUMNS) * RUNNING_SPACING
		for r in range(0, COLONY_SLACK + 1):
			var spot := Vector2i(-1, -1)
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c := anchor + Vector2i(dx, dy)
					if spot.x < 0 and maxi(absi(dx), absi(dy)) == r and world.placement_error("smelter", c) == "":
						spot = c
			if spot.x >= 0:
				var m := world.place_building("smelter", spot) as Machine
				m.set_recipe(recipe)
				for item: String in Recipes.RECIPES[recipe]["in"]:
					m.deliver(item, m.input_cap(item))  # a full buffer keeps it RUNNING through a long perf run
				placed.append(m)
				break
	return placed


## Stands the player just behind (screen-above, so further from the camera) the first placed building `id`,
## where the angled camera hides them behind its tall model.
static func _stand_behind(_world: World, player: Player, placed: Array[Building], id: String) -> void:
	for b in placed:
		if b != null and b.id == id:
			player.global_position = Vector2(b.cell.x + b.size.x / 2.0, b.cell.y - BEHIND_GAP) * World.TILE
			player.facing = Vector2.DOWN
			return


func _demo_drone_ranges(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	for entry: Array in [["drone_hub", Vector2i(-4, 2)], ["drone_hub", Vector2i(5, 2)], ["crate", Vector2i(1, -2)], ["crate", Vector2i(-17, 2)]]:
		var cell := _free_spot(world, entry[0], spawn + entry[1])
		if cell != Vector2i(-1, -1):
			world.place_building(entry[0], cell)


## A drone hub with a crate near it, the player west of the hub and facing it.
func _demo_hub(main: Node, kind: String, open_panel: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var centre := _open_reach_strip(world) + RESTOCK_CENTRE
	world.power.legacy_shared_grid = true
	for offset: Vector2i in [Vector2i(-2, 3), Vector2i(0, 3), Vector2i(2, 3)]:
		world.place_building("solar", _free_spot(world, "solar", centre + offset))
	var hub := world.place_building("drone_hub", _free_spot(world, "drone_hub", centre))
	if kind == "mk2":
		world.upgrade_building(hub)
	var crate := world.place_building("crate", _free_spot(world, "crate", centre + Vector2i(3, -1)))
	world.note_item("iron_plate")
	if kind == "full":
		crate.storage.add("wood", 100000)
		world.place_building("smelter", _free_spot(world, "smelter", centre + Vector2i(3, 1))).storage.add("iron_plate", 30)
	p.target_cell = hub.cell
	p.global_position = world.center_of(hub.cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	if open_panel:
		p.use_building(hub, ["use"], false)


func _demo_beacons(main: Node, open_panel: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	for item: String in ["power_cell", "focus_lens"]:
		world.note_item(item)
	var home := _free_spot(world, "beacon", world.cell_of(p.global_position) + Vector2i(-7, 1))
	var others := {"North mine": Vector2i(34, 0), "Lake camp": Vector2i(0, -60), "Old crater": Vector2i(-45, 0)}
	var beacon := world.place_building("beacon", home) as Beacon
	beacon.set_given_name("Home base")
	for given: String in others:
		var cell := _free_spot(world, "beacon", home + others[given])
		(world.place_building("beacon", cell) as Beacon).set_given_name(given)
		if given != "Old crater":
			world.place_building("power_pole", cell + Vector2i.RIGHT)
			world.place_building("solar", cell + Vector2i(2, 0))
	p.inventory.add("power_cell", 3)
	p.global_position = world.center_of(home + Vector2i.DOWN)
	p.facing = Vector2.UP
	p.target_cell = home
	if open_panel:
		p.use_building(beacon, ["use"], false)


## A hub between a silo full of ore and RESTOCK_RECIPES smelters with empty buffers, all on one grid.
func _demo_restock(main: Node, facing: String) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var centre := _open_reach_strip(world) + RESTOCK_CENTRE
	world.power.legacy_shared_grid = true  # one shared grid, so nothing needs a pole
	for offset: Vector2i in [Vector2i(-2, 2), Vector2i(0, 2), Vector2i(2, 2), Vector2i(4, 2)]:
		world.place_building("solar", _free_spot(world, "solar", centre + offset))
	var hub := world.place_building("drone_hub", _free_spot(world, "drone_hub", centre))
	if Buildings.DEFS.has("drone_hub_mk2") and facing != "upgrade":
		world.upgrade_building(hub)
	var silo := world.place_building("silo", _free_spot(world, "silo", centre + Vector2i(-6, -1)))
	var smelter: Machine = null
	for i in RESTOCK_RECIPES.size():
		smelter = world.place_building("smelter", _free_spot(world, "smelter", centre + Vector2i(3, 2 * i - 3))) as Machine
		smelter.recipe = RESTOCK_RECIPES[i]
		for item: String in Recipes.RECIPES[smelter.recipe]["in"]:
			world.note_item(item)
			silo.storage.add(item, RESTOCK_STOCK)
	p.target_cell = smelter.cell if facing == "smelter" else hub.cell
	p.global_position = world.center_of(p.target_cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	if facing == "upgrade":
		for item: String in Buildings.def("drone_hub_mk2").cost:
			p.inventory.add(item, Buildings.def("drone_hub_mk2").cost[item])
		p.start_placing("drone_hub_mk2")


func _free_spot(world: World, id: String, near: Vector2i) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if world.placement_error(id, near + Vector2i(dx, dy)) == "":
					return near + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## Open cell whose 3x3 neighbourhood is free of buildings and deposits, so close-up sit shots are unobstructed.
func _open_seat_spot(world: World, id: String, near: Vector2i) -> Vector2i:
	for r in 10:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if world.placement_error(id, c) != "":
					continue
				var clear := true
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						if ox == 0 and oy == 0:
							continue
						var n := c + Vector2i(ox, oy)
						if not world.gen.is_walkable(n) or world.building_at(n) != null or world.gen.deposits.has(n):
							clear = false
				if clear:
					return c
	return _free_spot(world, id, near)


## Places `id` on a free cell of the zone of `type` (and `ore`) nearest the crash site and stands beside it.
func _zone_demo(main: Node, id: String, type: String, ore: String) -> void:
	var world: World = main.world
	for item in ["glass", "aluminium", "water"]:
		world.note_item(item)
	var spawn := world.gen.spawn_cell
	var best := 1e9
	var target := Vector2i(-1, -1)
	for z in world.gen.zones:
		if z.type != type or (ore != "" and z.ore != ore):
			continue
		for dy in range(-8, 9):
			for dx in range(-8, 9):
				var c: Vector2i = z.centre + Vector2i(dx, dy)
				if world.gen.zone_at(c).get("id", -2) == z.id and world.placement_error(id, c) == "" \
						and Vector2(z.centre).distance_to(Vector2(spawn)) < best:
					best = Vector2(z.centre).distance_to(Vector2(spawn))
					target = c
	if target == Vector2i(-1, -1):
		return
	world.place_building(id, target)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(target + Vector2i(-2, 2))
	main.hud._help.visible = false
	world.terrain_view.zone_overlay_user = true


## Stands the player near a Hart and leaves it, on the paused game, grazing, resting or galloping away from them.
func _demo_hart(main: Node, what: String) -> void:
	var fauna: Fauna = main.world.fauna
	var index := int(args.get("which", "0"))
	var hart: Fauna.Animal = fauna.animals[index]
	var p: Player = main.get_node("Logic/Objects/Player1")
	_stand_near_hart(p, fauna, hart)
	p.facing = Vector2.RIGHT
	if what == "flee":
		p.velocity = -HART_VIEW_OFFSET.normalized() * Player.SPEED
		for i in HART_FLEE_TICKS:
			fauna.step(0.1, [p])
		p.velocity = Vector2.ZERO
		_stand_near_hart(p, fauna, hart)  # keep it in frame
	else:
		hart.state = "grazing" if what == "graze" else "rest"
		if fauna.is_free(hart.tail + Vector2i.RIGHT):  # side on to the camera
			hart.cell = hart.tail + Vector2i.RIGHT
	GameClock.set_speed_index(0)
	var model: Node3D = main.fauna_view.model_of(index)
	var facing := fauna.facing_of(hart)
	model.rotation.y = atan2(facing.x, facing.y)
	var anim := ModelLoader.find_animation_player(model)
	anim.play(hart.clip(), 0.0)
	anim.seek(HART_POSE_TIME[what], true)
	main.hud._help.visible = false
	print("Hart at cell ", hart.cell, " state ", hart.state)


## Puts `p` on the first open cell at or below HART_VIEW_OFFSET from the Hart, so no tree is in the way.
func _stand_near_hart(p: Player, fauna: Fauna, hart: Fauna.Animal) -> void:
	var cell := fauna.world.cell_of(fauna.position_of(hart) + HART_VIEW_OFFSET * World.TILE)
	while not fauna.is_free(cell) or not fauna.is_free(cell + Vector2i.DOWN):
		cell += Vector2i.DOWN
	p.global_position = fauna.world.center_of(cell)


## A smelter with no power link near the crash site, the player two cells left of it.
func _demo_unlinked(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	for r in range(2, UNLINKED_REACH):
		for dx in range(-r, r + 1):
			var cell := spawn + Vector2i(dx, r)
			if world.placement_error("smelter", cell) != "":
				continue
			var smelter := world.place_building("smelter", cell)
			if smelter.link_text() == "":  # inside a power source's reach: try the next cell
				world.remove_building(cell)
				smelter.queue_free()
				continue
			var p: Player = main.get_node("Logic/Objects/Player1")
			p.global_position = world.center_of(cell + Vector2i(-2, 1))
			main.hud._help.visible = false
			if ResourceLoader.exists(UNLINKED_MODEL):
				var marker := ModelLoader.instance(UNLINKED_MODEL)
				var height := world.terrain_view.height_at_px(smelter.global_position)
				marker.position = Space.to_3d(smelter.global_position, height) + UNLINKED_MARKER_AT
				main.add_child(marker)
			return
	push_warning("screenshot: no room for an unlinked smelter")


## Places a small working base next to the nearest iron deposit, for screenshots.
## Feeds the stats a made-up day and a half (smelting that dips at night, a power curve), then opens the panel.
func _demo_stats(main: Node, tab: String, item: String) -> void:
	var stats: Stats = main.stats
	var world: World = main.world
	var hour := Stats.hour_seconds()
	var start := GameClock.elapsed
	for h in 36:
		var day := maxf(0.0, sin(float(h % 24) / 24.0 * TAU - 1.2))
		world.item_made.emit("iron_plate", roundi(10.0 + 18.0 * day))
		stats.record_used("iron_ore", roundi(10.0 + 18.0 * day))
		world.item_made.emit("glass", roundi(3.0 + 5.0 * day))
		stats.record_used("regolith", roundi(6.0 + 10.0 * day))
		world.item_made.emit("biomass", 4 + h % 5)
		world.power.supply = 40.0 * day + 6.0
		world.power.demand = 22.0 + 4.0 * float(h % 3)
		world.power.capacity = 100.0
		world.power.stored = clampf(50.0 + 40.0 * (day - 0.4), 0.0, 100.0)
		GameClock.elapsed += hour
		stats.update()
	GameClock.elapsed = start + 36.0 * hour
	var panel: StatsPanel = main.hud.stats_panel
	panel.toggle()
	panel.set_tab(["items", "power", "colony"].find(tab))
	if tab == "items":
		panel.select_item(item)


func _demo_crate_labels(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	GameClock.elapsed = NOON_ELAPSED
	var width := CRATE_LABEL_ITEMS.size() + 2  # the crates, then the 2x2 silo
	var anchor := Vector2i(-1, -1)
	for r in range(0, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := world.gen.spawn_cell + Vector2i(dx, dy)
				var free := range(width * 3).all(func(i: int) -> bool:
					return world.placement_error("crate", c + Vector2i(i % width, i / width)) == "")
				if free and anchor.x < 0:
					anchor = c
	for i in CRATE_LABEL_ITEMS.size():
		var item := CRATE_LABEL_ITEMS[i]
		var crate := world.place_building("crate", anchor + Vector2i(i, 1))
		crate.set("filters", [item] as Array[String])
		crate.storage.add(item, CRATE_LABEL_STOCK)
		p.inventory.add(item, CRATE_LABEL_STOCK)
	var silo := world.place_building("silo", anchor + Vector2i(CRATE_LABEL_ITEMS.size(), 0))
	silo.set("filters", [CRATE_LABEL_SILO_ITEM] as Array[String])
	silo.storage.add(CRATE_LABEL_SILO_ITEM, CRATE_LABEL_STOCK)
	p.recent_buildings.assign(["crate", "silo", "smelter"])
	p.global_position = world.center_of(anchor + Vector2i(CRATE_LABEL_ITEMS.size() / 2, 2))


func _demo_names(world: World, iron: Vector2i) -> void:
	for item: String in Items.ITEMS:
		world.note_item(item)  # the sign post and beacon are locked until their parts were seen
	for entry: Array in LABEL_DEMO:
		if not Buildings.DEFS.has(entry[0]):
			continue
		var spot: Vector2i = iron + entry[2]
		world.gen.deposits.erase(spot)
		var cell := _free_spot(world, entry[0], spot)
		if cell == Vector2i(-1, -1):
			continue
		var b := world.place_building(entry[0], cell)
		if b.has_method("set_given_name"):
			b.call("set_given_name", entry[1])


## Copies part of the demo base with a real Shift-drag and pastes it below the player, who holds materials for
## some of it.
func _demo_paste(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	main.camera.snap_to_target()
	await get_tree().process_frame
	var at := world.cell_of(p.global_position)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.shift_pressed = true
		var corner := at + (PASTE_DEMO_FROM if down else PASTE_DEMO_TO)
		if not down:
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			_send_mouse(main, motion, corner)
		_send_mouse(main, click, corner)
		await get_tree().physics_frame
		await get_tree().physics_frame
	p.inventory = Inventory.new(Gear.BASE_SLOTS)
	for item: String in PASTE_DEMO_BAG:
		p.inventory.add(item, PASTE_DEMO_BAG[item])
	# Below the base: open ground, so a red ghost means short of materials and the original stays in view.
	p.global_position = world.center_of(at + PASTE_DEMO_STAND)
	p.facing = Vector2.DOWN
	main.camera.snap_to_target()
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_V
		key.ctrl_pressed = true
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		await get_tree().physics_frame


## Sends a mouse event over `cell`, as the OS would: in window coordinates.
func _send_mouse(main: Node, event: InputEventMouse, cell: Vector2i) -> void:
	var world: World = main.world
	var px := world.center_of(cell)
	var on_screen: Vector2 = main.camera.unproject_position(Space.to_3d(px, world.terrain_view.height_at_px(px)))
	event.position = get_viewport().get_final_transform() * on_screen
	event.global_position = event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## A rover on the first free spot right of the player, who drives it when `drive`.
func _demo_rover(main: Node, drive: bool) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.note_item("rover_kit")
	var here := world.cell_of(p.global_position)
	for r in range(2, 8):
		for dy in range(-r, r + 1):
			var anchor := here + Vector2i(r, dy)
			if world.placement_error("rover", anchor) == "":
				var rover := world.place_building("rover", anchor, 0)
				if drive:
					p.facing = Vector2.DOWN
					p.rover.enter(p, rover as Rover)
				return


## Roads on every free cell of ROAD_DEMO (cells from the demo drill).
func _demo_roads(world: World, from: Vector2i) -> void:
	for rect: Rect2i in ROAD_DEMO:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := from + Vector2i(x, y)
				if world.roads.placement_error(cell) == "":
					world.roads.lay(cell)


## A trade pad with the ship on it (#199); trade=panel also opens the offers. Returns the cell for the player to stand on.
func _demo_trade(world: World, near: Vector2i) -> Vector2i:
	var at := _open_block_near(world, near, TRADE_DEMO_PAD)
	if not Buildings.DEFS.has("trade_pad"):
		return at
	world.place_building("trade_pad", at)
	GameClock.jump_to_hours(TRADE_DEMO_HOURS)
	if args.trade == "panel":
		var player: Player = get_tree().get_first_node_in_group("players")
		player.inventory.add("iron_plate", 40)
		player.inventory.add("circuit", 6)
		player.inventory.add("biomass", 25)  # so one offer can be made and the others show faded
		TradeScreen.open.call_deferred(player)
	return at + Vector2i(TRADE_DEMO_PAD.x / 2, TRADE_DEMO_PAD.y - 1)


## Two depots, a bent road between them and the truck on it (#198). Returns the cell for the player to stand on.
func _demo_depots(world: World, near: Vector2i) -> Vector2i:
	var at := _open_block_near(world, near, DEPOT_DEMO_BLOCK)
	for x in range(0, DEPOT_DEMO_BLOCK.x):
		world.roads.lay(at + Vector2i(x, DEPOT_DEMO_ROW))
	for x: int in [0, DEPOT_DEMO_BLOCK.x - 1]:
		world.roads.lay(at + Vector2i(x, DEPOT_DEMO_ROW - 1))
	if Buildings.DEFS.has("depot"):
		var from := world.place_building("depot", at)
		var to := world.place_building("depot", at + Vector2i(DEPOT_DEMO_FAR, 0))
		for item: String in DEPOT_DEMO_STOCK:
			from.storage.add(item, DEPOT_DEMO_STOCK[item])
		to.request = {"item": "iron_ore", "count": 100}
		var haul: Object = world.get("haul")
		haul.call("update", DEPOT_DEMO_DRIVE - 1.0)
		haul.call("update", 1.0)
		if args.depots == "blocked":
			world.roads.lift(at + Vector2i(DEPOT_DEMO_BLOCK.x - 3, DEPOT_DEMO_ROW))
	return at + Vector2i(DEPOT_DEMO_BLOCK.x / 2, DEPOT_DEMO_ROW + 1)


## The first top-left cell round `near` with `size` cells free to build on.
func _open_block_near(world: World, near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(3, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := near + Vector2i(dx, dy)
				var cells := range(size.x * size.y).map(func(i: int) -> Vector2i: return at + Vector2i(i % size.x, i / size.x))
				if cells.all(func(c: Vector2i) -> bool: return world.placement_error("crate", c) == ""):
					return at
	return near


func _demo_base(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	var iron := Vector2i(-1, -1)
	var best := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and c.distance_to(spawn) < best:
			best = c.distance_to(spawn)
			iron = c
	var drill := world.place_building("drill", iron) as Drill
	if args.get("drill_full", "0") == "1":
		drill.storage.add(drill.item_id(), Drill.CAPACITY)
	var stock_smelter: bool = args.get("steam", "0") == "1"
	var placed := 0
	# [building, rotation]: the two burners show both orientations
	for entry: Array in [["drone_hub", 0], ["smelter", 0], ["crate", 0], ["silo", 0], ["burner_gen", 0], ["burner_gen", 1], ["solar", 0], ["solar", 0], ["battery", 0]]:
		var id: String = entry[0]
		for r in range(1, 9):
			var done := false
			for dx in range(-r, r + 1):
				var c := iron + Vector2i(dx, r)
				if world.placement_error(id, c, entry[1]) == "":
					var placed_b := world.place_building(id, c, entry[1])
					if stock_smelter and id == "smelter" and placed_b is Machine:
						(placed_b as Machine).deliver("iron_ore", 10)
					done = true
					break
			if done:
				break
	if args.get("turbine", "0") == "1" and Buildings.DEFS.has("wind_turbine"):
		_demo_turbine(world, iron + TURBINE_OFFSET)
	if args.get("garden", "0") == "1" and Buildings.DEFS.has("garden_plot"):
		_demo_garden(world, iron + GARDEN_OFFSET)
	if args.get("beacon", "0") == "1" and Buildings.DEFS.has("beacon"):
		for offset: Vector2i in BEACON_OFFSETS:
			var spot := iron + offset
			world.gen.deposits.erase(spot)
			world.place_building("beacon", spot)
	if args.get("labels", "0") == "1":
		_demo_names(world, iron)
	if args.get("roads", "0") == "1":
		_demo_roads(world, iron)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(iron + Vector2i(-2, 2))
	if args.get("garden", "0") == "all":
		p.global_position = world.center_of(_demo_garden_grid(world, iron) + GARDEN_GRID_STAND)
	if args.has("trade"):
		p.global_position = world.center_of(_demo_trade(world, iron))
	if args.has("depots"):
		p.global_position = world.center_of(_demo_depots(world, iron))
	if args.get("write", "0") == "1":
		for b: Building in world.buildings.values():
			if b is SignPost:
				main.hud.name_dialog.open(p, b)
	elif args.get("write", "0") == "map":
		main.hud.world_map.open(world, p)
	if (args.get("sit", "0") == "1" or args.get("bench", "0") == "1") and Buildings.DEFS.has("bench"):
		var seat_id := "bonfire" if args.get("sit_bonfire", "0") == "1" and Buildings.DEFS.has("bonfire") else "bench"
		var seat_rot := int(args.get("sit_rot", "0"))
		var near_cell := world.cell_of(p.global_position)
		if args.get("sit_clear", "0") == "1":
			near_cell = _open_seat_spot(world, seat_id, iron + Vector2i(-4, 2))
		var seat_cell := near_cell if args.get("sit_clear", "0") == "1" else _free_spot(world, seat_id, near_cell)
		if seat_cell != Vector2i(-1, -1):
			var seat_b := world.place_building(seat_id, seat_cell, seat_rot)
			p.global_position = world.center_of(seat_cell)
			p.facing = Vector2.DOWN
			if args.get("sit", "0") == "1" and p.has_method("try_sit"):
				p.try_sit(seat_b)
	if args.has("hotbar"):  # hotbar=id,id,...: recently placed buildings, newest first
		var ids: PackedStringArray = args.hotbar.split(",")
		for i in range(ids.size() - 1, -1, -1):
			p.remember_building(ids[i])
	if args.has("regolith"):  # regolith=<n> in player 1's pockets, to show affordable cards
		p.inventory.add("regolith", int(args.regolith))
	for i in int(args.get("drill_mk", "1")) - 1:
		world.upgrade_building(drill)
	if args.get("face_drill", "0") == "1":
		p.global_position = world.center_of(iron + Vector2i.LEFT)
		p.facing = Vector2.RIGHT
	if args.get("drill_link", "0") == "1":
		world.power.legacy_shared_grid = true
		world.power.rebuild(world.buildings.values())
	if args.get("drill_panel", "0") == "1":
		drill.storage.add(drill.item_id(), 14)
		DrillScreen.open(p, drill)
	if args.has("settlers"):
		_demo_settlers(main, int(args.settlers))
		_demo_home(main, args)
		if args.get("sleep", "0") == "1":
			_demo_sleep(main)
		if args.get("decor", "0") == "1":
			_demo_decor(main)
		_demo_mood(main, args.get("mood", ""))
		if args.get("reward", "0") == "1":
			_demo_reward(main)
		_demo_card(main, args.get("card", ""))
		if args.has("marks"):
			_demo_marks(main, int(args.marks))
		if args.get("work", "0") == "1":
			_demo_work(main)
	if args.has("spire"):
		_demo_spire(main, _spire_of(main).parts_total(), float(args.spire))
	if args.get("machines", "0") == "1":  # machines=1 adds a running refinery and fabricator; panel=1 opens the recipe panel
		_demo_machines(main, iron)
	if args.get("paint", "0") == "1":
		_paint_demo(world)
	GameClock.set_speed_index(int(args.get("speed", "1")))


func _paint_demo(world: World) -> void:
	const SWATCHES := ["cyan", "magenta", "teal", "cobalt", "indigo", "lime", "sun", "coral"]
	var colors := {}
	for swatch: Dictionary in ModelLoader.PAINT_PALETTE:
		colors[swatch.id] = swatch.hex
	var index := 0
	for building: Building in world.buildings.values():
		if building.id in ["crash_pod", "bulletin_board"]:
			continue
		building.set_paint(colors[SWATCHES[index % SWATCHES.size()]])
		index += 1


## Three garden plots side by side near `near`, at the seed, sprout and ripe stages.
func _demo_garden(world: World, near: Vector2i) -> void:
	var crops: Array = Crops.CROPS.keys()
	for i in crops.size():
		var spot := _free_spot(world, "garden_plot", near + Vector2i(i * 3, 0))
		if spot == Vector2i(-1, -1):
			push_warning("screenshot: no room for a garden plot")
			continue
		var plot := world.place_building("garden_plot", spot)
		plot.from_save({"crop": crops[i], "growth": GARDEN_GROWTH[i] * float(Crops.CROPS[crops[i]].days)})


## Nine garden plots on the open ground nearest `near`: a row per crop, a column per stage. Returns the first plot's cell.
func _demo_garden_grid(world: World, near: Vector2i) -> Vector2i:
	var crops: Array = Crops.CROPS.keys()
	var offsets: Array[Vector2i] = []
	for i in crops.size() * GARDEN_GROWTH.size():
		offsets.append(Vector2i(i % GARDEN_GROWTH.size(), i / GARDEN_GROWTH.size()) * GARDEN_GRID_STEP)
	for r in GARDEN_GRID_SEARCH:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var first := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) < r or not offsets.all(func(o: Vector2i) -> bool: return world.placement_error("garden_plot", first + o) == ""):
					continue
				for i in offsets.size():
					var crop: String = crops[i / GARDEN_GROWTH.size()]
					var days: float = Crops.CROPS[crop].days
					world.place_building("garden_plot", first + offsets[i]).from_save({"crop": crop, "growth": GARDEN_GROWTH[i % GARDEN_GROWTH.size()] * days})
				return first
	push_warning("screenshot: no room for nine garden plots")
	return near


## A wind turbine on the free spot nearest `near`.
func _demo_turbine(world: World, near: Vector2i) -> void:
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if world.placement_error("wind_turbine", near + Vector2i(dx, dy)) == "":
					world.place_building("wind_turbine", near + Vector2i(dx, dy))
					return
	push_warning("screenshot: no room for a wind turbine")


func _spire_of(main: Node) -> SignalSpire:
	return main.world.find_building(SignalSpire.ID) as SignalSpire


## Stands the player by the Signal spire with `parts` parts in (-1: broken) and charged to `fraction`.
func _demo_spire(main: Node, parts: int, fraction: float) -> void:
	var world: World = main.world
	var spire := _spire_of(main)
	spire.repaired = parts >= 0
	for item: String in SignalSpire.NEEDS:
		spire.deliver(item, parts - spire.parts_done())
	spire.charge = fraction * spire.charge_seconds()
	if fraction >= 1.0:
		spire.signal_sent = true
		world.colony.signal_sent = true
	spire.parts_changed.emit()
	main.get_node("Logic/Objects/Player1").global_position = world.center_of(spire.cell + Vector2i(4, -1))  # the HUD hides nothing of the spire


## A habitat in front of the player with `count` settlers standing about its door.
func _demo_settlers(main: Node, count: int) -> void:
	var world: World = main.world
	world.note_item("frame")
	var p: Player = main.get_node("Logic/Objects/Player1")
	var near := world.gen.spawn_cell + Vector2i(2, 2)  # beside the crash pod
	var spot := Vector2i(-1, -1)
	for r in range(0, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if spot.x < 0 and (absi(dx) == r or absi(dy) == r) and world.placement_error("habitat", near + Vector2i(dx, dy)) == "":
					spot = near + Vector2i(dx, dy)
	var hab := world.place_building("habitat", spot) as Habitat
	hab.pantry = Habitat.PANTRY_MAX
	for i in count:
		var s := world.colony.spawn_settler(hab)
		s.global_position = world.center_of(hab.door_cell() + Vector2i(i * 2 - 1, 1))
		s.at_home = false
		if i % 2 == 1:
			s.facing = Vector2.LEFT
	var smelter := world.find_building("smelter")  # the settlers walk over to tend it: frame both
	var mid := (world.center_of(hab.door_cell()) + (smelter.global_position if smelter else world.center_of(hab.door_cell()))) / 2.0
	p.global_position = mid + Vector2(0, World.TILE)


## Marks the `count` unmarked deposits nearest the crash pod, as a prospector would.
func _demo_marks(main: Node, count: int) -> void:
	var colony: Colony = main.world.colony
	for i in count:
		colony.mark_deposit(colony.settlers[0], colony.next_prospect(colony.settlers[0]))


## Lets the settlers choose jobs and opens the Work panel.
func _demo_work(main: Node) -> void:
	var colony: Colony = main.world.colony
	colony.rebalance_if_needed()
	main.hud.work_panel.open(main.world)


## Grows the demo habitat to the `home` tier (no cost), for shots of the upgrades.
func _demo_home(main: Node, args: Dictionary) -> void:
	var world: World = main.world
	var hab := world.find_building("habitat") as Habitat
	while args.has("home") and hab.id != args.home and world.upgrade_error(hab) == "":
		world.upgrade_building(hab)
	if args.get("bed", "0") == "1":
		hab.furniture.append("bed_upgrade")
	if args.get("face", "0") == "1":
		var p: Player = main.get_node("Logic/Objects/Player1")
		p.global_position = world.center_of(hab.cell + Vector2i(-1, 0))
		p.facing = Vector2.RIGHT
	if args.has("pantry"):
		hab.pantry = int(args.pantry)
	if args.get("hungry", "0") == "1":
		for s: Settler in hab.residents:
			s.hungry = true
	if args.get("home_bag", "0") == "1":
		var player: Player = main.get_node("Logic/Objects/Player1")
		var carried := {"biomass": 6, "glass": 6, "iron_plate": 4}
		for item: String in carried:
			world.note_item(item)
			player.inventory.add(item, carried[item])
	if args.get("home_panel", "0") == "1":
		var player: Player = main.get_node("Logic/Objects/Player1")
		player.target_cell = hab.cell
		player.use_building(hab, ["use"], false)


## Player 1 goes to bed in the demo habitat; `elapsed` picks the hour, and enough `frames` reach the dawn card.
func _demo_sleep(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.sleep.try_sleep(p, world.find_building("habitat") as Habitat)


## Decor in a row in front of the demo habitat (none on a revision without it).
func _demo_decor(main: Node) -> void:
	var world: World = main.world
	var hab := world.colony.settlers[0].home  # it may be a Lodge by now
	var ids := ["lamp_post", "bench", "planter", "fountain"]
	for i in ids.size():
		if not Buildings.DEFS.has(ids[i]):
			continue
		var near := hab.door_cell() + Vector2i(i * 2 - 3, 2)
		for r in range(0, 4):
			var spot := near + Vector2i(0, r)
			if world.placement_error(ids[i], spot) == "":
				world.place_building(ids[i], spot)
				break


## Three settlers ask for decor and get it, so the rewards are earned by the real rules, then placed by the player.
func _demo_reward(main: Node) -> void:
	var world: World = main.world
	var asked: Array[String] = ["bench", "lamp_post", "planter"]
	for i in asked.size():
		var s := world.colony.settlers[i]
		s.wish = asked[i]
		s.wish_until = GameClock.elapsed + GameClock.DAY_LENGTH
		_place_near(world, asked[i], s.home.door_cell())
	world.colony.wishes.update()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var column := -2  # cells beside the player; they stand in a row south of them, clear of the base
	for id: String in world.colony.wishes.rewards:
		_place_near(world, id, world.cell_of(p.global_position) + Vector2i(column, 4))
		column += 2


## Places `id` on the first free spot spiralling out from `near`.
func _place_near(world: World, id: String, near: Vector2i) -> void:
	for r in range(0, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if world.placement_error(id, near + Vector2i(dx, dy)) == "":
					world.place_building(id, near + Vector2i(dx, dy))
					return


## Sets the first settler up as happy or unhappy, for the needs bars on its card.
func _demo_mood(main: Node, mood: String) -> void:
	var colony: Colony = main.world.colony
	if mood == "" or colony.settlers.is_empty():
		return
	var s := colony.settlers[0]
	s.hungry = mood == "unhappy"
	if mood == "happy":
		s.home.furniture.append("bed_upgrade")


## Opens the settler card (card=settler) or lets a visitor arrive in the yard and opens its card (card=visitor).
func _demo_card(main: Node, kind: String) -> void:
	var colony: Colony = main.world.colony
	if kind == "visitor":
		colony._next_arrival_day = 0
		var v := colony.arrive()
		if not v.is_empty():
			main.hud.show_settler(v[0])
	elif kind == "settler" and not colony.settlers.is_empty():
		main.hud.show_settler(colony.settlers[0])


## Puts an `id` east of the player on open ground and taps the remove key.
func _press_remove(main: Node, id: String) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	for dx in range(2, 30):
		var stand := world.gen.spawn_cell + Vector2i(dx, 2)
		if world.gen.is_walkable(stand) and world.building_at(stand) == null \
				and world.placement_error(id, stand + Vector2i.RIGHT) == "":
			p.global_position = world.center_of(stand)
			p.facing = Vector2.RIGHT
			world.place_building(id, stand + Vector2i.RIGHT)
			break
	for i in 10:
		await get_tree().physics_frame
	Input.action_press("p1_demolish")
	for i in 2:
		await get_tree().physics_frame
	Input.action_release("p1_demolish")


## Puts the player in front of a free spot (or the water with ghost_bad=1) placing `id`.
func _start_ghost(main: Node, id: String) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var bad: bool = args.get("ghost_bad", "0") == "1"
	var rot: int = int(args.get("rot", "0"))
	var size := Buildings.size_of(id, rot)
	var spawn := world.gen.spawn_cell
	if Buildings.place_rule(id) == "zone_vein":  # search from the nearest vein; unlock the building
		world.note_item("aluminium")
		var best := 1e9
		for z in world.gen.zones:
			if z.type == "vein" and Vector2(z.centre).distance_to(Vector2(spawn)) < best:
				best = Vector2(z.centre).distance_to(Vector2(spawn))
				spawn = z.centre
	var found := Vector2i(-1, -1)
	var want_dep: String = str(args.get("ghost_deposit", ""))
	if want_dep != "" and Buildings.place_rule(id) == "deposit":
		if want_dep == "none":
			for r in range(3, 40):
				for dy in range(-r, r + 1):
					for dx in range(-r, r + 1):
						if found.x >= 0 or (absi(dx) != r and absi(dy) != r):
							continue
						var c := spawn + Vector2i(dx, dy)
						var above := c + Vector2i(0, -1)
						if world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null \
								and world.gen.is_walkable(above) and not world.gen.deposits.has(above) and world.building_at(above) == null:
							found = c
		else:
			var best_d := 1e9
			for c: Vector2i in world.gen.deposits:
				var d := Vector2(c).distance_to(Vector2(spawn))
				var above := c + Vector2i(0, -1)
				if d < best_d and world.gen.deposits[c].type == want_dep and world.placement_error(id, c, rot) == "" \
						and world.gen.is_walkable(above) and not world.gen.deposits.has(above) and world.building_at(above) == null:
					best_d = d
					found = c
	for r in range(3, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if found.x >= 0 or (absi(dx) != r and absi(dy) != r):
					continue
				var c := spawn + Vector2i(dx, dy)
				var above := c + Vector2i(0, -1)
				if world.gen.is_walkable(above) and not world.gen.deposits.has(above) and world.building_at(above) == null:
					if bad and world.gen.is_water(c) and world.gen.is_water(c + size - Vector2i.ONE):
						found = c
					elif not bad and world.placement_error(id, c, rot) == "" and world.gen.is_walkable(above + Vector2i(0, -1)):
						found = c
	p.global_position = world.center_of(found + Vector2i(0, -1))
	p.facing = Vector2.DOWN
	p.target_cell = found
	p.inventory = Inventory.new(8)
	if not bad:
		for item: String in Buildings.def(id).cost:
			p.inventory.add(item, Buildings.def(id).cost[item])
	if args.get("storage_cost", "0") == "1":
		_pay_from_silo(main, p)
	p.start_placing(id)
	p.cursor_cell = found
	p._mouse_age = Player.MOUSE_IDLE
	p.placing_rot = rot
	var drag := int(args.get("drag", "0"))
	if drag > 0 and not bad:
		for item: String in Buildings.def(id).cost:
			p.inventory.add(item, Buildings.def(id).cost[item] * drag)
		p.cursor_cell = found + Vector2i(0, -1) + Vector2i(0, size.y)
		p.place_here()
		p.drag_place_to(p.cursor_cell + Vector2i(size.x * drag, 0))
		p.cursor_cell += Vector2i(size.x * drag + size.x, 0)
	GameClock.set_speed_index(int(args.get("speed", "1")))


## A lone power pole on open ground away from the crash pod, and the ghost of `id` `cells` east of it.
func _start_reach_ghost(main: Node, id: String, cells: int) -> void:
	var world: World = main.world
	var pole := _open_reach_strip(world)
	world.place_building("power_pole", pole)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(pole + Vector2i(cells, -1))
	p.facing = Vector2.DOWN
	p.inventory = Inventory.new(8)
	for item: String in Buildings.def(id).cost:
		p.inventory.add(item, Buildings.def(id).cost[item])
	p.start_placing(id)
	GameClock.set_speed_index(int(args.get("speed", "1")))


## Two linked poles feeding machines, a cable from the second pole to a smelter, and one between a smelter and a crate that
## no source feeds. The cables are laid with the player's own place key code.
func _show_cables(main: Node, mode: String) -> void:
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var west := _open_reach_strip(world)
	var at := func(x: int, y: int) -> Vector2i: return west + Vector2i(x, y)
	var p: Player = main.get_node("Logic/Objects/Player1")
	if mode.begins_with("turbine"):
		var pole := world.place_building("power_pole", at.call(1, 0)).cell
		world.place_building("wind_turbine", at.call(6, 0))
		p.global_position = world.center_of(at.call(4, 2))
		p.inventory.add("cable", 20)
		GameClock.set_speed_index(int(args.get("speed", "0")))
		p.start_placing("cable")
		p.cursor_cell = pole
		p.place_here()
		p.set_physics_process(false)  # the real mouse must not move the cursor away
		p.cursor_cell = at.call(6, -1)  # where a click on the tower lands
		if mode == "turbine_laid":
			p.place_here()
			p.close_build()
		return
	if mode == "line":
		for cell: Vector2i in [at.call(0, -1), at.call(4, 0), at.call(8, 1)]:
			world.place_building("power_pole", cell)
		world.place_building("smelter", at.call(8, 3))
		p.global_position = world.center_of(at.call(4, 2))
		GameClock.set_speed_index(int(args.get("speed", "0")))
		return
	var pole: Vector2i = at.call(5, -1)
	world.place_building("power_pole", at.call(0, -1))
	world.place_building("power_pole", pole)
	world.place_building("solar", at.call(-1, 1))
	world.place_building("battery", at.call(1, 1))
	world.place_building("smelter", at.call(9, 1))
	world.place_building("smelter", at.call(1, 4))
	world.place_building("crate", at.call(6, 4))
	p.global_position = world.center_of(at.call(4, 2))
	p.inventory = Inventory.new(8)
	p.inventory.add("wood", 6)
	GameClock.set_speed_index(int(args.get("speed", "0")))
	if not Buildings.DEFS.has("cable"):
		return
	p.start_placing("cable")
	for cell: Vector2i in [pole, at.call(9, 1), at.call(1, 4), at.call(6, 4)]:
		p.cursor_cell = cell
		p.place_here()
	if mode == "laid":
		p.close_build()
		return
	p.cursor_cell = at.call(9, 1)
	p.place_here()
	p.set_physics_process(false)  # the real mouse must not move the cursor away
	p.cursor_cell = at.call(6, 4) if mode == "ghost" else at.call(7, 3)


## The west end of the first clear strip for _start_reach_ghost, searching in rings round the crash pod.
func _open_reach_strip(world: World) -> Vector2i:
	const NEAREST := 12  # cells from the pod, so its own reach plays no part
	const LENGTH := 10  # cells east of the pole the ghost may go
	for r in range(NEAREST, 50):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var west := world.gen.spawn_cell + Vector2i(dx, dy)
				var clear := true
				for y in range(-2, 3):
					for x in range(-2, LENGTH):
						var c := west + Vector2i(x, y)
						clear = clear and world.gen.in_bounds(c) and world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null
				if clear:
					return west
	push_warning("screenshot: no clear strip for the reach ghost")
	return world.gen.spawn_cell


## The tutorial's smelter beside the pod, cabled to it, with the player below. From the taking step on it has its ore.
func _tutorial_smelter(main: Node, mode: String) -> void:
	var world: World = main.world
	var pod: Vector2i = world.find_building("crash_pod").cell
	var site := pod
	for dx in [2, -2, 3, -3, 4, -4]:
		var c := pod + Vector2i(dx, 0)
		if site == pod and world.placement_error("smelter", c) == "" and world.placement_error("smelter", c + Vector2i.DOWN) == "":
			site = c
	var smelter := world.place_building("smelter", site) as Machine
	var wire: Array[Vector2i] = []
	for x in range(mini(pod.x, site.x), maxi(pod.x, site.x) + 1):
		if world.building_at(Vector2i(x, pod.y)) == null:
			wire.append(Vector2i(x, pod.y))
	world.lay_cable(wire)
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(site + Vector2i.DOWN)
	p.facing = Vector2.UP
	if Tutorial.STEPS[main.tutorial.step].id == "take":
		smelter.load_interact(p)
	if mode == "panel":
		for i in 3:
			await get_tree().physics_frame
		Input.action_press("p1_use")
		for i in 2:
			await get_tree().physics_frame
		Input.action_release("p1_use")


func _open_build_menu(main: Node) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
	if args.get("storage_cost", "0") == "1":
		_pay_from_silo(main, p)
	else:
		p.inventory.add("regolith", 12)
		p.inventory.add("iron_plate", 5)
	if args.get("build_all", "0") == "1":  # lists every building, so the dock has many cards and scrolls
		for item in Items.ITEMS:
			main.world.note_item(item)
	p.open_menu()
	if args.has("focus"):
		p.menu.focus = maxi(0, p.menu.card_ids().find(args.focus))
	elif args.has("tab"):
		var ids := p.menu.card_ids()
		for i in ids.size():
			if Buildings.category_of(ids[i]) == args.tab:
				p.menu.focus = i
				break
	if args.get("build_paint", "0") == "1":
		await get_tree().process_frame  # the bar opens on its next frame
		p.menu.set_group("paint")
	if args.has("build_place"):
		p.start_placing(args.build_place, true)


## Empties the bag and puts a crate's worth of rock in the silo, so only storage can pay.
func _pay_from_silo(main: Node, p: Player) -> void:
	p.inventory = Inventory.new(8)
	for b: Building in main.world.buildings.values():
		if b.id == "silo":
			b.storage.add("regolith", 8)
			break


## A full drill, a smelter and a crate in a row near the crash pod, and a smelter ghost east of the crate.
func _demo_hand_off(main: Node) -> void:
	var world: World = main.world
	var at := Vector2i(-1, -1)
	for r in range(3, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := world.gen.spawn_cell + Vector2i(dx, dy)
				var free := at.x < 0
				for y in range(-2, 2):
					for x in HANDOFF_WIDTH:
						free = free and world.placement_error("crate", c + Vector2i(x, y)) == ""
				if free:
					at = c
	world.gen.deposits[at] = {"type": "iron", "hits": Items.DEPOSITS.iron.hits, "size": 1, "jitter": 0}
	var drill := world.place_building("drill", at) as Drill
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	var smelter := world.place_building("smelter", at + Vector2i.RIGHT)
	var crate := world.place_building("crate", smelter.cell + Vector2i(smelter.size.x, 0))
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(crate.cell + Vector2i(1, -1))
	p.facing = Vector2.DOWN
	p.inventory = Inventory.new(8)
	for item: String in Buildings.def("smelter").cost:
		p.inventory.add(item, Buildings.def("smelter").cost[item])
	p.start_placing("smelter")


func _demo_vent(main: Node, mode: String) -> void:
	var world: World = main.world
	var anchors := world.vents.spots.keys()
	anchors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - world.gen.spawn_cell).length() < Vector2(b - world.gen.spawn_cell).length())
	var vent: Vector2i = anchors[0]
	var player: Player = main.get_node("Logic/Objects/Player1")
	player.global_position = world.center_of(vent + VENT_STAND)
	player.facing = Vector2.UP
	for anchor: Vector2i in anchors:
		world.vents.see([anchor])
	if args.get("log", "0") == "1":
		main.hud.colony_log.set_journal_tab("vents")
	print("vent ", vent, " at=%d,%d" % [player.world.cell_of(player.global_position).x, player.world.cell_of(player.global_position).y])
	if mode != "built":
		return
	world.seen_items["frame"] = true
	world.seen_items["glass"] = true
	world.place_building("geothermal_tap", vent)
	for offset: Vector2i in [Vector2i(-4, 0), Vector2i(3, 0), Vector2i(-4, 2), Vector2i(3, 2), Vector2i(0, -4), Vector2i(-4, -2), Vector2i(3, -2)]:
		if world.placement_error("hot_spring", vent + offset) == "":
			world.place_building("hot_spring", vent + offset)
			return
	print("no room for a hot spring by the vent")


## Places a shore pump on the land cell beside the nearest water and stands the player next to it.
func _demo_pump(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var c := Vector2i(x, y)
			var d := Vector2(c).distance_to(Vector2(spawn))
			if d < best_d and world.placement_error("shore_pump", c) == "" and world.gen.is_walkable(c + Vector2i(-1, 0)) and world.gen.is_walkable(c + Vector2i(-2, 0)):
				best_d = d
				best = c
	world.place_building("shore_pump", best)
	main.get_node("Logic/Objects/Player1").global_position = world.center_of(best + Vector2i(-2, 1))
	GameClock.set_speed_index(int(args.get("speed", "1")))


## The player on the nearest west bank of a lake, facing the water with the line out.
func _demo_fishing(main: Node) -> void:
	var world: World = main.world
	var spawn := world.gen.spawn_cell
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var c := Vector2i(x, y)
			var d := Vector2(c).distance_to(Vector2(spawn))
			if d < best_d and world.gen.is_walkable(c) and world.gen.region_at(c + Vector2i.RIGHT) == WorldGen.Region.LAKE \
					and world.gen.region_at(c + Vector2i(2, 0)) == WorldGen.Region.LAKE:
				best_d = d
				best = c
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(best)
	p.facing = Vector2.RIGHT
	p.inventory.add(Fishing.ROD)
	if args.has("charge"):  # paused, so the unpressed fish key does not release the cast
		p.fishing.start_charge()
		p.fishing.charge = float(args.charge)
		GameClock.set_speed_index(0)
	elif args.get("cast", "1") != "0":
		p.fishing.cast(best + Vector2i.RIGHT)
	if args.has("catch"):
		p.fish_caught.emit(args.catch, Items.FISH[args.catch].cm.y, true)


func _demo_machines(main: Node, iron: Vector2i) -> void:
	var world: World = main.world
	for item in ["glass", "copper_wire", "aluminium", "iron_plate", "sulfur", "water", "gold_ore", "salt", "regolith"]:
		world.note_item(item)
	var machines: Array[Machine] = []
	for id in ["refinery", "fabricator"]:
		for r in range(2, 9):
			var done := false
			for dx in range(-r, r + 1):
				var c := iron + Vector2i(dx, r)
				if world.placement_error(id, c) == "":
					machines.append(world.place_building(id, c) as Machine)
					done = true
					break
			if done:
				break
	machines[0].deliver("sulfur", 10)
	machines[0].deliver("water", 10)
	machines[1].set_recipe("frame")
	machines[1].deliver("iron_plate", 10)
	machines[1].deliver("aluminium", 5)
	var p: Player = main.get_node("Logic/Objects/Player1")
	if args.get("panel", "0") == "1":
		p.open_panel(machines[1])


func _stand_by_deposit(main: Node, side: String) -> void:
	var dirs := {"right": Vector2i(1, 0), "left": Vector2i(-1, 0), "up": Vector2i(0, -1), "down": Vector2i(0, 1)}
	var d: Vector2i = dirs.get(side, Vector2i(1, 0))
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		var stand: Vector2i = c - d
		var dist := Vector2(c).distance_to(Vector2(world.gen.spawn_cell))
		if world.gen.is_walkable(stand) and not world.gen.deposits.has(stand) and dist < best_d:
			best_d = dist
			best = c
	if not args.has("at"):  # at= has already put the player beside a chosen deposit
		p.global_position = world.center_of(best - d)
	p.facing = Vector2(d)


## Stands player 1 just left of the rare vein of `want` ("1" or "all": any type) nearest the pod. "all" first makes
## every rock and ore rare.
static func stand_by_rare_vein(main: Node, want: String) -> void:
	var world: World = main.world
	if want == "all":
		for c: Vector2i in world.gen.deposits:
			if not Items.is_tree(world.gen.deposits[c].type) and world.gen.deposits[c].type != "plant":
				world.gen.rare_veins[c] = true
		main.vein_sparkle.mark_stale()
	var spawn := Vector2(world.gen.spawn_cell)
	var best := world.gen.spawn_cell
	var best_d := INF
	for c: Vector2i in world.gen.rare_veins:
		var dist := Vector2(c).distance_to(spawn)
		var wanted: bool = want in ["1", "all"] or world.gen.deposits[c].type == want
		if wanted and dist < best_d and world.gen.is_walkable(c + Vector2i.LEFT) and not world.gen.deposits.has(c + Vector2i.LEFT):
			best_d = dist
			best = c
	var player: Player = main.get_node("Logic/Objects/Player1")
	player.global_position = world.center_of(best + Vector2i.LEFT)
	player.facing = Vector2.RIGHT
	main.camera.snap_to_target()


## Stands player 1 just left of the survey case, facing it, and does what `what` asks (see case= above).
func _survey_case(main: Node, what: String) -> void:
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	player.global_position = world.center_of(world.survey_map.cell + Vector2i.LEFT)
	player.facing = Vector2.RIGHT
	main.camera.snap_to_target()
	print("survey case at %s" % world.survey_map.cell)
	if what == "m":
		main.hud.world_map.toggle()
	if what in ["take", "open"]:
		var press := PlayerInput.new()
		press.pressed.append("use")
		player.inject_input(press)
		for i in 3:
			await get_tree().physics_frame
	if what == "open":
		main.hud.world_map.toggle()


## Moves player 1 to the open cell of a region with the most deposits around it.
func _go_to_region(main: Node, region_name: String) -> void:
	var regions := {"plains": WorldGen.Region.RED_PLAINS, "jungle": WorldGen.Region.JUNGLE,
		"highlands": WorldGen.Region.HIGHLANDS, "shore": WorldGen.Region.SHORE}
	var want: int = regions.get(region_name, WorldGen.Region.RED_PLAINS)
	var world: World = main.world
	var best := world.gen.spawn_cell
	var best_score := -1
	for y in range(8, WorldGen.BASE_GRID - 8, 3):
		for x in range(8, WorldGen.BASE_GRID - 8, 3):
			var c := Vector2i(x, y)
			if world.gen.region_at(c) != want or not world.gen.is_walkable(c):
				continue
			var kinds := {}
			var n := 0
			for dy in range(-5, 6):
				for dx in range(-7, 8):
					var d: Dictionary = world.gen.deposits.get(c + Vector2i(dx, dy), {})
					if not d.is_empty():
						n += 1
						kinds[d.type] = true
			var score := n + kinds.size() * 6
			if score > best_score:
				best_score = score
				best = c
	main.get_node("Logic/Objects/Player1").global_position = world.center_of(best)


## Marks the first `n` goals done without rewards or toasts, as if they were played.
## Jumps the clock into event `id` (first day it happens on this seed), `hours_in` after its start.
func _set_weather(id: String, hours_in: float) -> void:
	if Weather.is_uncalled(id):
		Weather.call_event(id, GameClock.absolute_hours())
	var day := Weather.first_day_of(Weather.world_seed, id)
	var hours := Weather.start_hour(id, day) + hours_in
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


func _hold_messages(main: Node) -> void:
	for m: Dictionary in main.hud._messages:
		m.age = TOAST_HOLD


func _watch_sky_drop(main: Node, frames: int) -> void:
	if args.has("sky_away"):
		var cell: Vector2i = main.world.sky_drops.drops.keys()[0]
		print("First sky drop at %s" % cell)
		main.coop.player(1).global_position = main.world.center_of(cell) + Vector2(0.0, float(args.sky_away) * World.TILE)
		main.camera.snap_to_target()
	for i in frames:
		await get_tree().process_frame


func _mark_goals(main: Node, n: int) -> void:
	var tracker: GoalTracker = main.goals
	for i in mini(n, Goals.GOALS.size()):
		tracker.done[Goals.GOALS[i].id] = float(i) * 0.1 + 1.2
	tracker.changed.emit()


## Homes, settlers and goals of colony stage `stage`; the game itself then reaches the stage.
func _demo_stage(main: Node, stage: int) -> void:
	var world: World = main.world
	world.note_item("frame")
	var homes: Array[Habitat] = []
	for offset in STAGE_HOMES:
		var home := world.place_building("habitat", _free_spot(world, "habitat", world.gen.spawn_cell + offset)) as Habitat
		home.pantry = Habitat.PANTRY_MAX
		homes.append(home)
	for i in STAGE_SETTLERS[stage]:
		var home := homes[i % homes.size()]
		var s := world.colony.spawn_settler(home)
		s.global_position = world.center_of(home.door_cell()) + Vector2.RIGHT * World.TILE * (i / homes.size())
	_mark_goals(main, STAGE_GOALS)
	(main.get_node("Logic/Objects/Player1") as Player).global_position = world.center_of(world.gen.spawn_cell) + STAGE_PLAYER * World.TILE
	main.hud.goal_overlay.toasts.clear()  # the goals this base finished, so the stage's own toast comes first


## Scatters `count` settled pickups on screen outside the 2.5-cell magnet radius, for 50-pickup perf checks.
func _spawn_test_pickups(main: Node, count: int) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
	var item_ids := ["regolith", "iron_ore", "copper_ore", "crystal", "gold_ore"]
	for i in count:
		var ring := 3.0 + float(i % 5) * 0.45
		var angle := float(i) * TAU / maxf(float(count), 1.0) * 2.0
		var pk := Pickup.new()
		pk.item_id = item_ids[i % item_ids.size()]
		pk.settle()
		main.objects.add_child(pk)
		pk.global_position = p.global_position + Vector2.from_angle(angle) * (ring * float(World.TILE))


## Clicks the Controls button of `action` and presses Z, which the Zones action already uses.
func _press_z_for(menu: PauseMenu, action: String) -> void:
	var tab: ControlsTab = menu.find_child("ControlsTab", true, false)
	(tab.key_buttons[action] as Button).pressed.emit()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Z
	key.pressed = true
	get_viewport().push_input(key)

