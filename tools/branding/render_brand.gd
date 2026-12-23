extends SceneTree
## Renders the game's brand files from the SVG source: assets/branding/icon.png, icon.ico and boot_splash.png.
## The splash needs a display (not --headless), and an --import afterwards:
##   godot --path . --script res://tools/branding/render_brand.gd
##   ... -- icon=docs/art-direction/branding/b-visor.svg    use another concept

const OUT := "res://assets/branding/"
const SOURCES := "res://docs/art-direction/branding/"
const DEFAULT_ICON := SOURCES + "c-terrarium-world.svg"
const DEFAULT_SMALL := SOURCES + "c-terrarium-world-small.svg"
const SVG_PX := 256.0  # width and height of every source
const PNG_PX := 512  # twice the source, so the logo stays sharp on a 4K screen
const ICO_SIZES: Array[int] = [16, 20, 24, 32, 48, 64, 128, 256]
const SMALL_UP_TO := 24  # sizes that use the simplified drawing
const SPLASH_UI := Vector2i(1600, 900)  # the project's base viewport
const SPLASH_SCALE := 2
const ICO_HEADER_BYTES := 6
const ICO_ENTRY_BYTES := 16


func _initialize() -> void:
	var icon := DEFAULT_ICON
	var small := DEFAULT_SMALL
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("icon="):
			icon = arg.trim_prefix("icon=")
			small = icon  # the other concepts have no simplified drawing
	var png := _render(icon, PNG_PX)
	png.save_png(OUT + "icon.png")
	_save_ico(icon, small)
	await _save_splash(png)
	quit()


func _render(svg_path: String, px: int) -> Image:
	var image := Image.new()
	image.load_svg_from_string(FileAccess.get_file_as_string(svg_path), px / SVG_PX)
	return image


## An .ico is a header, one 16-byte entry per size, then the PNG of each size.
func _save_ico(icon: String, small: String) -> void:
	var file := FileAccess.open(OUT + "icon.ico", FileAccess.WRITE)
	file.store_16(0)
	file.store_16(1)  # type: icon
	file.store_16(ICO_SIZES.size())
	var blobs: Array[PackedByteArray] = []
	var offset := ICO_HEADER_BYTES + ICO_ENTRY_BYTES * ICO_SIZES.size()
	for px in ICO_SIZES:
		var blob := _render(small if px <= SMALL_UP_TO else icon, px).save_png_to_buffer()
		file.store_8(px % 256)  # width: one byte, where 0 means 256
		file.store_8(px % 256)  # height
		file.store_16(0)  # no palette
		file.store_16(1)  # colour planes
		file.store_16(32)  # bits per pixel
		file.store_32(blob.size())
		file.store_32(offset)
		offset += blob.size()
		blobs.append(blob)
	for blob in blobs:
		file.store_buffer(blob)


func _save_splash(mark: Image) -> void:
	var view := SubViewport.new()
	view.size = SPLASH_UI * SPLASH_SCALE
	view.size_2d_override = SPLASH_UI
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var background := ColorRect.new()
	background.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.add_child(background)
	var logo := GameLogo.new()
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fresh := mark.duplicate() as Image  # the imported icon.png is still the previous one
	fresh.generate_mipmaps()
	(logo.get_child(0) as TextureRect).texture = ImageTexture.create_from_image(fresh)
	view.add_child(logo)
	for i in 3:  # layout, then a drawn frame
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_png(OUT + "boot_splash.png")
