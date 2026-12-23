class_name PickSwing
extends RefCounted
## Times the "mine" clip to the mining progress, so the pick bites on the tick the resource is granted, however
## long a hit takes. A slow hit stretches the wind-up; the strike itself keeps its speed.

const CLIP_SECONDS := 0.8  # length of the "mine" clip
const STRIKE := 0.52  # phase where the pick leaves the top of the wind-up (STRIKE in colonist_motion.py)
const IMPACT := Player.SWING_IMPACT
const LANDING_STEPS := 1.5  # a swing that stops this few ticks before the impact has landed, not been let go

var phase := 0.0  # where the "mine" clip should be, 0..1
var _from := 0.0  # phase this hit started at; below 0 while the pick still recovers from the last hit
var _progress := 0.0
var _step := 0.0  # phase covered by the last progress, to tell a landed hit from a released key
var _mining := false


## True while the clip should play: during a hit, and until the pick is back up after the last one.
func is_active() -> bool:
	return _mining or phase > 0.0


## Moves the swing to `progress` (0..1) of a hit that takes `hit_seconds` of real time.
func follow(progress: float, hit_seconds: float) -> void:
	if _mining and progress < _progress:
		_from = IMPACT - 1.0
	elif not _mining:
		_from = phase - 1.0 if phase >= IMPACT else phase
	var strike_start := maxf(_from, STRIKE)
	# Share of the hit spent striking. A hit shorter than the clip speeds up both parts alike.
	var share := minf((IMPACT - STRIKE) * CLIP_SECONDS / hit_seconds, (IMPACT - strike_start) / (IMPACT - _from))
	var wind_up := 1.0 - share
	var at := lerpf(_from, strike_start, progress / wind_up) if progress < wind_up \
		else lerpf(strike_start, IMPACT, (progress - wind_up) / share)
	var next := fposmod(at, 1.0)
	if progress != _progress:  # several frames can fall in one physics tick
		_step = fposmod(next - phase, 1.0)
	phase = next
	_progress = progress
	_mining = true


## The progress `share` of a hit later, for a co-op client: the host only streams that the pick swings.
func predict(share: float) -> float:
	return fposmod(_progress + share, 1.0) if _mining else share


## No hit under way: a strike that has begun plays on through its recovery, a wind-up is dropped.
func release(delta: float) -> void:
	if _mining and phase <= IMPACT and phase + _step * LANDING_STEPS >= IMPACT:
		phase = IMPACT  # progress went back to 0 because the hit landed
	elif phase >= STRIKE:
		phase += delta / CLIP_SECONDS
	else:
		phase = 0.0
	if phase >= 1.0:
		phase = 0.0
	_mining = false


func stop() -> void:
	phase = 0.0
	_mining = false
