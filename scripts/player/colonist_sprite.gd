class_name ColonistSprite
extends Sprite2D
## The rendered colonist: 8 facing directions with an idle frame and an 8-frame
## walk cycle, recolored per character with colonist.gdshader.
## Sheets come from tools/blender/colonist_sprites.py (rows = directions,
## column 0 = idle, columns 1-8 = walk).

const COLOR_SHEET := preload("res://assets/characters/colonist_color.png")
const MASK_SHEET := preload("res://assets/characters/colonist_mask.png")
const SHADER := preload("res://scripts/player/colonist.gdshader")
const COLS := 9
const DIRS := 8
const WALK_FRAMES := 8
const FEET := Vector2(128, 192)  # where the feet touch the ground in a 256px cell
const GAME_SCALE := 0.4          # cell pixels to world pixels in game
const WALK_CYCLE_PX := 120.0     # world distance covered by one full walk cycle

## 0 = facing down (toward the camera), then clockwise on screen:
## 1 down-right, 2 right, 3 up-right, 4 up, 5 up-left, 6 left, 7 down-left.
var direction := 0:
	set(v):
		direction = posmod(v, DIRS)
		_update_frame()
var suit_color := Color.WHITE:
	set(v):
		suit_color = v
		(material as ShaderMaterial).set_shader_parameter("suit_color", v)
var accent_color := Color.WHITE:
	set(v):
		accent_color = v
		(material as ShaderMaterial).set_shader_parameter("accent_color", v)
var walking := false
var _cycle := 0.0  # 0..1 through the walk cycle


func _init() -> void:
	texture = COLOR_SHEET
	hframes = COLS
	vframes = DIRS
	centered = false
	offset = -FEET
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("mask_tex", MASK_SHEET)
	material = mat


## Direction index for a movement or facing vector in screen space.
static func direction_for(v: Vector2) -> int:
	return posmod(roundi(atan2(v.x, v.y) / (PI / 4.0)), DIRS)


func face(v: Vector2) -> void:
	if v.length() > 0.01:
		direction = direction_for(v)


## Advance the walk cycle by the distance moved this frame; 0 stands still.
func move(distance: float) -> void:
	walking = distance > 0.01
	if walking:
		_cycle = fposmod(_cycle + distance / WALK_CYCLE_PX, 1.0)
	else:
		_cycle = 0.0
	_update_frame()


func walk_frame() -> int:
	return 1 + int(_cycle * WALK_FRAMES) % WALK_FRAMES if walking else 0


func _update_frame() -> void:
	frame = direction * COLS + walk_frame()
