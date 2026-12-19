class_name TagLayout
extends RefCounted
## Places world name tags on screen without overlapping each other or keeping clear of fixed
## obstacles (a player's head). Pure geometry, so it is unit tested.

const GAP := 3.0  # px kept between stacked tags
const STEP := 4.0  # px a tag is nudged per try
const MAX_TRIES := 60  # at most this many nudges (about 240 px) before a tag stays where it is


## Returns each wanted rect moved so it overlaps no earlier rect and no obstacle, in the order
## given (earlier tags have priority and stay put). Tags move up first, then clamp into `bounds`.
static func resolve(wanted: Array[Rect2], obstacles: Array[Rect2], bounds: Rect2) -> Array[Rect2]:
	var placed: Array[Rect2] = []
	for want in wanted:
		var r := _clamp(want, bounds)
		var tries := 0
		while tries < MAX_TRIES and blocked(r, placed, obstacles):
			r.position.y -= STEP
			tries += 1
		if r.position.y < bounds.position.y:  # ran off the top: go below the original spot instead
			r = _clamp(want, bounds)
			tries = 0
			while tries < MAX_TRIES and blocked(r, placed, obstacles):
				r.position.y += STEP
				tries += 1
		placed.append(_clamp(r, bounds))
	return placed


## True if `r` (with the gap) overlaps a placed rect or an obstacle.
static func blocked(r: Rect2, placed: Array[Rect2], obstacles: Array[Rect2]) -> bool:
	var grown := r.grow(GAP * 0.5)
	for o in placed:
		if grown.intersects(o.grow(GAP * 0.5)):
			return true
	for o in obstacles:
		if r.intersects(o):
			return true
	return false


static func _clamp(r: Rect2, bounds: Rect2) -> Rect2:
	var out := r
	out.position.x = clampf(r.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - r.size.x))
	out.position.y = clampf(r.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - r.size.y))
	return out


## The `cap` most important of the wanted always-on name tags: lower `rank` first (buildings 0, deposits 1,
## trees 2, items 3), then nearer `dist`. Each candidate is a Dictionary with at least `rank` and `dist`.
static func pick(candidates: Array[Dictionary], cap: int) -> Array[Dictionary]:
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank != b.rank:
			return a.rank < b.rank
		return a.dist < b.dist)
	var out: Array[Dictionary] = []
	for c in sorted:
		if out.size() >= cap:
			break
		out.append(c)
	return out


## Moves `tag` above any intersecting lamp rect so labels never cover status lamps.
static func clear_lamps(tag: Rect2, lamps: Array[Rect2]) -> Rect2:
	var out := tag
	for lamp in lamps:
		if out.grow(GAP * 0.5).intersects(lamp.grow(GAP * 0.5)):
			out.position.y = minf(out.position.y, lamp.position.y - GAP - out.size.y)
	return out
