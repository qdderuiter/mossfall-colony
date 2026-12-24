# Intro cinematic cue sheet

The intro lasts 20 seconds. The owner cut it down from the 55 seconds of
[#123](https://github.com/qdderuiter/planet-colony-survivor/issues/123) on 2026-12-23, because most players skip it.
Times are absolute seconds on `Timeline`, measured from the first black frame.

## Shots and camera

| Marker | In–out | Camera and action |
| --- | --- | --- |
| `shot_01` | 0.0–5.0 | Approach. Fade up behind the pod. Its path bends toward the growing planet, a correction fails and the warning light comes on. |
| `shot_02` | 5.0–9.0 | Reentry. Side on and slightly from below. The shield glows from orange to nearly white in a sheath of plasma. |
| `shot_03` | 9.0–12.5 | Descent. From above and behind, down through the clouds and over the sea, highlands, jungle and red plains to the meadow. The tilted pod fires its retros. |
| `shot_04` | 12.5–16.5 | Impact. Long lens at grass level. The pod brushes a palm, touches down, bounces, ploughs a furrow and rolls once. |
| `shot_05` | 16.5–20.0 | Aftermath, in the running game. The view widens once to the exact `CameraRig` picture while the hatch opens and the colonist pops out. The dust, smoke and letterbox are gone by the end. |

Keep the cuts easy to follow: the pod always travels from left to right or away from the camera, and stays at a
similar size from shot to shot. Do not jump in for a close-up and out again.

| Event marker | Time | What happens |
| --- | --- | --- |
| `impact` | 13.5 | First contact with the ground. |
| `hatch_open` | 17.2 | The hatch pops. The colonist follows at 18.2 and stands at 19.4. |
| `handoff` | 20.0 | The HUD and control return at the matched frame. |

## Scene

[`intro_cinematic.tscn`](../../scenes/intro/intro_cinematic.tscn) holds every shot. Load a new
run (`main.tscn`), call `play(run)` on the root of the intro and wait for `finished` or `skipped`. By then the run has its
camera, HUD and keys back, and the intro can be freed. `skip()` goes straight there.

- The `intro` animation on `Timeline` carries the shot markers, the sound keys and every moving value. The root rebuilds
  the picture from those values after each step, so seeking to a time shows exactly that frame.
- Each shot is a node under `Shots`, named after its marker (`shot_03_descent`). It has a `Camera`, a `Flight` path for
  the pod, and fields for the camera's place and aim, the pod's turn and the wind.
- A shot without a `Set` child plays in the space backdrop. A `Set` (`CinematicSet`) replaces it, and the shot's camera
  then carries its own environment.
- `DescentSet` draws the land. The map is in [`landscape.gdshaderinc`](../../scripts/cinematic/landscape.gdshaderinc).
- `ImpactSet` is the meadow. It follows `action`, which runs at 70% from 15.5 on, so the crash ends in slow motion.
  A `Burst` throws up soil, leaves, sparks or dust.
- `Pod/Fire:heat` drives the plasma, the hot shield and the light on the hull.
- `AftermathSet` hides and freezes the run until `shot_05`, then films its real pod and colonist. `AftermathShot` copies
  the `CameraRig`, so the last frame matches at any zoom. The climb-out is a placeholder: the idle model on an arc.
- To add a shot, extend the animation, add its marker, and add a node under `Shots` in time order.
- Letterbox, fade and the impact flash are `shader_parameter/letterbox`, `fade` and `flash` on `Film/Picture`.
- Stills and frame times: `res://tests/intro_screenshot.tscn`, with its arguments in the script header.

Caps: shake never passes 1 (0.55° of camera turn), one `Burst` throws at most 120 bits, plasma never passes
`ENERGY_CAP`, and the picture flashes once, for 0.3 s at 16.2.

## Measured cost

Measured for #315 on 2026-12-23 at 1600×900, Forward+ on an RX 6650 XT, vsync off. Every frame stays under 33 ms
with a warm driver cache. The slowest was the switch to the running game at 16.5 s (30–31 ms; gameplay averages
3.8 ms). Scene, models, audio and code are about 2 MB. Stills and the hand-off are in
[docs/evidence/315](../evidence/315/strip.jpg).

Since 2026-12-24 the run's models take the detail tier of the last shot behind the loading screen, so the switch
no longer costs a long frame. Measured at 5120×2160 fullscreen on the same card: the last shot averages 6.3 ms with
a worst frame of 8–9 ms, and the slowest frames of the intro are the clouds of shot 3 (32–38 ms).

## Sound

The four clips in `res://assets/audio/` were made for the 55-second cut, so each shot starts its own part of
`intro_flight.ogg` and the parts cross-fade. Duck the menu player at `shot_01` and preserve the player's bus settings.

| Start | Player | Clip and position | Bus | Sync points on the Timeline |
| --- | --- | --- | --- | --- |
| 0.0 | `Score` | [intro_score.ogg](../../assets/audio/intro_score.ogg) from 9.0 | Music | The swell crests at 10.0, as the clouds open. |
| 0.0 | `Approach` | [intro_flight.ogg](../../assets/audio/intro_flight.ogg) from 12.8 | SFX | Beacon ping at 0.2, then every 2 s. Thruster hiss at 0.2 and 1.8. Sputter from 3.6. Warning chirp at 4.8. |
| 4.7 | `Reentry` | the same from 29.5 | SFX | Hull creaks at 4.8. Boom at 8.4 cuts off the beacon. |
| 8.7 | `Descent` | the same from 38.2 | SFX | Ring whine at 9.1. Retro burst at 10.1. Leaves and twigs at 12.9. |
| 13.5 | `Impact` | [intro_impact.ogg](../../assets/audio/intro_impact.ogg) | SFX | Thud at 13.5, bounce at 14.15, last clunk at 16.0. Rings out until 18.3. |
| 17.2 | `Hatch` | [intro_hatch.ogg](../../assets/audio/intro_hatch.ogg) | SFX | Latch pop at 17.2, soft exhale at 18.7. Ends at 20.0. |

The [pod animation](../../tools/blender/pod_models.py) calls the one-second lamp clip `blink`. The intro blinks the lamps
from the clock instead, so they stay on the sounds.

## Return to the meadow

`shot_05` lets the run's own [Ambience](../../scripts/audio/ambience.gd) and [Music](../../scripts/audio/music.gd) swell
from silence at 16.5, in their usual 3 s crossfade, while `Score` fades out. No separate bird or insect clips are needed.

On skip, the intro players fade out and the run's own sound swells the same way, without the missed cues.
