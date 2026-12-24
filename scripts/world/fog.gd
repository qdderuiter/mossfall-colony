class_name Fog
extends RefCounted
## Fog-of-war reveal mask (#295): 1 bit per cell over WorldGen.BASE_GRID x WorldGen.BASE_GRID.
## Reveals a 24-cell radius around players, buildings and settlers. Saves as compact
## bit-run RLE encoded in base64 (well under 10 KB for realistic exploration masks).

const SIZE := WorldGen.BASE_GRID
const TOTAL_CELLS := SIZE * SIZE
const REVEAL_RADIUS := 24
const SAVE_VERSION := 1
const MAX_SAVE_BYTES := 10240

var _bits := PackedByteArray()
var _revealed := 0


func _init() -> void:
	clear()


func clear() -> void:
	_bits.resize((TOTAL_CELLS + 7) >> 3)
	_bits.fill(0)
	_revealed = 0


func is_revealed(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= SIZE or cell.y >= SIZE:
		return false
	var idx := cell.y * SIZE + cell.x
	return (_bits[idx >> 3] & (1 << (idx & 7))) != 0


func revealed_count() -> int:
	return _revealed


## Reveals every cell within Euclidean `radius` of `center`. Returns newly revealed cell count.
func reveal_circle(center: Vector2i, radius: int = REVEAL_RADIUS) -> int:
	if radius < 0:
		return 0
	var r2 := radius * radius
	var y0 := maxi(0, center.y - radius)
	var y1 := mini(SIZE - 1, center.y + radius)
	var x0 := maxi(0, center.x - radius)
	var x1 := mini(SIZE - 1, center.x + radius)
	var added := 0
	for y in range(y0, y1 + 1):
		var dy := y - center.y
		var dy2 := dy * dy
		var row_base := y * SIZE
		for x in range(x0, x1 + 1):
			var dx := x - center.x
			if dx * dx + dy2 > r2:
				continue
			var idx := row_base + x
			var byte_i := idx >> 3
			var mask := 1 << (idx & 7)
			if (_bits[byte_i] & mask) == 0:
				_bits[byte_i] |= mask
				added += 1
	_revealed += added
	return added


## Reveals around every player, placed building and settler in `world`.
func reveal_world(world: World, players: Array = [], radius: int = REVEAL_RADIUS) -> int:
	if world == null:
		return 0
	var added := 0
	for p in players:
		if p is Node2D and is_instance_valid(p):
			added += reveal_circle(world.cell_of((p as Node2D).global_position), radius)
	for b: Building in world.buildings.values():
		if b != null:
			added += reveal_circle(b.cell, radius)
	if world.colony != null:
		for s: Settler in world.colony.settlers:
			if s != null and is_instance_valid(s):
				added += reveal_circle(world.cell_of(s.global_position), radius)
	return added


## Compact RLE save dictionary (JSON-safe): {"v": 1, "start": 0|1, "runs": base64 varint stream}.
func to_save() -> Dictionary:
	var start_bit := 1 if (_bits[0] & 1) != 0 else 0
	var cur := start_bit
	var run := 0
	var out := PackedByteArray()
	for idx in TOTAL_CELLS:
		var bit := 1 if (_bits[idx >> 3] & (1 << (idx & 7))) != 0 else 0
		if bit == cur:
			run += 1
		else:
			_write_varint(out, run)
			cur = bit
			run = 1
	if run > 0:
		_write_varint(out, run)
	return {
		"v": SAVE_VERSION,
		"start": start_bit,
		"runs": Marshalls.raw_to_base64(out),
	}


## Restores reveal mask from `to_save()`. Empty or legacy dicts clear cleanly.
func from_save(d: Dictionary) -> void:
	clear()
	if d.is_empty() or int(d.get("v", 0)) != SAVE_VERSION or not d.has("runs"):
		return
	var raw: PackedByteArray = Marshalls.base64_to_raw(String(d.get("runs", "")))
	var cur := 1 if int(d.get("start", 0)) != 0 else 0
	var pos := 0
	var idx := 0
	while pos < raw.size() and idx < TOTAL_CELLS:
		var val := 0
		var shift := 0
		while pos < raw.size():
			var b: int = raw[pos]
			pos += 1
			val |= (b & 0x7F) << shift
			if (b & 0x80) == 0:
				break
			shift += 7
		var end_idx := mini(TOTAL_CELLS, idx + val)
		if cur == 1:
			for i in range(idx, end_idx):
				_bits[i >> 3] |= 1 << (i & 7)
			_revealed += end_idx - idx
		idx = end_idx
		cur = 1 - cur


static func _write_varint(buf: PackedByteArray, value: int) -> void:
	var v := value
	while v >= 0x80:
		buf.append((v & 0x7F) | 0x80)
		v >>= 7
	buf.append(v)
