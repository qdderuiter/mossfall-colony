class_name TutorialCard
extends CanvasLayer
## The end of the tutorial, over the pause blur: one button, on to a real game.

signal start_pressed

const TITLE := "YOU ARE READY"
const TEXT := "You can walk, mine, build and pause. The goals in the colony log take it from here, and the pause menu has more tips."
const START_TEXT := "START A NEW GAME"
const START_SUBTITLE := "Choose your colonist and land"
const CARD_WIDTH := 560.0
const TEXT_FONT := 18

var start_button: NeonButton


func _ready() -> void:
	layer = DawnCard.CARD_LAYER
	var root := Control.new()
	root.theme = MenuTheme.make()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var shade := ColorRect.new()
	var blur := ShaderMaterial.new()
	blur.shader = PauseMenu.BLUR_SHADER
	shade.material = blur
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)
	var glass := GlassPanel.new()
	glass.custom_minimum_size.x = CARD_WIDTH
	centre.add_child(glass)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UiSpace.M)
	glass.add_child(rows)
	rows.add_child(MenuTheme.title_row(TITLE))
	var text := MenuTheme.label(TEXT, TEXT_FONT, MenuTheme.TEXT, 1)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(text)
	start_button = NeonButton.new(START_TEXT)
	start_button.subtitle = START_SUBTITLE
	start_button.pressed.connect(start_pressed.emit)
	rows.add_child(start_button)
	start_button.grab_focus.call_deferred()


## Keys the button did not take stop here: Esc would open the pause menu over the card.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
