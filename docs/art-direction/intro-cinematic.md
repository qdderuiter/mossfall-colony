# Intro cinematic cue sheet

Use the 55-second cut from [#123](https://github.com/qdderuiter/planet-colony-survivor/issues/123).
Times are absolute minutes and decimal seconds on `Timeline`, measured from the first black frame.
The shot starts and three event markers below are the sync targets for scene integration.
Check them against the assembled edit in [#315](https://github.com/qdderuiter/planet-colony-survivor/issues/315).

## Shots and camera

| Marker | In–out | Camera and action |
| --- | --- | --- |
| `shot_01` | 00:00.0–00:06.0 | Drift. Fade up on stars and dolly slowly toward the tumbling pod entering from the left. Keep the crescent low on the right. |
| `shot_02` | 00:06.0–00:12.0 | First sight. Track wide from the side as the silhouette crosses the cyan rim, clouds and gold haze. The porthole lights up. |
| `shot_03` | 00:12.0–00:20.0 | Gravity. Chase from behind as the ribbon bends toward the growing planet. Corrections fail and the warning light pulses amber. |
| `shot_04` | 00:20.0–00:28.0 | Orbit. Hold a wide, fixed view as the arc tightens from the dark jungle across the terminator into sunrise. |
| `shot_05` | 00:28.0–00:36.0 | Reentry. Look up from ahead of the shield. A panel spins past. Cut tight on the porthole reflecting plasma and cap shake so the glass stays legible. |
| `shot_06` | 00:36.0–00:42.0 | Descent. Follow from above and behind through cloud. Sweep across the shore, highlands, jungle and red plains toward the meadow as the tilted pod fires its retros. |
| `shot_07` | 00:42.0–00:46.0 | Impact. Use a long lens at grass level, side on. Follow the graze, furrow, bounce and roll. Slow the last half-second of motion to 70% within the cut. Flash once, then cut. |
| `shot_08` | 00:46.0–00:55.0 | Aftermath. Settle on the crash pod as dust clears and the colonist climbs out. Match the live orthographic `CameraRig` angle, size and position at `gen.spawn_cell` in day-start light. |

## Scene

[`intro_cinematic.tscn`](../../scenes/intro/intro_cinematic.tscn) holds shots 1 to 4 (#311). Call `play()` or `skip()` on
its root and wait for `finished` or `skipped`. Both leave the last frame up.

- The `intro` animation on `Timeline` carries the shot markers, the sound keys and every moving value. The root rebuilds
  the picture from those values after each step, so seeking to a time shows exactly that frame.
- Each shot is a node under `Shots`, named after its marker (`shot_03_gravity`). It has a `Camera`, a `Flight` path for the
  pod, and fields for the camera's place and aim, the pod's turn, and where the planet and sun stand. The set moves per
  shot, so distances are only true within one shot.
- To add a shot, extend the animation, add its marker, and add a node under `Shots` in time order.
- Letterbox and fade are `shader_parameter/letterbox` and `shader_parameter/fade` on `Film/Picture`.
- Stills and frame times: `res://tests/intro_screenshot.tscn`, with its arguments in the script header.

| Shot | Camera as built |
| --- | --- |
| 1 | 36° lens, 5.5 m dolly in over the whole shot. The pod covers 11 m from the left. |
| 2 | 40° lens, 32° eased pan to the right. The pod meets the atmosphere rim at 00:09.6. |
| 3 | 50° lens, rides three-quarters behind the pod, which turns 100° toward the planet. Shake rises from 0.04 to 0.5. |
| 4 | 46° lens, parked with a 6 m drift. The pod crosses the sunrise at 00:25.3 and the sun clears the rim at 00:25.0. |

## Playback keys

Start each original stereo Vorbis clip once at normal speed from `res://assets/audio/`.
Use separate players for the overlapping score and effects. Duck the menu player at
`shot_01` and preserve the player's bus settings. The slow motion is already timed into the edit.

| Start | Trigger | File | Bus | End |
| --- | --- | --- | --- | --- |
| 00:00.0 | `shot_01` | [intro_flight.ogg](../../assets/audio/intro_flight.ogg) | SFX | 00:43.0 |
| 00:06.0 | `shot_02` | [intro_score.ogg](../../assets/audio/intro_score.ogg) | Music | 00:29.5 |
| 00:43.0 | `impact` | [intro_impact.ogg](../../assets/audio/intro_impact.ogg) | SFX | 00:47.8 |
| 00:48.0 | `hatch_open` | [intro_hatch.ogg](../../assets/audio/intro_hatch.ogg) | SFX | 00:50.8 |

## Sync points inside the clips

These sounds are already in the four files. Use the times to align picture and lights.
Let tails cross shot boundaries, especially the ring over the cut to the meadow.

| Time | Picture and sound |
| --- | --- |
| 00:00.0 | Low space hum fades in with the stars. |
| 00:01.0 | Soft beacon ping on the cyan `lamp_nav` peak. Repeat every 2 s through 00:33.0. |
| 00:03.6 | A short, distant burst of radio crackle. |
| 00:06.0 | Hum swells under a rising pad. The harmony shifts at 00:09.6 as the pod crosses the rim. |
| 00:12.0 | Bass swells as the trajectory bends. |
| 00:13.0 | First thruster hiss. The opposite jet answers at 00:14.6. |
| 00:16.4 | Thruster sputters in four diminishing pulses. |
| 00:17.6 | One soft two-note warning chirp on the first amber `lamp_warn` peak. |
| 00:20.0 | Synth strings rise over the night side. Wind-like rumble builds from 00:21.0. The orbit swell crests at sunrise around 00:25.0. |
| 00:28.0 | Reentry roar builds under the fading score. |
| 00:29.6 | Hull creaks. Rivets rattle from 00:30.2 and the loose panel breaks away at 00:32.4. |
| 00:33.2 | Muffled boom cuts off the last beacon ping. A final creak at 00:34.5 follows the porthole cut. |
| 00:36.0 | Roar gives way to wind rush through the cloud layer. |
| 00:38.6 | Start `deploy_ring` with the thruster whine. Fire the retro burst at 00:39.6. |
| 00:42.4 | Leaves and twigs snap past the lens. |
| 00:43.0 | First ground contact. Heavy thud, crunching earth and scattered debris patter. A lighter thud follows the bounce at 00:43.65. |
| 00:45.5 | Metallic clunk on the final roll. At 00:45.8 the crash drops away to a quiet ring-out that dies by 00:47.8. |
| 00:48.0 | Start `open_hatch` on the latch pop. The hinge hisses and catches. Start `anim_climb_out` at 00:49.0 and settle into idle by 00:51.0. A soft exhale falls under the climb at 00:49.5. |

The [pod animation](../../tools/blender/pod_models.py) calls the one-second lamp clip
`blink`. Align the lit keys (nav frame 4, warning frame 15 at 24 fps) to the sounds.
Keep the warning lamp dark until the failed correction. Hold `anim_hatch` closed on
the crashed pod until `hatch_open`, since its gameplay pose is already open.

## Return to the meadow

Use the existing WAVs in the same folder on the Ambience bus. Keep the live
[Ambience](../../scripts/audio/ambience.gd) and [Music](../../scripts/audio/music.gd)
players quiet until the crossfade.

| Time | Action |
| --- | --- |
| 00:49.5 | Fade in `wind.wav` and `insects.wav` from silence to a quiet bed by 00:52.0. Loop the short insect clip through the fade. |
| 00:50.8 | Play `bird_0.wav` softly, then `bird_1.wav` at 00:52.0 and `bird_2.wav` at 00:53.6. |
| 00:52.0 | Over 3 s, fade the cinematic bed down as the live wind, birds, crickets and gentle music fade up. Keep the combined wind level steady. |
| 00:55.0 | `handoff`. Stop all intro players, leave the live mix running and return the HUD and control at the matched frame. |

On skip, cancel pending keys and fade out active intro players immediately.
Go straight to the same final framing and fade up the live mix once, without replaying missed cues.
