class_name Space
## The one place where the 2D game logic (cells and px positions, `World.TILE` = 64 px per cell)
## meets the 3D view (metres). Map +x is +X, map +y (down) is +Z, up is +Y. No other file
## converts between the two.

const CELL_M := 1.47  # metres per grid cell (a 64 px cell at 43.6 px per metre)
const PX_TO_M := CELL_M / 64.0  # metres per logic pixel; 64 is World.TILE
const PITCH := CameraRig.PITCH_DEG * PI / 180.0  # radians; camera tilt below the horizon: tall things foreshorten by cos, depth by sin


## 2D logic position (px) and a height above the ground (m) to a 3D position.
static func to_3d(px: Vector2, h := 0.0) -> Vector3:
	return Vector3(px.x * PX_TO_M, h, px.y * PX_TO_M)


## 3D position back to a 2D logic position (px); the height is dropped.
static func to_2d(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) / PX_TO_M


## Pixels per metre of ground on screen: the viewport height over the orthographic view height (equals zoom * 64 / 1.47 at 900 px).
static func px_per_metre(camera: Camera3D) -> float:
	return camera.get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.001)


## Projected on-screen height (px) of a model whose unscaled bounding box is `size` (m), placed with `basis`
## (rotation and scale). Height foreshortens by cos(pitch); the footprint extent along the view axis adds sin(pitch).
static func screen_px(size: Vector3, basis: Basis, px_per_m: float, forward: Vector3) -> float:
	var height := size.y * basis.y.length()
	var depth := absf(basis.x.dot(forward)) * size.x + absf(basis.z.dot(forward)) * size.z
	return (height * cos(PITCH) + depth * sin(PITCH)) * px_per_m
