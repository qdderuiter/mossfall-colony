class_name RecipeBook
extends PanelContainer
## Recipe book page (#391): look up unlocked items to see machine, inputs, raw needs and uses.
## Locked recipes render as dark silhouettes with "???" and never leak names, ids or ingredients.

signal pins_changed

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "RecipeBook", "when": "start", "order": 500, "anchor": Control.PRESET_CENTER, "at": -PANEL_SIZE * 0.5,
	"sends": {"pins_changed": "PinnedPanel.refresh"}, "first_player": "bind",
	"toggle": "toggle_recipe_book", "closes_on": "p1_cancel",
}
const PANEL_SIZE := Vector2(760, 520)
const BG_COLOR := Color(0.06, 0.09, 0.14, 0.94)
const BORDER_COLOR := Color(0.28, 0.44, 0.62, 0.75)
const CARD_BG := Color(0.10, 0.14, 0.21, 0.90)
const LOCKED_BG := Color(0.05, 0.07, 0.10, 0.95)
const SILHOUETTE_COLOR := Color(0.04, 0.06, 0.09, 1.0)
const TEXT_COLOR := Color(0.92, 0.95, 0.98)
const MUTED_COLOR := Color(0.62, 0.70, 0.80)
const LOCKED_TEXT := "???"
const MACHINE_ORDER: Array[String] = ["smelter", "refinery", "fabricator", "grow_dome", "hand"]  # "hand" is Recipes.HAND

var is_open := false
var world: World  # whose seen items `toggle` opens the book with
var seen_items: Dictionary = {}
var selected_id := ""
var search_query := ""

var _search: LineEdit
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _title: Label
var _close_btn: Button
var _count_label: Label


func _init() -> void:
	visible = false
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	_build_ui()


func _build_ui() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = BG_COLOR
	panel_style.border_color = BORDER_COLOR
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(UiSpace.RADIUS_PANEL)
	panel_style.content_margin_left = UiSpace.M
	panel_style.content_margin_right = UiSpace.M
	panel_style.content_margin_top = UiSpace.M
	panel_style.content_margin_bottom = UiSpace.M
	add_theme_stylebox_override("panel", panel_style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiSpace.M)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", UiSpace.S)
	root.add_child(header)

	_title = Label.new()
	_title.text = "Recipe book"
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", TEXT_COLOR)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 13)
	_count_label.add_theme_color_override("font_color", MUTED_COLOR)
	header.add_child(_count_label)

	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	_search = LineEdit.new()
	_search.placeholder_text = "Search unlocked recipes..."
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(txt: String) -> void:
		search_query = txt
		refresh()
	)
	_search.focus_entered.connect(func() -> void: GameSession.typing = true)
	_search.focus_exited.connect(func() -> void: GameSession.typing = false)
	root.add_child(_search)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", UiSpace.M)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(310, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", UiSpace.M)
	scroll.add_child(_list_box)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var d_style := StyleBoxFlat.new()
	d_style.bg_color = CARD_BG
	d_style.set_corner_radius_all(UiSpace.RADIUS_PANEL)
	d_style.content_margin_left = UiSpace.M
	d_style.content_margin_right = UiSpace.M
	d_style.content_margin_top = UiSpace.M
	d_style.content_margin_bottom = UiSpace.M
	detail_panel.add_theme_stylebox_override("panel", d_style)
	body.add_child(detail_panel)

	var d_scroll := ScrollContainer.new()
	d_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_child(d_scroll)

	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", UiSpace.M)
	d_scroll.add_child(_detail_box)


func bind(p_world: World, _player: Player) -> void:
	world = p_world


func open(p_seen: Dictionary) -> void:
	seen_items = p_seen
	is_open = true
	visible = true
	refresh()


func close() -> void:
	is_open = false
	visible = false
	if _search != null and _search.has_focus():
		_search.release_focus()
		GameSession.typing = false


func _exit_tree() -> void:
	if _search != null and _search.has_focus():
		GameSession.typing = false


