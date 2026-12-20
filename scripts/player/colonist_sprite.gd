class_name ColonistSprite
extends Sprite2D
## The rendered colonist on the character select cards: the idle frame in any of 8 facing directions,
## recolored per character with colonist.gdshader. (In game the colonist is a 3D model, see StopgapViews.)
## The sheet comes from tools/blender/colonist_sprites.py:
##   rows = 8 directions, column 0 = idle, columns 1-8 = walk (256px cells)

const COLOR_SHEET := preload("res://assets/characters/colonist_color.png")
const MASK_SHEET := preload("res://assets/characters/colonist_mask.png")
const SHADER := preload("res://scripts/player/colonist.gdshader")
const COLS := 9
const DIRS := 8
const FEET := Vector2(128, 192)  # where the feet touch the ground in a 256px cell

## 0 = facing down (toward the camera), then clockwise on screen:
## 1 down-right, 2 right, 3 up-right, 4 up, 5 up-left, 6 left, 7 down-left.
var direction := 0:
	set(v):
		direction = posmod(v, DIRS)
		frame = direction * COLS
var suit_color := Color.WHITE:
	set(v):
		suit_color = v
		(material as ShaderMaterial).set_shader_parameter("suit_color", v)
var accent_color := Color.WHITE:
	set(v):
		accent_color = v
		(material as ShaderMaterial).set_shader_parameter("accent_color", v)


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture = COLOR_SHEET
	hframes = COLS
	vframes = DIRS
	offset = -FEET
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("mask_tex", MASK_SHEET)
	material = mat
