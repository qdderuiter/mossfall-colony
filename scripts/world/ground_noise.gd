class_name GroundNoise
## The random values behind the smooth noise of the ground, baked into a texture (#525): noise_baked() in
## terrain3d.gdshader reads its four corner values in one filtered lookup instead of computing four hashes.
## The values are those of hash() in that shader, so the ground looks the same. Keep the two in sync.
##
## A value that rounds past 1 wraps to 0, which would move a puddle or a patch of grass. So the bake rounds as the GPU
## does: every step to 32 bits, with the second product of dot() fused into its sum. Read back on a Radeon RX 6650 XT,
## all 4 million values match; other GPUs round a few of them differently, in hash() too.

const SIZE := 2048  # lattice points per side; the texture repeats beyond them
## The lowest lattice point of the window. fbm_baked() turns every octave 37 degrees, so its points run far into
## negative x. This window holds all of them on the usual grid (WorldGen.BASE_GRID); on the Large map the finest
## octaves run past it and repeat, hundreds of cells apart.
const FIRST := Vector2i(-1408, -256)
const HASH_SCALE := Vector2(0.1031, 0.1030)
const HASH_SHIFT := Vector2(33.33, 33.33)

static var _texture: ImageTexture


static func texture() -> ImageTexture:
	if _texture == null:
		_texture = ImageTexture.create_from_image(_image())
	return _texture


static func _image() -> Image:
	var starts := PackedVector2Array()  # hash()'s first line, fract(p * scale), for the i-th column (x) and row (y)
	starts.resize(SIZE)
	for i in SIZE:
		var point := Vector2(posmod(i - FIRST.x, SIZE) + FIRST.x, posmod(i - FIRST.y, SIZE) + FIRST.y)
		var scaled := point * HASH_SCALE
		starts[i] = scaled - scaled.floor()
	var lines: Array[PackedByteArray] = []
	lines.resize(SIZE)
	# on all threads: one alone takes most of a second for 4 million values
	var bake := func(y: int) -> void: lines[y] = _line(starts, starts[y].y)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(bake, SIZE, -1, true))
	var data := PackedByteArray()
	for line in lines:
		data.append_array(line)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, data)


## The rest of hash() for one row of lattice points, as bytes. A float here has 64 bits, a Vector2 holds 32: each
## Vector2 is one rounding step of the GPU.
static func _line(starts: PackedVector2Array, y: float) -> PackedByteArray:
	var line := PackedByteArray()
	line.resize(SIZE)
	for i in SIZE:
		var p := Vector2(starts[i].x, y)
		var shifted := p + HASH_SHIFT
		var product := Vector2(p.x * shifted.y, 0.0)
		var dot := product.x + p.y * shifted.x
		p += Vector2(dot, dot)
		var sum := Vector2(p.x + p.y, 0.0)
		var value := Vector2(sum.x * p.x, 0.0)
		line[i] = roundi((value.x - floorf(value.x)) * 255.0)
	return line
