class_name MeadowDetail
## The seamless detail texture of the plains ground (#498), laid over the meadow colour by terrain3d.gdshader:
## R = blade strokes (0.5 is neutral, above it a lit tip, below it a shaded root), G = soil and pebble speckle
## coverage, B = speckle tone (0 warm earth, 1 muted stone). Its mipmaps average to the neutral values, so the
## detail fades out with distance instead of shimmering.

const SIZE := 512  # texels per side
const TILE_CELLS := 4.0  # cells one tile spans: 1.15 cm per texel, one texel per screen pixel at zoom 2
const TEXELS_PER_M := SIZE / (TILE_CELLS * Space.CELL_M)
const STROKES := 1500  # blade strokes per tile, about 43 per square metre
const STROKE_LENGTH_M := Vector2(0.12, 0.45)
const STROKE_HALF_WIDTH_M := Vector2(0.018, 0.008)  # at the root and at the tip
const STROKE_LEAN := 0.7  # radians either side of straight up the screen
const SPECKLES := 110  # per tile, about 3 per square metre
const SPECKLE_DIAMETER_M := Vector2(0.05, 0.14)
const NEUTRAL := 128  # byte value of "no change"
const SEED := 4981

static var _texture: ImageTexture


static func texture() -> ImageTexture:
	if _texture == null:
		var image := _image()
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture


static func _image() -> Image:
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	for i in SIZE * SIZE:
		data[i * 3] = NEUTRAL
		data[i * 3 + 2] = NEUTRAL  # mid tone behind the speckles, so mipmaps do not shift their colour
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for i in STROKES:
		_stroke(data, rng)
	for i in SPECKLES:
		_speckle(data, rng)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)


## One tapering blade from a shaded root to a lit tip, wrapping round the tile edges.
static func _stroke(data: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var root := Vector2(rng.randf(), rng.randf()) * SIZE
	var along := Vector2.UP.rotated(rng.randf_range(-STROKE_LEAN, STROKE_LEAN))
	var across := along.orthogonal()
	var length := rng.randf_range(STROKE_LENGTH_M.x, STROKE_LENGTH_M.y) * TEXELS_PER_M
	for step in ceili(length):
		var t := step / length
		var half := lerpf(STROKE_HALF_WIDTH_M.x, STROKE_HALF_WIDTH_M.y, t) * TEXELS_PER_M
		var value := int(lerpf(0.0, 255.0, t))
		for side in range(-floori(half), floori(half) + 1):
			var at := root + along * step + across * side
			data[_index(int(at.x), int(at.y))] = value


## A round grain of earth or stone with a soft rim.
static func _speckle(data: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var centre := Vector2(rng.randf(), rng.randf()) * SIZE
	var radius := rng.randf_range(SPECKLE_DIAMETER_M.x, SPECKLE_DIAMETER_M.y) * 0.5 * TEXELS_PER_M
	var tone := 255 if rng.randf() < 0.5 else 0
	var reach := ceili(radius)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var cover := clampf(radius - Vector2(dx, dy).length() + 0.5, 0.0, 1.0)
			if cover <= 0.0:
				continue
			var i := _index(int(centre.x) + dx, int(centre.y) + dy)
			data[i + 1] = maxi(data[i + 1], int(cover * 255.0))
			data[i + 2] = tone


## Byte offset of the texel at (x, y), wrapped so the tile is seamless.
static func _index(x: int, y: int) -> int:
	return (posmod(y, SIZE) * SIZE + posmod(x, SIZE)) * 3
