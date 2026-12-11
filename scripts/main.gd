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
	add_child(_make_post_fx())
	var c1 := GameSession.character_for(1)  # chosen on the character select screen
	var p1 := spawn_player(1, c1.suit, c1.accent)
	var cam := CameraRig.new()
	cam.player = p1
	var rect := world.map_rect()
	cam.limit_left = int(rect.position.x)
	cam.limit_top = int(rect.position.y)
	cam.limit_right = int(rect.end.x)
	cam.limit_bottom = int(rect.end.y)
	p1.add_child(cam)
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
	return p


## Final grade over the world (not the HUD): soft bloom on bright water and
## highlights, a touch more contrast and colour so sprites and ground sit together.
func _make_post_fx() -> WorldEnvironment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = 0  # the HUD (layer 1) stays crisp
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.82
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.6)
	env.set_glow_level(4, 0.3)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	env.adjustment_brightness = 1.0
	var we := WorldEnvironment.new()
	we.name = "PostFX"
	we.environment = env
	return we
