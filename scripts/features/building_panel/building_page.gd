class_name BuildingPage
extends VBoxContainer
## What a BuildingPanel shows between its header and its footer: a column of sections. A kind of building extends it.
## Nothing signals when a building changes, so the panel calls `refresh` every frame.

const HEADING := 16
const DETAIL := 14
const ROW_ICON := 40.0

var screen: BuildingScreen
var icons: ModelIcons
var upgrade: UpgradeBlock  # the pages of buildings with an upgrade make one
var player: Player:
	get:
		return screen.player


func _init(p_screen: BuildingScreen) -> void:
	screen = p_screen
	MenuTheme.stack(self, UiSpace.MID)
	size_flags_horizontal = SIZE_EXPAND_FILL


## Shows the building as it is now.
func refresh() -> void:
	pass


## The line under the building's name, and its colour.
func state_text() -> String:
	return ""


func state_color() -> Color:
	return MenuTheme.DIM


## New buttons for the bottom left.
func footer() -> Array[PanelButton]:
	return [bind(PanelButton.new("Remove", PanelButton.Kind.QUIET), player.request_removal.bind(screen.building.cell))]


## New buttons for the bottom right corner, right of Close, which is the panel's own.
func footer_right() -> Array[PanelButton]:
	return []


## Something new for the right end of the header, null for nothing.
func header_extra() -> Control:
	return null


## The button that has the focus when the page opens, null for Close. `left_view` is the view it replaces, null when the
## panel opens. Never Remove or an upgrade.
func first_focus(_left_view: Variant) -> PanelButton:
	return null


## The control at the top of the page, which the panel shows scrolled all the way up; null for none.
func top_control() -> PanelButton:
	return null


## Who gets the focus when `gone` disappears, null for Close.
func focus_after(_gone: PanelButton) -> PanelButton:
	return null


## A new section, with room for `rows` in it.
func add_section() -> VBoxContainer:
	var block := PanelContainer.new()
	block.mouse_filter = MOUSE_FILTER_IGNORE
	block.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.BLOCK, UiSpace.RADIUS_HUD, UiSpace.L, UiSpace.WIDE))
	var rows := MenuTheme.stack(VBoxContainer.new(), UiSpace.MID)
	block.add_child(rows)
	add_child(block)
	return rows


## `picture` | heading over a line of detail | `control`. Returns the two texts.
func add_row(rows: BoxContainer, picture: Control, control: Control) -> Array[Label]:
	var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	var texts := MenuTheme.stack(VBoxContainer.new(), 0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	var lines: Array[Label] = [line(HEADING), line(DETAIL, MenuTheme.DIM)]
	for text in lines:
		texts.add_child(text)
	row.add_child(picture)
	row.add_child(texts)
	control.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(control)
	rows.add_child(row)
	return lines


## A rounded progress bar over `canvas`, `share` of it filled with `color`.
static func draw_bar(canvas: Control, share: float, color: Color) -> void:
	var radius := canvas.size.y * 0.5
	MenuTheme.draw_gradient_box(canvas, Rect2(Vector2.ZERO, canvas.size), radius, MenuTheme.BUTTON, MenuTheme.BUTTON)
	if share > 0.0:
		var done := Vector2(maxf(canvas.size.y, canvas.size.x * share), canvas.size.y)
		MenuTheme.draw_gradient_box(canvas, Rect2(Vector2.ZERO, done), radius, color, color)


## A text that is cut off rather than making the panel wider.
static func line(font_size: int, color := MenuTheme.TEXT) -> Label:
	var out := MenuTheme.label("", font_size, color, 0, 0.3)
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.size_flags_horizontal = SIZE_EXPAND_FILL
	return out


## `button`, which does `action` when it can be used and says why when it cannot.
func bind(button: PanelButton, action: Callable) -> PanelButton:
	button.chosen.connect(action)
	return button


## Two buttons side by side, equally wide.
func add_pair(rows: BoxContainer, left: PanelButton, right: PanelButton) -> void:
	var pair := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	for button: PanelButton in [left, right]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		pair.add_child(button)
	rows.add_child(pair)
