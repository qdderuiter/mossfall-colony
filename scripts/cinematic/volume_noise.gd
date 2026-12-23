class_name VolumeNoise
## The seamless 3D noise the clouds and the plasma are cut from. Built once, when the first set asks for it.

const SIZE := 64  # Texels per side.
const FEATURES := 4.0  # Broadest blobs across one side.
const OCTAVES := 4
const SEED := 312

static var _texture: ImageTexture3D


static func texture() -> ImageTexture3D:
	if _texture == null:
		var noise := FastNoiseLite.new()
		noise.seed = SEED
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = FEATURES / SIZE
		noise.fractal_octaves = OCTAVES
		var slices := noise.get_seamless_image_3d(SIZE, SIZE, SIZE)
		_texture = ImageTexture3D.new()
		_texture.create(Image.FORMAT_L8, SIZE, SIZE, SIZE, false, slices)
	return _texture
