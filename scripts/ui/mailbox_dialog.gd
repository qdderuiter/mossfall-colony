class_name MailboxDialog
extends PanelContainer
## Warm paper postcard reader opened from the mailbox or from the Colony Log's Letters tab.
## Player's open MailboxScreen holds the active postcard; this panel renders it.

const HUD_PANEL := {"name": "MailboxDialog", "when": "goals", "order": 2100, "first_player": "bind"}
const WIDTH := 460.0
const PAD := UiSpace.L
const PAPER_BG := Color(0.96, 0.92, 0.83)
const PAPER_BORDER := Color(0.68, 0.56, 0.40)
const INK := Color(0.20, 0.16, 0.12)
const INK_SOFT := Color(0.46, 0.38, 0.28)
const STAMP_RED := Color(0.76, 0.26, 0.20)
const GIFT_COLOR := Color(0.18, 0.48, 0.32)

var player: Player
var world: World
var _box := VBoxContainer.new()
var _stamp_label := Label.new()
var _subject_label := Label.new()
var _body_label := Label.new()
var _sender_label := Label.new()
var _gift_label := Label.new()
var _claim_btn := Button.new()
var _prev_btn := Button.new()
var _next_btn := Button.new()
var _count_label := Label.new()
var _close_btn := Button.new()
var _current_id := ""
var _dirty := true


func _ready() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER_BG
	style.border_color = PAPER_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(UiSpace.RADIUS_PANEL)
	style.set_content_margin_all(PAD)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 14
	add_theme_stylebox_override("panel", style)

	_box.add_theme_constant_override("separation", UiSpace.M)
	add_child(_box)

	var header := HBoxContainer.new()
	_stamp_label.add_theme_color_override("font_color", STAMP_RED)
	_stamp_label.add_theme_font_size_override("font_size", 13)
	_stamp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_stamp_label)
	_count_label.add_theme_color_override("font_color", INK_SOFT)
	_count_label.add_theme_font_size_override("font_size", 13)
	header.add_child(_count_label)
	_box.add_child(header)

	_subject_label.add_theme_color_override("font_color", INK)
	_subject_label.add_theme_font_size_override("font_size", 21)
	_subject_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_subject_label)

	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1.0
	rule.color = Color(PAPER_BORDER, 0.65)
	_box.add_child(rule)

	_body_label.add_theme_color_override("font_color", INK)
	_body_label.add_theme_font_size_override("font_size", 15)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size.x = WIDTH - PAD * 2.0
	_box.add_child(_body_label)

	_sender_label.add_theme_color_override("font_color", INK_SOFT)
	_sender_label.add_theme_font_size_override("font_size", 14)
	_sender_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_sender_label)

	var gift_row := HBoxContainer.new()
	gift_row.add_theme_constant_override("separation", UiSpace.S)
	_gift_label.add_theme_color_override("font_color", GIFT_COLOR)
	_gift_label.add_theme_font_size_override("font_size", 14)
	_gift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_row.add_child(_gift_label)
	_claim_btn.text = "Claim gift"
	_claim_btn.focus_mode = Control.FOCUS_NONE
	_claim_btn.pressed.connect(_on_claim_pressed)
	gift_row.add_child(_claim_btn)
	_box.add_child(gift_row)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", UiSpace.S)
	_prev_btn.text = "< Prev"
	_prev_btn.focus_mode = Control.FOCUS_NONE
	_prev_btn.pressed.connect(func() -> void: _step(-1))
	footer.add_child(_prev_btn)
	_next_btn.text = "Next >"
	_next_btn.focus_mode = Control.FOCUS_NONE
	_next_btn.pressed.connect(func() -> void: _step(1))
	footer.add_child(_next_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_close_btn.text = InputSetup.with_keys("Close ({cancel})")
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(func() -> void:
		var open := _open()
		if open != null:
			open.close()
	)
	footer.add_child(_close_btn)
	_box.add_child(footer)


func bind(p_world: World, p_player: Player) -> void:
	player = p_player
	world = p_world
	world.letters.changed.connect(func() -> void: _dirty = true)


## The reader's open mailbox, null when it is closed.
func _open() -> MailboxScreen:
	return player.screen as MailboxScreen if player != null else null


func _process(_delta: float) -> void:
	var open := _open()
	var want := open != null
	if want != visible:
		visible = want
		_dirty = true
	if not visible or world == null:
		return
	var delivered := world.letters.delivered
	if delivered.is_empty():
		_show_empty()
		return
	var idx := clampi(open.index, 0, delivered.size() - 1)
	var id: String = delivered[idx]
	if id != _current_id or _dirty:
		_current_id = id
		_dirty = false
		_render(id, idx, delivered.size())
	var view := get_viewport_rect().size
	size = Vector2(WIDTH, 0.0)
	position = (view - size) * 0.5


func _show_empty() -> void:
	_stamp_label.text = "ORBITAL POST"
	_count_label.text = "0 / 0"
	_subject_label.text = "No mail yet"
	_body_label.text = "The mailbox is empty right now. Check back after the next sunrise—someone up in orbit is sure to write."
	_sender_label.text = ""
	_gift_label.visible = false
	_claim_btn.visible = false
	_prev_btn.disabled = true
	_next_btn.disabled = true


func _render(id: String, idx: int, total: int) -> void:
	var data := Letters.entry(id)
	_stamp_label.text = "ORBITAL POST · DAY %d" % int(data.get("day", 1))
	_count_label.text = "%d / %d" % [idx + 1, total]
	_subject_label.text = str(data.get("subject", "Postcard"))
	_body_label.text = str(data.get("text", ""))
	_sender_label.text = "— %s" % str(data.get("sender", "Orbit"))
	var gift: Dictionary = data.get("gift", {})
	if gift.is_empty():
		_gift_label.visible = false
		_claim_btn.visible = false
	else:
		_gift_label.visible = true
		var text := Letters.gift_text(gift)
		if world.letters.is_gift_claimed(id):
			_gift_label.text = "Parcel claimed: %s" % text
			_claim_btn.visible = false
		else:
			_gift_label.text = "Enclosed parcel: %s" % text
			_claim_btn.visible = true
	_prev_btn.disabled = total <= 1
	_next_btn.disabled = total <= 1


func _on_claim_pressed() -> void:
	if player != null and not _current_id.is_empty():
		MailboxScreen.claim_letter_gift(player, _current_id)


func _step(dir: int) -> void:
	var open := _open()
	if open != null:
		open.step(dir)