func toggle() -> void:
	if is_open:
		close()
	else:
		open(world.seen_items if world != null else {})


func select_recipe(id: String) -> void:
	if not Recipes.RECIPES.has(id):
		return
	if not Recipes.is_unlocked(id, seen_items):
		selected_id = ""
	else:
		selected_id = id
	_render_detail()


## Pure view data for one recipe entry. Locked entries expose no name, id or ingredients.
static func entry_data(id: String, seen: Dictionary) -> Dictionary:
	if not Recipes.is_unlocked(id, seen):
		return {
			"locked": true,
			"label": LOCKED_TEXT,
			"machine": "Locked recipe",
			"time": 0.0,
			"inputs": {},
			"outputs": {},
			"raw_needs": {},
			"used_in": [],
		}
	var r: Dictionary = Recipes.RECIPES[id]
	var out_dict: Dictionary = r.out
	var out_item: String = String(out_dict.keys()[0])
	var raw_uses: Array[String] = Recipes.used_in(out_item)
	var uses: Array[String] = []
	for uid: String in raw_uses:
		if Recipes.is_unlocked(uid, seen):
			uses.append(Recipes.recipe_name(uid))
		else:
			uses.append(LOCKED_TEXT)
	return {
		"locked": false,
		"id": id,
		"label": Recipes.recipe_name(id),
		"machine": _machine_name(String(r.machine)),
		"time": float(r.time),
		"inputs": (r["in"] as Dictionary).duplicate(),
		"outputs": out_dict.duplicate(),
		"raw_needs": Recipes.raw_needs(out_item, 1),
		"used_in": uses,
	}


static func _machine_name(machine: String) -> String:
	return String(Buildings.def(machine).name) if Buildings.DEFS.has(machine) else machine.capitalize()


func refresh() -> void:
	for ch in _list_box.get_children():
		ch.queue_free()
		_list_box.remove_child(ch)

	var total := 0
	var unlocked := 0
	var q := search_query.strip_edges().to_lower()
	var first_unlocked := ""

	for m: String in MACHINE_ORDER:
		var ids := Recipes.for_machine(m)
		if ids.is_empty():
			continue
		var m_name := _machine_name(m)
		var rows: Array[Control] = []
		for id: String in ids:
			total += 1
			var is_un := Recipes.is_unlocked(id, seen_items)
			if is_un:
				unlocked += 1
				if first_unlocked == "":
					first_unlocked = id
			# Search only filters unlocked recipes so typing a locked name never confirms it exists.
			if q != "":
				if not is_un:
					continue
				if not Recipes.recipe_name(id).to_lower().contains(q):
					continue
			rows.append(_make_row(id, is_un))
		if rows.is_empty():
			continue
		var hdr := Label.new()
		hdr.text = m_name
		hdr.add_theme_font_size_override("font_size", 12)
		hdr.add_theme_color_override("font_color", MUTED_COLOR)
		_list_box.add_child(hdr)
		for row: Control in rows:
			_list_box.add_child(row)

	_count_label.text = "%d / %d unlocked" % [unlocked, total]
	if selected_id != "" and (not Recipes.RECIPES.has(selected_id) or not Recipes.is_unlocked(selected_id, seen_items)):
		selected_id = ""
	if selected_id == "" and first_unlocked != "":
		selected_id = first_unlocked
	_render_detail()


func _make_row(id: String, unlocked: bool) -> Control:
	var btn := Button.new()
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 36)
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	style.content_margin_left = UiSpace.L
	style.content_margin_right = UiSpace.S

	if unlocked:
		style.bg_color = CARD_BG
		btn.text = Recipes.recipe_name(id)
		btn.add_theme_color_override("font_color", TEXT_COLOR)
		btn.pressed.connect(func() -> void: select_recipe(id))
	else:
		style.bg_color = LOCKED_BG
		btn.text = LOCKED_TEXT
		btn.add_theme_color_override("font_color", MUTED_COLOR)
		btn.disabled = true
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("disabled", style)

	var sil := ColorRect.new()
	sil.position = Vector2(10, 9)
	sil.size = Vector2(18, 18)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if unlocked:
		var out_item: String = String((Recipes.RECIPES[id].out as Dictionary).keys()[0])
		sil.color = Items.ITEMS.get(out_item, {}).get("color", Color(0.55, 0.72, 0.88))
	else:
		sil.color = SILHOUETTE_COLOR
	btn.add_child(sil)
	return btn


