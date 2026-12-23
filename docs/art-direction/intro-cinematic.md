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
| `shot_05` | 16.5–20.0 | Aftermath, still to build ([#313](https://github.com/qdderuiter/planet-colony-survivor/issues/313)). Settle on the crash pod while the colonist climbs out. Match the live orthographic `CameraRig` angle, size and position at `gen.spawn_cell` in day-start light. |

Keep the cuts easy to follow: the pod always travels from left to right or away from the camera, and stays at a
similar size from shot to shot. Do not jump in for a close-up and out again.

| Event marker | Time | What happens |
| --- | --- | --- |
| `impact` | 13.5 | First contact with the ground. |
| `hatch_open` | #313 | The hatch pops. |
| `handoff` | 20.0 (#313) | The HUD and control return at the matched frame. |

## Scene

[`intro_cinematic.tscn`](../../scenes/intro/intro_cinematic.tscn) holds shots 1 to 4. Call `play()` or `skip()` on
its root and wait for `finished` or `skipped`. Both leave the last frame up.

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
- To add a shot, extend the animation, add its marker, and add a node under `Shots` in time order.
- Letterbox, fade and the impact flash are `shader_parameter/letterbox`, `fade` and `flash` on `Film/Picture`.
- Stills and frame times: `res://tests/intro_screenshot.tscn`, with its arguments in the script header.

Caps: shake never passes 1 (0.55° of camera turn), one `Burst` throws at most 120 bits, plasma never passes
`ENERGY_CAP`, and the picture flashes once, for 0.3 s at 16.2.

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
| #313 | | [intro_hatch.ogg](../../assets/audio/intro_hatch.ogg) | SFX | Start on the latch pop. |

The [pod animation](../../tools/blender/pod_models.py) calls the one-second lamp clip `blink`. The intro blinks the lamps
from the clock instead, so they stay on the sounds.

## Return to the meadow

For #313. Use the existing WAVs in the same folder on the Ambience bus. Keep the live
[Ambience](../../scripts/audio/ambience.gd) and [Music](../../scripts/audio/music.gd) players quiet until the crossfade,
then bring them up by `handoff`. Stop all intro players there.

On skip, cancel pending keys and fade out active intro players immediately.
Go straight to the same final framing and fade up the live mix once, without replaying missed cues.
