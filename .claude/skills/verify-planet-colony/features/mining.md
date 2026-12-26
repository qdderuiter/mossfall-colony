# Mining

The player faces a deposit (rock, ore, crystal), holds Space or E, and the resource lands in the hotbar with a toast.

## Sub-features

- `mine-deposit` hold use on a deposit and receive items.
- `mine-goal` the goal counter advances only for the item the goal names ("Mine 15 rock" ignores iron ore).

## How to get to it (user POV)

- Walk next to a deposit with WASD, face it, hold Space or E. Or hold the left mouse button on a deposit: the colonist walks to it and mines it (area `mining_feel`).

## Driving it with verify.ps1

Preconditions: seed 42 (deposits cluster west of the crash pod).

- **Mine from the left side.** Run `verify.ps1 -Cmd shot -Name mine-right -ShotArgs "seed=42 mine=right frames=240"`. The harness stands the player left of the nearest deposit, facing right, and holds the real `p1_use` action. The PNG shows a `+1 Iron ore` label over the player and the first inventory slot filled with a count (5 at seed 42). `mine=` takes the nearest deposit of any kind, so the toast names that deposit's item (`+1 Rock` for rock); at seed 42 it is iron.
- **Other sides.** Repeat with `mine=left`, `mine=up`, `mine=down` and a distinct `-Name`. Each side needs open ground to stand on, so another side can pick a different deposit.
- **Logic.** Run `verify.ps1 -Cmd tests -Areas inventory,drill,goals,gear,juice,mining_feel`. Expect `ALL PASSED`. The end-to-end mining check is in `smoke`, which always runs.

## Gotchas

- Use `frames=240` so the label and inventory count are both in the frame.
- The goal line (top left) still reads `0 / 15` after mining iron ore: it counts rock only. Do not read it as a failure.
- `-ShotArgs seed=42,mine=right` (commas) is one bad argument: the capture shows the default pod scene with an empty inventory.
