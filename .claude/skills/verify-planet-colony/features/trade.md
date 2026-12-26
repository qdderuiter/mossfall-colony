# Trade pad

A trade ship lands on the trade pad every 2 days for half a day and offers swaps: 3 or 4 usual ones and one `EXCLUSIVE` item sold nowhere else.

## Sub-features

- `ship-landed` the ship on the pad.
- `offers` the trade dialog with each offer and why one is unavailable.

## How to get to it (user POV)

- After the Signal spire has sent its signal, build the trade pad (Base tab, one per colony). Press Space on it while the ship is down.

## Driving it with verify.ps1

- **Offers.** `-ShotArgs "seed=42 demo=1 trade=panel"`. A `Trade ship` dialog with four offers at seed 42, the last under `EXCLUSIVE`, `Not enough Crystal` under the first, and `Space: accept · Esc: close`.
- **Logic.** `verify.ps1 -Cmd tests -Areas trade`.

## Gotchas

- The capture places the pad and opens the dialog for you; it does not prove the unlock or the Space press.