func _render_detail() -> void:
	for ch in _detail_box.get_children():
		ch.queue_free()
		_detail_box.remove_child(ch)

	if selected_id == "" or not Recipes.is_unlocked(selected_id, seen_items):
		var sil := ColorRect.new()
		sil.custom_minimum_size = Vector2(56, 56)
		sil.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		sil.color = SILHOUETTE_COLOR
		_detail_box.add_child(sil)
		_add_detail_label(LOCKED_TEXT, 20, MUTED_COLOR)
		_add_detail_label("Discover the required materials to unlock this recipe.", 13, MUTED_COLOR)
		return

	var info := entry_data(selected_id, seen_items)
	var out_dict: Dictionary = info.outputs
	var out_item: String = String(out_dict.keys()[0])
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(48, 48)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	swatch.color = Items.ITEMS.get(out_item, {}).get("color", Color(0.55, 0.72, 0.88))
	_detail_box.add_child(swatch)

	_add_detail_label(String(info.label), 22, TEXT_COLOR)
	var pin_btn := Button.new()
	var is_pinned := GameSettings.is_recipe_pinned(selected_id)
	var at_cap := not is_pinned and GameSettings.pinned_recipes.size() >= GameSettings.MAX_PINNED_RECIPES
	pin_btn.text = "Unpin" if is_pinned else ("Pin (%d/%d)" % [GameSettings.pinned_recipes.size(), GameSettings.MAX_PINNED_RECIPES] if at_cap else "Pin")
	pin_btn.disabled = at_cap
	pin_btn.tooltip_text = "Unpin a recipe first (max %d)" % GameSettings.MAX_PINNED_RECIPES if at_cap else ("Remove from HUD checklist" if is_pinned else "Pin to HUD checklist")
	pin_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pin_btn.pressed.connect(func() -> void:
		if GameSettings.toggle_pinned_recipe(selected_id):
			pins_changed.emit()
		_render_detail()
	)
	_detail_box.add_child(pin_btn)
	_add_detail_label("Made in: %s (%d s)" % [String(info.machine), roundi(float(info.time))], 13, MUTED_COLOR)

	_add_detail_label("Inputs", 14, TEXT_COLOR)
	var in_parts: PackedStringArray = []
	var inputs: Dictionary = info.inputs
	for k: String in inputs:
		in_parts.append("%d %s" % [int(inputs[k]), Items.item_name(k)])
	_add_detail_label(", ".join(in_parts), 13, MUTED_COLOR)

	_add_detail_label("Raw needs (per batch)", 14, TEXT_COLOR)
	var raw_parts: PackedStringArray = []
	var raw: Dictionary = info.raw_needs
	for k: String in raw:
		raw_parts.append("%d %s" % [int(raw[k]), Items.item_name(k)])
	_add_detail_label(", ".join(raw_parts), 13, MUTED_COLOR)

	_add_detail_label("Used in", 14, TEXT_COLOR)
	var uses: Array = info.used_in
	_add_detail_label(", ".join(PackedStringArray(uses)) if not uses.is_empty() else "End product", 13, MUTED_COLOR)


func _add_detail_label(txt: String, font_size: int, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	_detail_box.add_child(lbl)


## Collects all visible text strings in this panel (used by tests to prove locked names never leak).
func visible_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	_collect_texts(self, out)
	return out


func _collect_texts(node: Node, out: PackedStringArray) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	if node is Control and (node as Control).tooltip_text != "":
		out.append((node as Control).tooltip_text)
	for ch in node.get_children():
		_collect_texts(ch, out)
