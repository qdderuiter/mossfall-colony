# Playtest: the first ten game minutes (issue #135)

Status: done (issue #135). A record of that playtest.

A scripted new player (`tests/playtest_sim.gd`, scene `tests/playtest_sim.tscn`) plays seed 42 at 1x
through the real paths: Space to mine (`Player._process_use`), the build menu's own card list
(`player.menu`), `start_placing` + Space (`place_here`), Space on the smelter (`Machine.interact`).
Walking is simulated: the bot waits distance / `Player.SPEED` x 1.3 and is then put next to the target.
Run it alone with `godot --headless --path . res://tests/playtest_sim.tscn --fixed-fps 60` (add `-- verbose`
for the walking log). The main test runner plays the first two game minutes of it.

The bot plays a tidy, fast game, so the timings below are the *floor* a human can reach, not an average.
A day is 600 game seconds and the run starts at 07:00, so the ten minutes are one whole day (dusk at about
t = 325 s, night 20:00 to 05:00 ends at about t = 550 s).

## Timings (game seconds, seed 42, after the fixes)

| Milestone | Game s | Budget (test) |
| --- | ---: | ---: |
| 10 regolith mined | 14 | 60 |
| 6 iron ore mined | 24 | 120 |
| Smelter built | 30 | 150 |
| First iron plate (made at 43, in the player's hands) | 70 | 200 |
| First drill built | 70 | 330 |
| First solar panel (first power) | 86 | 420 |
| Second solar panel | 116 | 480 |
| Drone hub | 168 | 560 |
| Crate | 183 | - |
| 4 crystal (27 cells away, one trip) | 196 | - |
| Crystal battery | 203 | - |
| "Keep power above half through a night" goal | 551 | - |

Goals ticked in ten minutes: mine regolith (8 s), mine iron (23 s), smelter (30 s), first plate (43 s),
drill (70 s), hub (168 s), drones carry 20 (171 s), crate (183 s), solar (183 s, chapter 3 only opens
with the crate), battery (203 s), night power (551 s). Menu cards, listed / first affordable:
smelter 0 / 22, crate 0 / 7, drill 44 / 70, solar 44 / 70, drone hub 44 / 70, battery 193 / 197.

Rocks and iron are plentiful (21 rocks and 39 iron deposits within 25 cells of the pod), the first plate
comes in under a minute, nothing is out of reach: pacing is fine. What was wrong was *guidance*.

## Top five problems and what was done

1. **The goal line never says how.** The HUD line showed only the title ("Build a smelter"); the hint
   with the cost and key lived in the L panel a new player does not know to open. *Fixed:* the goal line
   now carries the hint under the title (`goal_overlay.gd`); it steps aside while the build menu is open
   because the menu covers that area and has its own help.
2. **Goal hints named tabs that no longer exist.** Twelve hints said "Processing tab", "Extraction tab",
   "Logistics tab", "Life tab", "Colony tab" after #133 flattened the menu into Gather / Make / Power / Base.
   *Fixed:* all hints rewritten to the real groups with costs where it helps (`goals.gd`); a test parses
   every "B, <group>, <building>" hint against the menu data so it cannot go stale again.
3. **The menu listed cards the player could not afford for a long time.** Drill, shore pump and solar were
   shown from second 0 but need iron plates (first plate at 43 s at the earliest, after a smelter); the
   battery showed at 44 s but needs 4 crystal from a 27-cell trip with no hint where. *Fixed:* drill, shore
   pump and solar now reveal with the first iron plate (the early menu is just smelter and crate), the battery
   reveals when crystal is held, and its goal hint says "orange gem rocks out in the golden highlands".
4. **A power shortage was silent.** Pod 6 power exactly feeds smelter + drill (3 + 3); the drone hub (+2, chapter 2)
   and the first night (solar 0) leave machines at 75% with only a small "LOW POWER" tag in the corner, and the solar
   goal is in chapter 3. *Fixed:* placing a building that leaves the grid short without a battery says what to
   build ("Power is short, machines run slower. Add solar panels (B, Power)", or battery / burner at night):
   `PowerGrid.shortage_hint`, shown in the "Built ..." message.
5. **Goal rewards vanished into the crash pod unannounced.** The toast said "+4 iron plate" but the plates
   sit in the pod's storage (or on the ground next to it when full) and Space on a crate/pod with hands full
   *stores* everything instead of taking. *Fixed:* the toast now ends "at the crash pod". (#152: with full hands Space on a crate/pod now takes, and the target tag says what Space will do.)

## Other dead ends and slow spots seen

Issue #152 fixed the drone hub / crate, chapter gating, Space-with-full-hands and recipe-panel items below (marked FIXED); the rest stays for later.

- FIXED (#152): A drone hub empties smelter output into the crate or pod; the player must fetch plates there. The hub and
  smelter tags now say "Drones carry output to a crate or the pod".
- "Have drones carry 20 items" completes 3 s after the hub is built (existing stock gets hauled): trivial goal.
- FIXED (#152, goal line note): Chapter gating hides the solar goal until a crate is built; the player who builds solar early gets credit later,
  which is fine, but nothing tells them the chapter is waiting on the crate.
- "Keep power above half through a night" is reached with solar plus the pod alone (ratio 0.75 at night); the battery
  is not needed for the first night, so the goal's hint ("Batteries carry the grid") is slightly off.
- FIXED (#152, the tag says "Needs iron ore. Space again picks a recipe", the panel says "Esc or B closes"): The smelter's first-plate hint is right (Space with ore loads, Space again collects), but Space on a machine with
  empty hands and nothing to take opens the recipe panel, which freezes movement until Esc.

## Notes for Codex (art / models, not done here)

- With the player standing in front of the crash pod the colonist is drawn as a flat pale-blue x-ray ghost
  (`issue-135/early_hud.png` on the `pr-evidence` branch), not as the sprite with an
  outline; at the start of every run that is the first thing a new player sees. Check the silhouette colour/opacity.
