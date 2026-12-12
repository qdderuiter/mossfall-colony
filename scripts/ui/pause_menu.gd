class_name PauseMenu
extends CanvasLayer
## The Esc menu in a run: Resume, Save game, Load game, Quit to menu, Quit to desktop. Built in code
## like the main menu, with the same glass panel and NeonButtons. While it is open game time is
## paused (speed 0) and `GameSession.menu_open` keeps the players still.

signal opened
signal closed

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const LAYER := 60  # above the HUD and the build panel
const DIM := Color(0.01, 0.03, 0.06, 0.62)
const TITLE_FONT := 30
const NOTE_FONT := 17
const PANEL_GAP := 14

var main: Node  # the run (main.gd): save_to, load_slot, autosave
var is_open := false
var _root: Control
var _box: VBoxContainer
var _return_speed := 1
var _page := "main"


func _ready() -> void:
	layer = LAYER
	_root = Control.new()
	_root.theme = MenuTheme.make()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks must not reach the game underneath
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = DIM
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var panel := PanelContainer.new()
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", PANEL_GAP)
	panel.add_child(_box)
	centre.add_child(panel)


func _exit_tree() -> void:
	if is_open:
		GameSession.menu_open = false


## Esc: closes the menu (or steps back from a slot list), or opens it when nothing else in the run is open.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("p1_cancel"):
		return
	if is_open:
		if _page != "main":
			_show_main()
		else:
			close()
		get_viewport().set_input_as_handled()
	elif not _something_open():
		open()
		get_viewport().set_input_as_handled()


## True while a player has the build panel, a placement or a recipe panel up: Esc closes those first.
func _something_open() -> bool:
	for p in get_tree().get_nodes_in_group("players"):
		if p.build_state != Player.BuildState.NONE or p.panel_machine != null:
			return true
	return false


func open() -> void:
	if is_open:
		return
	is_open = true
	_return_speed = GameClock.speed_index
	GameClock.set_speed_index(0)
	GameSession.menu_open = true
	_root.visible = true
	_show_main()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	GameSession.menu_open = false
	GameClock.set_speed_index(_return_speed)
	_root.visible = false
	closed.emit()



## Empties the panel and starts a new page with a title.
func _begin_page(page: String, title: String) -> void:
	_page = page
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_box.add_child(MenuTheme.label(title, TITLE_FONT, MenuTheme.CYAN, 8, 0.4))


func _add_button(text: String, action: Callable) -> NeonButton:
	var b := NeonButton.new(text)
	b.pressed.connect(action)
	_box.add_child(b)
	return b


## Focuses a control next frame, if it is still in the menu by then (pages can change in between).
func _focus_later(c: Control) -> void:
	(func() -> void:
		if is_instance_valid(c) and c.is_inside_tree():
			c.grab_focus()).call_deferred()


func _show_main() -> void:
	_begin_page("main", "PAUSED")
	var first := _add_button("RESUME", close)
	_add_button("SAVE GAME", _show_slots.bind(true))
	var load_button := _add_button("LOAD GAME", _show_slots.bind(false))
	load_button.disabled = not SaveSystem.has_any()
	_add_button("QUIT TO MENU", _quit_to_menu)
	_add_button("QUIT TO DESKTOP", _quit_to_desktop)
	_focus_later(first)


func _show_slots(for_saving: bool) -> void:
	_begin_page("save" if for_saving else "load", "SAVE GAME" if for_saving else "LOAD GAME")
	var slots: Array = range(1, SaveSystem.SLOTS + 1)
	if not for_saving:
		slots.push_front(SaveSystem.AUTOSAVE)
	var list := SaveSlotList.new()
	list.setup(slots, for_saving)
	list.slot_chosen.connect(_on_slot_chosen.bind(for_saving, list))
	_box.add_child(list)
	var back := _add_button("BACK", _show_main)
	if list.buttons.values().all(func(b: NeonButton) -> bool: return b.disabled):
		_focus_later(back)
	else:
		list.focus_first()


func _on_slot_chosen(slot: int, for_saving: bool, list: SaveSlotList) -> void:
	if not for_saving:
		close()
		if main != null:
			main.load_slot(slot)
	elif list.infos[slot].empty:
		_save_and_close(slot)
	else:
		_confirm_overwrite(slot)


func _confirm_overwrite(slot: int) -> void:
	_begin_page("confirm", "OVERWRITE SLOT %d?" % slot)
	_box.add_child(MenuTheme.label(SaveSystem.summary(slot).text, NOTE_FONT, MenuTheme.DIM, 1))
	var no := _add_button("CANCEL", _show_slots.bind(true))
	_add_button("OVERWRITE", _save_and_close.bind(slot))
	_focus_later(no)


func _save_and_close(slot: int) -> void:
	close()
	if main != null:
		main.save_to(slot)


func _quit_to_menu() -> void:
	if main != null:
		main.autosave()
	close()
	Transition.go(self, MAIN_MENU)


func _quit_to_desktop() -> void:
	if main != null:
		main.autosave()
	get_tree().quit()
