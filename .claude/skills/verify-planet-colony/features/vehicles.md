# Rover, depots and roads

A drivable rover crosses the map. Roads make walking faster, and two depots joined by road share a haul truck.

## Sub-features

- `rover-drive` the player drives the rover.
- `roads` straight runs, corners, tees and patches.
- `haul` a truck carries cargo between two depots on a road.

## How to get to it (user POV)

- Rover: make a rover kit in a fabricator, build the rover, press Space to drive, F to store, Q to take.
- Road and depot: build them from the Make tab; hold to lay a row of road, and join two depots with it.

## Driving it with verify.ps1

- **Driving.** `-ShotArgs "seed=42 demo=1 rover=drive"`. The PNG shows the rover by the demo base with the player in it.
- **Roads.** `-ShotArgs "seed=42 demo=1 roads=1"`. Paved runs, a crossing and a patch around the base.
- **Depots.** `-ShotArgs "seed=42 demo=1 depots=1"`. Two depots joined by a road with a loaded truck on it.
- **Logic.** `verify.ps1 -Cmd tests -Areas rover,roads,depots`.

## Gotchas

- All three captures place the pieces with harness helpers. They prove rendering; use the test areas to prove building and driving.
