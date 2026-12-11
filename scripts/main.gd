extends Node3D
## Sets up a run: generates the world, spawns the player, wires the HUD. The game logic lives in
## the hidden 2D `Logic` layer (World, Objects with the players and buildings); everything
## you see is 3D: terrain chunks, sun, camera and the stop-gap views.

@export var world_seed := 0  # 0 = random each run

@onready var world: World = $Logic/World
@onready var objects: Node2D = $Logic/Objects
@onready var hud = $HUD

var gen: WorldGen
var camera: CameraRig
var light: WorldLight
var views: StopgapViews


func _process(_delta: float) -> void:
	light.set_daylight(GameClock.daylight())


func _ready() -> void:
	GameClock.elapsed = 0.0
	GameClock.set_speed_index(1)
	var s := world_seed if world_seed != 0 else randi()
	gen = WorldGen.new().generate(s)
	world.objects_parent = objects
	world.build(gen)
	world.place_building("crash_pod", gen.spawn_cell)
	$Terrain.add_child(world.terrain_view)
	light = WorldLight.new()
	add_child(light)
	views = StopgapViews.new()
	add_child(views)
	views.setup(world, world.terrain_view)
	var c1 := GameSession.character_for(1)  # chosen on the character select screen
	var p1 := spawn_player(1, c1.suit, c1.accent)
	camera = CameraRig.new()
	camera.player = p1
	camera.terrain = world.terrain_view
	var rect := world.map_rect()
	camera.limit = Rect2(Space.to_3d(rect.position).x, Space.to_3d(rect.position).z,
		rect.size.x * Space.PX_TO_M, rect.size.y * Space.PX_TO_M)
	add_child(camera)
	var ambience := Ambience.new()
	ambience.world = world
	ambience.player = p1
	add_child(ambience)
	print("World seed: ", s)


func spawn_player(index: int, suit: Color, accent: Color) -> Player:
	var p := Player.new()
	p.name = "Player%d" % index
	p.player_index = index
	p.suit_color = suit
	p.accent_color = accent
	p.world = world
	p.add_to_group("players")
	p.global_position = world.center_of(gen.spawn_cell + Vector2i(0, 1)) + Vector2((index - 1) * 40, 8)
	objects.add_child(p)
	hud.add_player(p)
	if views != null:
		views.add_player(p)
	return p
