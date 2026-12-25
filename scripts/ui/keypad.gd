class_name Keypad
extends GridContainer
## An on-screen keyboard, so a gamepad can type: the focus moves over the keys and A presses one.
## The multiplayer panel types addresses on it (#601), the naming field names (#720).

signal key_pressed(key: String)

const ERASE_KEY := "ERASE"
const CLEAR_KEY := "CLEAR"
const TEXT_SIZE := 16


func _init(keys: Array[String], key_columns: int, key_size: Vector2) -> void:
	columns = key_columns
	for text in keys:
		var key := Button.new()
		key.text = text
		key.custom_minimum_size = key_size
		key.add_theme_font_size_override("font_size", TEXT_SIZE)
		key.add_theme_stylebox_override("normal", box(false))
		for state: String in ["hover", "focus", "pressed"]:
			key.add_theme_stylebox_override(state, box(true))
		key.pressed.connect(func() -> void: key_pressed.emit(key.text))  # its label now: a shift key may change it
		add_child(key)


## `text` after the key `key`: ERASE_KEY, CLEAR_KEY or the characters it adds, cut to `max_length`.
static func typed(text: String, key: String, max_length: int) -> String:
	match key:
		ERASE_KEY:
			return text.left(-1)
		CLEAR_KEY:
			return ""
	return (text + key).left(max_length)


static func box(lit: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(MenuTheme.INDIGO, 0.92)
	style.border_color = MenuTheme.SUN if lit else Color(MenuTheme.TEAL, 0.65)
	style.set_border_width_all(2 if lit else 1)
	style.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	style.content_margin_left = UiSpace.M
	style.content_margin_right = UiSpace.M
	return style
