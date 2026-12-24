class_name TipViews
## Builds the controls that show tips: one row (picture and text) and the Tips page's list.

const ICON_PX := 40.0
const TEXT_WIDTH := 520.0
const LIST_HEIGHT := 440.0  # fits the page under the title and above BACK on the 900 px tall UI
const TEXT_FONT := 17
const TEXT_SPACING := 2  # extra px between two letters
const ROW_GAP := UiSpace.M
const SCROLLBAR_ROOM := UiSpace.M  # keeps the scrollbar off the replay buttons
const REPLAY_SIZE := Vector2(90, 34)
const REPLAY_NAME := "Replay"


## One tip: its picture and its text. A `snug` row is as wide as its longest line of text, so centring the row
## centres what the player reads. The rows of a list keep `TEXT_WIDTH`, so their buttons line up.
static func row(tip: Dictionary, prefix := "", snug := false) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", ROW_GAP)
	var icon := TextureRect.new()
	icon.texture = StatusLamps.item_icon(tip.icon)
	icon.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var label := MenuTheme.label(prefix + Tips.text_of(tip), TEXT_FONT, MenuTheme.TEXT, TEXT_SPACING)
	if snug:
		label.text = _wrapped(label.text)  # a label that wraps by itself keeps the full width, however short its lines
	else:
		label.custom_minimum_size.x = TEXT_WIDTH
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(label)
	return box


## `text` with a line break at each place where it wraps at `TEXT_WIDTH`.
static func _wrapped(text: String) -> String:
	var paragraph := TextParagraph.new()
	paragraph.width = TEXT_WIDTH
	paragraph.add_string(text, MenuTheme.font(TEXT_SPACING), TEXT_FONT)
	var lines := PackedStringArray()
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)  # the index of its first character and of the one after its last
		lines.append(text.substr(span.x, span.y - span.x).strip_edges())  # without the space it wraps at
	return "\n".join(lines)


## A scrolling list of `tips`, each with a button that calls `replay` with its tip.
static func list(tips: Array[Dictionary], replay: Callable) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # a pad or the arrow keys scroll the list
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", ROW_GAP)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tip in tips:
		var line := row(tip)
		var button := Button.new()
		button.name = REPLAY_NAME
		button.text = Tips.REPLAY_BUTTON
		button.custom_minimum_size = REPLAY_SIZE
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(replay.bind(tip))
		line.add_child(button)
		rows.add_child(line)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", SCROLLBAR_ROOM)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(rows)
	scroll.add_child(margin)
	return scroll
