class_name Space
## The one place where the 2D game logic (cells and px positions, `World.TILE` = 64 px per cell)
## meets the 3D view (metres). Map +x is +X, map +y (down) is +Z, up is +Y. No other file
## converts between the two.

const CELL_M := 1.47  # metres per grid cell (a 64 px cell at 43.6 px per metre)
const PX_TO_M := CELL_M / 64.0  # metres per logic pixel; 64 is World.TILE
const PIXELS_PER_M := 64.0 / CELL_M


## 2D logic position (px) and a height above the ground (m) to a 3D position.
static func to_3d(px: Vector2, h := 0.0) -> Vector3:
	return Vector3(px.x * PX_TO_M, h, px.y * PX_TO_M)


## 3D position back to a 2D logic position (px); the height is dropped.
static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) / PX_TO_M


## Centre of a grid cell in metres (x, z).
static func cell_to_3d(cell: Vector2i, h := 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL_M, h, (cell.y + 0.5) * CELL_M)
