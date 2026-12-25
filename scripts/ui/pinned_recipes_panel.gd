class_name PinnedRecipesPanel
extends PanelContainer
## Compact top-right HUD checklist showing up to 3 pinned recipes and their combined raw needs (#392).
## Stays clear of GoalOverlay and AlertStrip (top left), and StatusBlock and Minimap (bottom right).

signal unpinned(recipe_id: String)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "PinnedPanel", "when": "start", "order": 1100, "gets": {"deposit_list": "DepositList"}, "first_player": "bind"}
const TOP := 84.0  # below Help badge and LastEventChip
const MARGIN := float(UiSpace.M)  # distance from right screen edge
const STACK_GAP := float(UiSpace.S)  # gap under DepositList when DepositList is visible
const PANEL_W := 248.0
const TITLE_FONT := 13
const ROW_FONT := 12
const REFRESH := 0.25  # seconds between live inventory refreshes

var player: Player
var world: World
var deposit_list: DepositList
var colony_log: ColonyLog

var _root: VBoxContainer
var _age := 1.0e9


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PANEL_W, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(MenuTheme.HUD_GLASS, 0.84)
	style.border_color = Color(0.55, 0.85, 0.95, 0.28)
	style.set_border_width_all(1)
	style.set_corner_radius_all(UiSpace.RADIUS_HUD)
	style.content_margin_left = UiSpace.M
	style.content_margin_right = UiSpace.M
	style.content_margin_top = UiSpace.S
	style.content_margin_bottom = UiSpace.S
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 6
	style.anti_aliasing = true
	add_theme_stylebox_override("panel", style)

	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", UiSpace.TIGHT)
	add_child(_root)


## Counts what the first player `p_player` and the crates of `p_world` hold.
func bind(p_world: World, p_player: Player) -> void:
	player = p_player
	world = p_world
	refresh()


func _process(delta: float) -> void:
	_age += delta
	if _age >= REFRESH:
		refresh()
	else:
		_reposition()


## Combined raw resource totals across all valid pinned recipe ids.
static func total_raw_needs(recipe_ids: Array[String]) -> Dictionary:
	var totals: Dictionary = {}
	for id: String in recipe_ids:
		if not Recipes.RECIPES.has(id):
			continue
		var r: Dictionary = Recipes.RECIPES[id]
		var out_dict: Dictionary = r.out
		if out_dict.is_empty():
			continue
		var out_item: String = String(out_dict.keys()[0])
		var raw: Dictionary = Recipes.raw_needs(out_item, 1)
		for k: String in raw:
			totals[k] = int(totals.get(k, 0)) + int(raw[k])
	return totals


## Total units of `item_id` held in the player's bag plus colony crates and silos.
static func held_count(item_id: String, p_player: Player, p_world: World) -> int:
	var total := 0
	if p_player != null and p_player.inventory != null:
		total += p_player.inventory.count(item_id)
	if p_world != null:
		var seen_b: Dictionary = {}
		for b: Building in p_world.buildings.values():
			if b == null or seen_b.has(b):
				continue
			seen_b[b] = true
			if Logistics.BUILD_STORAGE_IDS.has(b.id) and b.storage != null:
				total += b.storage.count(item_id)
	return total


## Sorted checklist rows: [{id, name, have, need, met}].
static func checklist_rows(recipe_ids: Array[String], p_player: Player, p_world: World) -> Array[Dictionary]:
	var totals := total_raw_needs(recipe_ids)
	var rows: Array[Dictionary] = []
	for item_id: String in totals:
		var need := int(totals[item_id])
		var have := held_count(item_id, p_player, p_world)
		rows.append({
			"id": item_id,
			"name": Items.item_name(item_id),
			"have": have,
			"need": need,
			"met": have >= need,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.name).to_lower() < String(b.name).to_lower()
	)
	return rows


