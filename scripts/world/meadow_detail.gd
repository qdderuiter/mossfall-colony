class_name MeadowDetail
## The seamless detail texture of the plains ground (#498), laid over the meadow colour by terrain3d.gdshader:
## R = brightness (0.5 neutral): fine grain, painted blade tufts and the light and shade of pebbles,
## G = pebble coverage, B = pebble tone (0 warm earth, 0.5 pale tan, 1 slate),
## A = soft fbm patches, read at larger scales for the light and dark dapples of the turf.
## Its mipmaps average towards the neutral values, so the detail fades out with distance instead of shimmering.

const SIZE := 512  # texels per side
const TILE_CELLS := 4.0  # cells one tile spans: 1.15 cm per texel, 0.6 screen pixels at zoom 1.25
const TEXELS_PER_M := SIZE / (TILE_CELLS * Space.CELL_M)
const GRAIN_PERIOD := 5.0  # texels between grain features: about 6 cm, three screen pixels at zoom 1.25
const GRAIN_STRENGTH := 0.5  # share of the noise's full brightness swing that reaches R
const DAPPLE_PERIODS := 8.0  # largest fbm features of A across one tile
const DAPPLE_OCTAVES := 3
const TUFTS := 600  # painted blade tufts per tile, about 17 per square metre
const TUFT_BLADES := 3
const TUFT_SPREAD := 0.75  # radians between an outer blade and the middle one
const TUFT_LEAN := 0.35  # radians a whole tuft leans either side of straight up the screen
const BLADE_LENGTH_M := Vector2(0.11, 0.26)
const BLADE_HALF_WIDTH_M := Vector2(0.026, 0.01)  # at the root and at the tip
const BLADE_VALUE := Vector2(40.0, 250.0)  # R at the root and at the tip
const PEBBLES := 60  # per tile, about 1.7 per square metre
const PEBBLE_DIAMETER_M := Vector2(0.09, 0.19)
const GRIT := 240  # small chips per tile, about 7 per square metre
const GRIT_DIAMETER_M := Vector2(0.035, 0.065)
const PEBBLE_FLATTEN := 0.75  # depth on the ground relative to width
const PEBBLE_RELIEF := 100.0  # R above and below neutral on the lit and the shaded side
const LIGHT_DIR := Vector2(-0.5, -0.85)  # from the top-left of the screen
const SHADOW_OFFSET := Vector2(0.4, 0.55)  # cast down-right, in pebble radii
const SHADOW_VALUE := 45.0  # R in a pebble's shadow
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
	var grain := _noise(SEED + 1, 1.0 / GRAIN_PERIOD, 1)
	var dapple := _noise(SEED + 2, DAPPLE_PERIODS / SIZE, DAPPLE_OCTAVES)
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		data[i * 4] = NEUTRAL + int((grain[i] - NEUTRAL) * GRAIN_STRENGTH)
		data[i * 4 + 2] = NEUTRAL  # mid tone behind the pebbles, so mipmaps do not shift their colour
		data[i * 4 + 3] = dapple[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for i in TUFTS:
		_tuft(data, rng)
	for i in GRIT:
		_pebble(data, rng, GRIT_DIAMETER_M)
	for i in PEBBLES:
		_pebble(data, rng, PEBBLE_DIAMETER_M)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)


## Seamless noise, one byte per texel, stretched to the full 0..255 range.
static func _noise(noise_seed: int, frequency: float, octaves: int) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(SIZE, SIZE)
	image.convert(Image.FORMAT_L8)
	return image.get_data()


## A fan of tapering blades from one shaded root to lit tips, wrapping round the tile edges.
static func _tuft(data: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var root := Vector2(rng.randf(), rng.randf()) * SIZE
	var lean := rng.randf_range(-TUFT_LEAN, TUFT_LEAN)
	for blade in TUFT_BLADES:
		var turn := lean + (blade - (TUFT_BLADES - 1) * 0.5) * TUFT_SPREAD
		var along := Vector2.UP.rotated(turn)
		var across := along.orthogonal()
		var length := rng.randf_range(BLADE_LENGTH_M.x, BLADE_LENGTH_M.y) * TEXELS_PER_M
		for step in ceili(length):
			var t := step / length
			var half := lerpf(BLADE_HALF_WIDTH_M.x, BLADE_HALF_WIDTH_M.y, t) * TEXELS_PER_M
			var value := int(lerpf(BLADE_VALUE.x, BLADE_VALUE.y, t))
			for side in range(-floori(half), floori(half) + 1):
				var at := root + along * step + across * side
				data[_index(int(at.x), int(at.y))] = value


## A flat stone with a lit top-left, a shaded underside and a small shadow on the ground.
static func _pebble(data: PackedByteArray, rng: RandomNumberGenerator, diameter_m: Vector2) -> void:
	var centre := Vector2(rng.randf(), rng.randf()) * SIZE
	var radius := rng.randf_range(diameter_m.x, diameter_m.y) * 0.5 * TEXELS_PER_M
	var tone: int = [0, NEUTRAL, NEUTRAL, 255][rng.randi_range(0, 3)]  # pale tan twice as common
	var size := Vector2(radius, radius * PEBBLE_FLATTEN)
	var reach := ceili(radius * 2.0)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var q := Vector2(dx, dy) / size
			var cover := clampf((1.0 - q.length()) * size.y + 0.5, 0.0, 1.0)
			var i := _index(int(centre.x) + dx, int(centre.y) + dy)
			if cover > 0.0:
				var lit := clampf(q.dot(LIGHT_DIR) * 1.5, -1.0, 1.0)
				data[i] = int(lerpf(data[i], NEUTRAL + lit * PEBBLE_RELIEF, cover))
				data[i + 1] = maxi(data[i + 1], int(cover * 255.0))
				data[i + 2] = tone
			elif data[i + 1] == 0:  # the shadow never darkens a neighbouring stone
				var shade := clampf((1.0 - (q - SHADOW_OFFSET).length()) * size.y + 0.5, 0.0, 1.0)
				data[i] = int(lerpf(data[i], SHADOW_VALUE, shade))


## Byte offset of the texel at (x, y), wrapped so the tile is seamless.
static func _index(x: int, y: int) -> int:
	return (posmod(y, SIZE) * SIZE + posmod(x, SIZE)) * 4
