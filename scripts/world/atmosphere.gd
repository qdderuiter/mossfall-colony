class_name Atmosphere
extends CanvasLayer
## Full-screen sunlight and haze over the world, under the HUD.

const SHADER := preload("res://scripts/world/atmosphere.gdshader")

var _rect: ColorRect


func _init() -> void:
	name = "Atmosphere"
	layer = 0
	follow_viewport_enabled = false
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_rect.material = mat
	add_child(_rect)


func set_daylight(light: float) -> void:
	(_rect.material as ShaderMaterial).set_shader_parameter("sun", light)
