class_name SleepFade
extends CanvasLayer
## The gentle dimming while someone sleeps, with the passing clock. It sits under the HUD and the pause menu
## and lets the mouse through; the colony stays visible working behind it.

const FADE_LAYER := 0  # above the 3D world, below every HUD layer
const DIM := Color(0.03, 0.04, 0.12)
const DIM_ALPHA := 0.6
const FADE_SECONDS := 1.5  # real time to fade fully in or out
const TEXT_SIZE := 28
const TEXT_TOP := 0.3  # share of the screen height the clock sits at

var sleep: NightSleep
var rect: ColorRect
var _label: Label


func _ready() -> void:
	layer = FADE_LAYER
	rect = ColorRect.new()
	rect.color = Color(DIM, 0.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	_label = MenuTheme.label("", TEXT_SIZE, MenuTheme.SUN, 6, 0.4)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_label.anchor_top = TEXT_TOP
	_label.anchor_bottom = TEXT_TOP
	_label.visible = false
	add_child(_label)


func _process(delta: float) -> void:
	var asleep := sleep.is_active()
	rect.color.a = move_toward(rect.color.a, DIM_ALPHA if asleep else 0.0, DIM_ALPHA * delta / FADE_SECONDS)
	_label.visible = asleep
	if asleep:
		var minute := GameClock.minutes_of_day()
		_label.text = "Sleeping... %02d:%02d" % [minute / 60, minute % 60]
