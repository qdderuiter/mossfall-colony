class_name Minimap
extends Control
## Builds a 256x256 terrain ImageTexture from WorldGen off the main thread (#370),
## ready for the corner minimap (#371) and full world map (#372).

signal map_ready(tex: ImageTexture)

const REGION_COLORS := {
	WorldGen.Region.OCEAN: Color8(26, 68, 108),
	WorldGen.Region.LAKE: Color8(56, 134, 178),
	WorldGen.Region.SHORE: Color8(216, 198, 148),
	WorldGen.Region.RED_PLAINS: Color8(96, 152, 78),
	WorldGen.Region.JUNGLE: Color8(48, 108, 66),
	WorldGen.Region.HIGHLANDS: Color8(148, 128, 98),
}
const FALLBACK_COLOR := Color8(80, 80, 80)

var texture: ImageTexture = null
var build_ms: float = 0.0
var is_building: bool = false

var _thread: Thread = null
var _start_usec: int = 0


func _exit_tree() -> void:
	_join_thread()


func _process(_delta: float) -> void:
	if is_building:
		poll()


## Starts building the map texture from `gen` on a worker thread.
func start_build(gen: WorldGen) -> void:
	_join_thread()
	texture = null
	build_ms = 0.0
	if gen == null or gen.regions.is_empty():
		is_building = false
		return
	var regions_copy: PackedByteArray = gen.regions.duplicate()
	var map_size: int = WorldGen.SIZE
	_start_usec = Time.get_ticks_usec()
	is_building = true
	_thread = Thread.new()
	_thread.start(Callable(Minimap, "build_image").bind(regions_copy, map_size))


## Checks whether the worker thread has finished and finalizes `texture`.
func poll() -> bool:
	if not is_building or _thread == null:
		return texture != null
	if _thread.is_alive():
		return false
	var img: Image = _thread.wait_to_finish() as Image
	_thread = null
	is_building = false
	if img != null and not img.is_empty():
		texture = ImageTexture.create_from_image(img)
	build_ms = float(Time.get_ticks_usec() - _start_usec) / 1000.0
	if texture != null:
		map_ready.emit(texture)
	return texture != null


func is_ready() -> bool:
	return texture != null


func _join_thread() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	is_building = false


## Pure static builder (thread-safe): converts a row-major Region byte array into an RGB8 Image.
static func build_image(regions: PackedByteArray, map_size: int = WorldGen.SIZE) -> Image:
	var expected: int = map_size * map_size
	if map_size <= 0 or regions.size() < expected:
		return Image.new()
	var data := PackedByteArray()
	data.resize(expected * 3)
	var fallback_r: int = FALLBACK_COLOR.r8
	var fallback_g: int = FALLBACK_COLOR.g8
	var fallback_b: int = FALLBACK_COLOR.b8
	var lut_r := PackedByteArray()
	var lut_g := PackedByteArray()
	var lut_b := PackedByteArray()
	lut_r.resize(6)
	lut_g.resize(6)
	lut_b.resize(6)
	for i in 6:
		var c: Color = REGION_COLORS.get(i, FALLBACK_COLOR)
		lut_r[i] = c.r8
		lut_g[i] = c.g8
		lut_b[i] = c.b8
	for idx in expected:
		var reg: int = regions[idx]
		var out_i: int = idx * 3
		if reg >= 0 and reg < 6:
			data[out_i] = lut_r[reg]
			data[out_i + 1] = lut_g[reg]
			data[out_i + 2] = lut_b[reg]
		else:
			data[out_i] = fallback_r
			data[out_i + 1] = fallback_g
			data[out_i + 2] = fallback_b
	return Image.create_from_data(map_size, map_size, false, Image.FORMAT_RGB8, data)
