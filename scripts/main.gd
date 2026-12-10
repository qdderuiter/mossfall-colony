extends Node2D
## Sets up a run: generates the world, spawns the player, wires the HUD.

@export var world_seed := 0  # 0 = random each run

@onready var world: World = $World
@onready var objects: Node2D = $Objects
@onready var hud = $HUD

var gen: WorldGen
var _night: CanvasModulate

const NIGHT_TINT := Color(0.38, 0.42, 0.68)
const DUSK_TINT := Color(1.0, 0.78, 0.62)


func _process(_delta: float) -> void:
	var light := GameClock.daylight()
	# warm tint around dawn and dusk, cool blue at night
	var warm: float = 1.0 - abs(light - 0.5) * 2.0 if light > 0.0 and light < 1.0 else 0.0
	_night.color = NIGHT_TINT.lerp(Color.WHITE, light).lerp(DUSK_TINT, warm * 0.5)


func _ready() -> void:
	GameClock.elapsed = 0.0
	GameClock.set_speed_index(1)
	var s := world_seed if world_seed != 0 else randi()
	gen = WorldGen.new().generate(s)
	world.objects_parent = objects
	world.build(gen)
	world.place_building("crash_pod", gen.spawn_cell)
	_night = CanvasModulate.new()
	add_child(_night)
	var c1 := GameSession.character_for(1)  # chosen on the character select screen
	var p1 := spawn_player(1, c1.suit, c1.accent)
	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	cam.zoom = Vector2(1.25, 1.25)
	var rect := world.map_rect()
	cam.limit_left = int(rect.position.x)
	cam.limit_top = int(rect.position.y)
	cam.limit_right = int(rect.end.x)
	cam.limit_bottom = int(rect.end.y)
	p1.add_child(cam)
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
	return p
