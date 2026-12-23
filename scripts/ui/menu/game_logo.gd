class_name GameLogo
extends VBoxContainer
## The game's mark over its name. The loading screen shows it, and tools/branding/render_brand.gd renders the
## boot splash from it, so both always match.

const MARK: Texture2D = preload("res://assets/branding/icon.png")
const MARK_PX := 200.0
const MARK_GAP := 14
const NAME_FONT := 46
const SUBNAME_FONT := 22


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	var mark := TextureRect.new()
	mark.texture = MARK
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.custom_minimum_size = Vector2.ONE * MARK_PX
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(mark)
	var gap := Control.new()
	gap.custom_minimum_size.y = MARK_GAP
	add_child(gap)
	add_child(_line("PLANET COLONY", NAME_FONT, MenuTheme.TEXT, 8, 0.6))
	add_child(_line("S U R V I V O R", SUBNAME_FONT, MenuTheme.SUN, 8, 0.3))


func _line(text: String, font_size: int, color: Color, spacing: int, bold: float) -> Label:
	var label := MenuTheme.label(text, font_size, color, spacing, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
