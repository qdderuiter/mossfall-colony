# Fishing

With a rod (a smelter recipe: 3 wood + 1 iron plate, 3 s), face water at a shore, tap use for a short cast, or hold Y to charge the power bar (up to 5 cells) and release, reel in within 1 s of the bite. Some species bite only at a time of day or in rain.

## Sub-features

- `cast` float on the water after a cast.
- `charge-bar` the power bar at a chosen charge.
- `catch-card` the catch card for a fish.

## How to get to it (user POV)

- Walk to a lake shore, tap Space/E to cast (or hold Y and release), then press Space/E or Y on the bite.

## Driving it with verify.ps1

- **Cast.** `-ShotArgs "seed=42 fish=1"`. The player stands at the nearest shore beside a lake, the rod is in inventory slot 1, a red float sits on the water and a `Water` tag shows.
- **Charge bar.** `-ShotArgs "seed=42 fish=1 charge=0.6"`. A `60%` bar floats over the player (full charge takes 1.2 s).
- **Catch card.** `-ShotArgs "seed=42 fish=1 catch=reed_minnow"`. A `New!  Reed minnow  14 cm` card shows in the upper middle of the screen. `catch=amber_perch` reads `Rare catch!` with `Only bites at dawn (05:00 to 08:00)`.
- **Logic.** `verify.ps1 -Cmd tests -Areas fishing`.

## Gotchas

- `catch=` takes a species id from `FISH` in `scripts/core/items.gd`: `reed_minnow` (lake, any time), `amber_perch` (lake, dawn), `lantern_eel` (lake, night), `silver_dart` (ocean, any time), `coral_flounder` (ocean, rain), `moon_ray` (ocean, night).
- The harness stages the cast; it does not press Y. The bite timing (2 to 8 s, 1 s reel window) is covered by the `fishing` test area.
