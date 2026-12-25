class_name DepositList
extends Control
## The HUD deposit list, top right under the weather line: the deposits prospectors have marked that
## are still in the ground, newest first, with distance and direction from the crash pod. Hidden with
## no marks, and while the colony log or a right-hand build dock needs that edge.

const TOP := 84.0  # below the help badge and the weather line
const MARGIN := float(UiSpace.M)  # distance from the right screen edge
const PAD := Vector2(14.0, 8.0)
const RADIUS: float = UiSpace.RADIUS_HUD
const TITLE_FONT := 14
const LINE_FONT := 13
const LINE_H := 20.0
const FONT_SPACING := 1  # extra px between glyphs, as on the help badge
const FONT_BOLD := 0.2  # embolden strength, as on the help badge
const BASELINE := 0.35  # text baseline below a line's middle, as a share of the font size
const BG_ALPHA := 0.82  # top of the box gradient, as on the help badge
const BG_BOTTOM_ALPHA := 0.85
const OUTLINE_ALPHA := 0.3
const OUTLINE_WIDTH := 1.0
const RIGHT_DOCK_PLAYER := 2  # player_index whose build dock opens on the right, as in BuildMenu
const SHOWN := 4  # newest marks listed; the title carries the total
const REFRESH := 0.25  # s between reads of the marks
const DIRECTIONS: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

var world: World
var menus: Array[BuildMenu] = []  # player 2's dock opens on the right
var colony_log: ColonyLog
var _lines: PackedStringArray = []  # title, then one per listed mark
var _age := 1.0e9


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	_age += delta
	if _age >= REFRESH:
		refresh()


## Rereads the marks and resizes the box to them.
func refresh() -> void:
	_age = 0.0
	_lines.clear()
	if world != null:
		var cells := marked_cells(world)
		if not cells.is_empty():
			_lines.append("Deposits found: %d" % cells.size())
			for c in cells.slice(0, SHOWN):
				_lines.append(mark_text(world, c))
	visible = not _lines.is_empty() and not _edge_taken()
	if not visible:
		return
	var font := MenuTheme.font(FONT_SPACING, FONT_BOLD)
	var width := 0.0
	for i in _lines.size():
		width = maxf(width, font.get_string_size(_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT if i == 0 else LINE_FONT).x)
	size = Vector2(width, _lines.size() * LINE_H) + PAD * 2.0
	position = Vector2(get_viewport_rect().size.x - size.x - MARGIN, TOP)
	queue_redraw()


## The title and the listed marks, as shown.
func lines() -> PackedStringArray:
	return _lines


func _edge_taken() -> bool:
	return (colony_log != null and colony_log.visible) \
		or menus.any(func(m: BuildMenu) -> bool: return m.visible and m.player.player_index == RIGHT_DOCK_PLAYER)


## The marked deposits that are still in the ground, newest first.
static func marked_cells(p_world: World) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in p_world.prospected:
		if not p_world.deposit_at(c).is_empty():
			out.push_front(c)
	return out


## "Iron deposit, 23 cells north-east": a marked deposit seen from the crash pod.
static func mark_text(p_world: World, cell: Vector2i) -> String:
	return "%s, %s" % [Items.deposit_name(p_world.prospected[cell]), bearing_text(p_world, cell)]


## How far and which way `cell` lies from the crash pod, e.g. "7 cells north-east".
static func bearing_text(p_world: World, cell: Vector2i) -> String:
	var pod := p_world.find_building("crash_pod")
	var offset := Vector2(cell - (p_world.gen.spawn_cell if pod == null else pod.cell))
	# angle() is 0 to the east and grows clockwise on screen; one eighth turn per name
	var direction := DIRECTIONS[posmod(roundi(offset.angle() / (TAU / DIRECTIONS.size())), DIRECTIONS.size())]
	return "%d cells %s" % [roundi(offset.length()), direction]


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	MenuTheme.draw_gradient_box(self, box, RADIUS, Color(TopBar.COL_BG, BG_ALPHA), Color(MenuTheme.DEEP, BG_BOTTOM_ALPHA))
	MenuTheme.draw_rounded_outline(self, box, RADIUS, Color(MenuTheme.SUN, OUTLINE_ALPHA), OUTLINE_WIDTH)
	var font := MenuTheme.font(FONT_SPACING, FONT_BOLD)
	for i in _lines.size():
		var font_size := TITLE_FONT if i == 0 else LINE_FONT
		draw_string(font, Vector2(PAD.x, PAD.y + i * LINE_H + LINE_H * 0.5 + font_size * BASELINE), _lines[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, MenuTheme.TEAL if i == 0 else MenuTheme.TEXT)
