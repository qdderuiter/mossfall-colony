class_name RemoveDialog
extends GlassPanel
## "Are you sure you want to delete X?" for one colonist, up while `Player.removal_cell` is set. The buttons are for
## the mouse; the player's use and cancel keys (Space / Esc, A / B on a pad) answer it in Player.

const WIDTH := 460.0
const TOP := 90.0  # below the middle of the screen, so the structure stays in view
const STACK_STEP := 130.0  # a second local player's question sits under the first
const TITLE_SIZE := 20
const HINT_SIZE := 14
const BUTTON_SIZE := Vector2(116, 36)
const GAP := UiSpace.M

var player: Player
var title := Label.new()
var delete_button := Button.new()
var cancel_button := Button.new()
var _hint := Label.new()


func _init(p_player: Player) -> void:
	super()
	player = p_player
	name = "RemoveDialog%d" % player.player_index
	theme = MenuTheme.make()
	custom_minimum_size = Vector2(WIDTH, 0)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	position = Vector2(-WIDTH * 0.5, TOP + STACK_STEP * (player.player_index - 1))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", GAP)
	add_child(box)
	title.add_theme_font_size_override("font_size", TITLE_SIZE)
	title.add_theme_color_override("font_color", MenuTheme.SUN)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = WIDTH - UiSpace.L * 2  # the glass panel's margins
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_hint.add_theme_font_size_override("font_size", HINT_SIZE)
	_hint.add_theme_color_override("font_color", MenuTheme.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", GAP)
	box.add_child(buttons)
	for entry: Array in [[cancel_button, "Cancel", player.cancel_removal], [delete_button, "Delete", player.confirm_removal]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.custom_minimum_size = BUTTON_SIZE
		button.focus_mode = Control.FOCUS_NONE  # a focused button would also take Space and Enter
		button.add_theme_stylebox_override("normal", Keypad.box(false))
		button.add_theme_stylebox_override("hover", Keypad.box(true))
		button.add_theme_stylebox_override("pressed", Keypad.box(true))
		button.pressed.connect(entry[2])
		buttons.add_child(button)


func _process(delta: float) -> void:
	super(delta)
	var asked := is_instance_valid(player) and player.removal_cell != Player.NO_CELL
	if asked and not visible:
		title.text = "Are you sure you want to delete %s?" % player.removal_name()
		_hint.text = InputSetup.with_keys("{use} delete    {cancel} keep it", player)
		reset_size()
	visible = asked