## Rebuilds the checklist rows and updates visibility and position.
func refresh() -> void:
	_age = 0.0
	var pins: Array[String] = []
	for id: String in GameSettings.pinned_recipes:
		if Recipes.RECIPES.has(id):
			pins.append(id)
	visible = not pins.is_empty() and not _edge_taken()
	if not visible:
		return

	for ch in _root.get_children():
		ch.queue_free()
		_root.remove_child(ch)

	var header := Label.new()
	header.text = "Pinned recipes (%d/%d)" % [pins.size(), GameSettings.MAX_PINNED_RECIPES]
	header.add_theme_font_size_override("font_size", TITLE_FONT)
	header.add_theme_color_override("font_color", MenuTheme.SUN)
	_root.add_child(header)

	for id: String in pins:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiSpace.S)
		var lbl := Label.new()
		lbl.text = "• " + Recipes.recipe_name(id)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", ROW_FONT)
		lbl.add_theme_color_override("font_color", MenuTheme.TEXT)
		row.add_child(lbl)

		var x_btn := Button.new()
		x_btn.text = "×"
		x_btn.focus_mode = Control.FOCUS_NONE
		x_btn.tooltip_text = "Unpin " + Recipes.recipe_name(id)
		x_btn.custom_minimum_size = Vector2(20, 20)
		x_btn.flat = true
		x_btn.add_theme_font_size_override("font_size", ROW_FONT)
		x_btn.add_theme_color_override("font_color", Color(MenuTheme.TEXT, 0.7))
		x_btn.pressed.connect(func() -> void:
			GameSettings.toggle_pinned_recipe(id)
			unpinned.emit(id)
			refresh()
		)
		row.add_child(x_btn)
		_root.add_child(row)

	var rows := checklist_rows(pins, player, world)
	if not rows.is_empty():
		var sep := HSeparator.new()
		sep.add_theme_constant_override("separation", UiSpace.TIGHT)
		_root.add_child(sep)
		var sub := Label.new()
		sub.text = "Raw needs"
		sub.add_theme_font_size_override("font_size", ROW_FONT)
		sub.add_theme_color_override("font_color", Color(MenuTheme.TEXT, 0.72))
		_root.add_child(sub)
		for entry: Dictionary in rows:
			var r_box := HBoxContainer.new()
			r_box.add_theme_constant_override("separation", UiSpace.S)
			var met := bool(entry.met)
			var name_lbl := Label.new()
			name_lbl.text = ("%s %s" % ["✓" if met else "○", String(entry.name)])
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_font_size_override("font_size", ROW_FONT)
			name_lbl.add_theme_color_override("font_color", MenuTheme.TEAL if met else MenuTheme.TEXT)
			r_box.add_child(name_lbl)

			var cnt_lbl := Label.new()
			cnt_lbl.text = "%d / %d" % [int(entry.have), int(entry.need)]
			cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cnt_lbl.add_theme_font_size_override("font_size", ROW_FONT)
			cnt_lbl.add_theme_color_override("font_color", MenuTheme.TEAL if met else Color(MenuTheme.SUN, 0.92))
			r_box.add_child(cnt_lbl)
			_root.add_child(r_box)

	var min_sz := get_combined_minimum_size()
	size = Vector2(maxf(PANEL_W, min_sz.x), min_sz.y)
	_reposition()


func _reposition() -> void:
	if not visible:
		return
	var view := get_viewport_rect().size if is_inside_tree() else Vector2(1600, 900)
	var y := TOP
	if deposit_list != null and deposit_list.visible:
		y = deposit_list.position.y + deposit_list.size.y + STACK_GAP
	position = Vector2(view.x - size.x - MARGIN, y)


func _edge_taken() -> bool:
	return colony_log != null and colony_log.visible


## Screen rect currently occupied by this panel.
func panel_rect() -> Rect2:
	return Rect2(position, size)


## Collects all visible label texts inside this panel (used by tests).
func visible_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	_collect_texts(self, out)
	return out


func _collect_texts(node: Node, out: PackedStringArray) -> void:
	if node is Label:
		out.append((node as Label).text)
	for ch in node.get_children():
		_collect_texts(ch, out)
