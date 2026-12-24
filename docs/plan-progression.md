# Plan: chapters that play differently

Status: proposal, waiting for the owner (issue #855). Nothing here is approved, and no child tickets exist yet.

Written by Claude on 2026-12-24 against `main` at b5ed8f17. Numbers are starting values. Tickets marked "in progress" below were still open that day.

## 1. The plan in one table

| Chapter | The one new thing | In the player's words |
| --- | --- | --- |
| 1 Landfall | **Work by hand** | "I mine, chop and wire the first machine myself." |
| 2 Hands off | **Let go** | "The line runs while I touch nothing." |
| 3 Lights on | **Get ready in time** | "A storm is coming on a known day. Am I ready?" |
| 4 Industry | **Go on an expedition** | "I drive the rover to a far wreck and haul its core home." |
| 5 Neighbours | **Do something for someone** | "Ilse asked for a bench by the door, so I built it." |
| 6 The signal | **Pick the moment and hold out** | "I start the charge, it draws a great storm, and I keep the spire powered." |
| 7 Beyond the signal | **Choose who we are** | "The ship asks what kind of colony this is. My answer sets my goals." |
| 8 Open skies | **Restore a place** | "I rebuild an old site far away and connect it to home." |

Building and making stay in every chapter. They become the way to do the new thing instead of being the goal.

## 2. What makes it monotone today

From `scripts/core/goals.gd`, `goal_tracker.gd`, `weather.gd` and `poi.gd`:

- Most required goals are "build X", "make Y" or "reach N". The only trips are for ore: no goal mentions the rover, roads, trucks, beacons, points of interest or the trade pad.
- Chapters 7 and 8 have ten required goals. Five are larger counts: 6 settlers, 60 plates a day, 100 plates stored, 8 circuits a day, 10 settlers.
- No goal asks for a decision. Every colony does the same list.
- Some required goals are only waiting. A game day is 690 s. Dust storms come once per 4-day window, so the next can be 7 days away (about 80 minutes at 1x speed). Meteor showers and blooms have 8-day windows, so up to 15 days (about 170 minutes). The festival is every 10th day.
- In chapter 4 the refinery goal is listed before glass, but the refinery needs glass. The HUD shows the first unfinished goal, so it points at the wrong step.

## 3. Rules for every chapter

1. **One new thing per chapter.** It is a required goal, and no earlier chapter requires it.
2. **Waiting is never required.** A goal that depends on random weather or a calendar day is optional, unless the game brings the event to the player.
3. **No dead ends and no damage.** Failing costs time only. This keeps the cozy rule from `plan-next-features.md`.
4. **Never reuse a goal id for a different task.** A changed check gets a new id. A goal that only moves chapter or becomes optional keeps its id.
5. **A finished chapter stays finished** (section 4).
6. **No merge on placeholder art**, as the owner decided for earlier tickets.

## 4. Existing saves: one fix comes first

`GoalTracker.current_chapter()` returns the first chapter with an unfinished required goal. If we add a required goal to chapter 2, a save in chapter 7 drops back to chapter 2, and its chapter 7 goals disappear until that goal is done. The first child ticket prevents this:

- `GoalTracker.to_save()` gains a `chapters_closed` table (chapter -> day it was finished). `current_chapter()` skips closed chapters.
- An old save has no such table. On load, it is worked out from a frozen list of today's required goal ids, compared with the saved `done` ids **before** unknown ids are dropped.
- New goals in a closed chapter show up as optional leftovers, using the existing `left_over_goals()`. They can still be done and still pay out.
- It must be a dictionary like the other goal tables, because `SectionStream` sends each table to co-op clients by key. `GoalTracker.mirror` needs a matching case.
- `SaveSystem.FORMAT` stays 1: a missing key has a clear meaning.

After that, the general effect on saves is:

| Change | Effect on an existing save |
| --- | --- |
| Goal added to a closed chapter | Optional leftover, chapter stays closed |
| Goal added to the open chapter | Required; already-true building and settler checks tick at once |
| Goal made optional | Nothing is lost; the chapter may finish sooner on load |
| Goal removed | Its id is dropped on load, which `from_save` already does |
| Colony stage "Outpost" (8 goals done) and medal "Settled in" (5 goals done) | Never taken away once reached; removed ids lower the count for a save that has not reached them yet |

The per-chapter "Saves" lines below only list what goes beyond this table.

## 5. The chapters

### Chapter 1 · Landfall: work by hand

**The player does:** mines rock and iron, chops wood, makes cable by hand and runs it from the crash pod to the smelter.

- **Goals:** the four current goals stay. Add `wire_smelter` "Cable the smelter to the crash pod" between `build_smelter` and `first_plate`.
- **Reuses:** hand mining, the `cable` hand recipe (1 wood makes 4), `CableRoute`, and the broken spire as the visible reason for it all (#854, in progress).
- **New:** one goal row and its check. It only makes sense after #861 (in progress), which makes cables mandatory.
- **Art:** none beyond #854.
- **Saves:** nothing extra. `Milestones` counts 8 goals as "the first two chapters", so that number becomes 9.
- **Ideas that fit:** #892 (timing bonus for hand mining). Existing ticket #476 (find the survey map) would add a first small search.

### Chapter 2 · Hands off: let go

**The player does:** designs a line that works alone, then keeps their hands off it.

- **Goals:** `build_drill`, `build_hub` and `build_crate` stay. `auto_plates` (drones carry 20 items) is replaced by `hands_off` "Let drones store 10 iron plates while nobody touches a machine". Loading or emptying a drill or machine resets the count, and the goal line says so. The garden goal stays optional.
- **Reuses:** drone hub, crate, silo and the `drone_delivery` event.
- **New:** the delivery event must say which item arrived and where, plus a reset when any player loads or empties a machine.
- **Art:** none.
- **Saves:** a save in chapter 2 with `auto_plates` done still has to do `hands_off`. That takes minutes with a working hub.
- **Ideas that fit:** #875 (neighbour bonuses) makes the layout itself a puzzle. #878 (tap a machine for a burst) works against this chapter's message, so it should start in chapter 3 or later.

### Chapter 3 · Lights on: get ready in time

**The player does:** reads the forecast, sees a storm on a known day, and has power stored before it hits. It is the first deadline in the game.

- **Goals:** `build_solar`, `build_battery`, `night_power` and `storm_survived` stay required. `turbine_storm` and `zones` become optional.
- **Bring the storm:** if no dust storm is due within 2 days after the battery is built, the game calls one for 2 days later, shown on the forecast. This removes a wait of up to 7 days.
- **Reuses:** dust storm effects, forecast, warning dialog, batteries, wind turbine, burner.
- **New:** a **called storm**. `Weather` is a pure function of the seed today, so one saved start hour has to be added next to it, and sent to co-op clients. Chapter 6 uses the same mechanism.
- **Art:** none. It uses the existing storm look.
- **Saves:** a save without a called storm simply has none. A save in chapter 3 with a battery gets one after loading.
- **Creative, or storm frequency 0** (#788, in progress): no storm is called, and storm goals count as optional. Otherwise chapter 3 could never finish.
- **Ideas that fit:** #886 (storms leave sand-glass drifts), which hands over nicely to glass in chapter 4. #884 (things to do at night).

### Chapter 4 · Industry: go on an expedition

**The player does:** builds the rover, drives to a wreck at least 40 cells away, loads its sealed core into the trunk and brings it home.

- **Goals, in this order:** `first_glass`, `build_refinery`, `build_fabricator`, `first_circuit`, new `build_rover`, new `salvage_core`. `build_extractor` and `aurora_charge` become optional. The three gear goals stay optional.
- **The core:** when the goal opens, the wrecked pod nearest to the crash pod is marked on the maps. Use on it with a rover parked within 10 cells puts the core in the trunk. It is too heavy to carry. The goal ticks when the rover is parked within 10 cells of the crash pod with the core aboard. The core then opens into **2 isotope pellets**, two of the three the spire needs.
- **Why pellets:** the owner decided in #854 that the spire's 33 parts stay as they are, so the core must be parts from that list and not a 34th one. Uranium only occurs far from the middle of the map, so the trip is a real shortcut. The third pellet keeps the refinery recipe useful.
- **Reuses:** rover and trunk, the `wrecked_pod` site (`Poi` deals the four kinds out in turn, all 40+ cells out), map markers, roads and beacons for the way back.
- **New:** a "sealed core" item, a second, one-time step on that site, a `salvaged` flag in `Poi`, and a "rover is near" check.
- **Art:** the wreck is still a stopgap, so this waits on #332 (Codex, mockup first). The core itself needs a small prop on the wreck, best added to #332.
- **Saves:** a wreck that was already opened for its 2 circuits still holds the core. A rover that is standing or being driven ticks `build_rover`.
- **Risk:** sites are placed where a walker can go, and the rover is wider. The ticket needs a test over 20 seeds, including the smallest map size, that a wreck exists and a rover can park within 10 cells of the marked wreck.
- **Ideas that fit:** #871 (each region has a trick), #870 (distress signals) as the repeatable version, #869 (deposits run thin) as the lasting reason to go out, #893 and #894 as gear.

### Chapter 5 · Neighbours: do something for someone

**The player does:** gets to know a settler and fulfils what that person asked for.

- **Goals:** `build_dome`, `build_habitat`, `first_settler` and `three_settlers` stay (the festival needs three). Add required `first_wish` "Do something a settler asked for". `happy_colony` and `tune_machine` stay optional.
- **Reuses:** the wish system, its `wish_granted` event and its reward decorations. This makes it the cheapest new chapter.
- **New:** one goal row, and a hint that names the settler and the wish. Today a lapsed wish is never asked again, and a settler whose home already has everything has none. While this goal is open, lapsed wishes may return, and if no wish is possible the goal must still be able to finish.
- **Art:** none now.
- **Saves:** a save that has the "Wishmaker" medal gets the goal ticked on load.
- **Ideas that fit:** #880 (settlers ask for projects) is the best upgrade of this goal later. #864 (favourite dish) with #863 (cookpot, overlaps #192), #881 (specialists), #882 (come along) and #883 (evenings at the fire) all deepen it.

### Chapter 6 · The signal: pick the moment and hold out

**The player does:** decides when to start the charge, prepares, and keeps the spire powered through a great storm that the signal itself draws.

- **Goals:** repair and fill the spire as #854 defines it, then `send_signal`. New optional `hold_storm` "Keep the grid above half through the whole storm", which pays 2 crystals and a medal.
- **How it plays:** a full spire no longer charges by itself. Use on it shows the forecast and asks to start. The great storm arrives 12 game hours after the charge starts and lasts 24. The charge takes 48 hours, or 24 with enough spare power (#860, in progress), so even the fastest charge spends half its time in the storm.
- **Different from chapter 3:** there the date is given and the base only has to survive. Here the player picks the date and has to feed a 20-power load during the storm. Solar is down, so wind, burners and full batteries decide it.
- **Reuses:** the spire, the called storm from chapter 3, dust storm effects, wind turbine, burner, batteries.
- **New:** the start question, and a `great_storm` weather row with a 24-hour length.
- **Fail state:** none. Low power slows the charge, as today. Nothing breaks and the charge never drops.
- **Art:** a stronger storm look (denser haze, light arcs around the spire). It needs a mockup and is shader and VFX work. The spire's own looks belong to #854.
- **Saves:** a spire already charging (`charge` above 0) finishes the old way without a storm. A sent signal stays sent. A full spire at 0 charge waits for the player to start.
- **Creative, or storm frequency 0:** no storm; the charge just runs.
- **Ideas that fit:** #887 (a named seasonal storm) can reuse the `great_storm` row, and should come *after* this so the signal storm is the first of its kind. #879 (overdrive) gives another power decision.

### Chapter 7 · Beyond the signal: choose who we are

**The player does:** answers the first ship to land. The answer changes the goals, one building and a few numbers for the rest of the run.

- **Goals:** new `build_trade_pad`, new `choose_charter`, then the two goals of the chosen charter:

| Charter | Goal A | Goal B |
| --- | --- | --- |
| Workshop (industry) | `truck_route` (new): a truck brings 50 items to another depot | `circuit_day` (existing): 8 circuits in one day |
| Garden (farming) | `three_crops` (new): harvest all three crops | `biomass_day` (new): 20 biomass in one day |
| Survey (research) | `all_sites` (new): open one of each of the four site kinds | `beacon_trip` (new): travel between two beacons |

- `six_settlers`, `plate_day` and `storm_stocked` become optional. `stock_plates` is removed, because the medal "Well stocked" already asks for 100 stored plates.
- **Reuses:** trade pad and ship, depots, roads and trucks, garden plots, points of interest, beacons. Most of these have no goal today.
- **New:** a three-way choice dialog (`EventDialog` only has OK and Show), a saved charter, goals that belong to a charter, and events for truck deliveries, crop kinds and beacon trips.
- **Relation to #876:** that idea has the same three charters, but asks after the first habitat. I recommend using #876 as this ticket and moving its moment here. Its bonuses and its one extra build card per charter stay as written there.
- **Art:** each charter's extra building needs a model (Codex, mockup first). The choice and the goals can ship before those buildings.
- **Saves:** the ship asks on its next landing, also when chapter 7 or 8 is already closed. A standing trade pad ticks its goal. Opened sites count for `all_sites`. Older truck, crop and beacon use was never recorded, so those start at zero.
- **Co-op:** the host chooses for the colony; clients see the result.

### Chapter 8 · Open skies: restore a place

**The player does:** goes back out, this time to build something up instead of taking it away. One old site becomes a working outpost.

- **Goals:** new `restore_site` "Restore an old site" and new `link_site` "Put a beacon or depot within 10 cells of it". Any of the three sites in #872 counts: survey station, wrecked pod or ruin ring.
- `meteor_found`, `bloom_dome`, `ten_settlers`, `raise_lodge` and `hold_festival` become optional. `circuit_day` moves to the Workshop charter.
- **Reuses:** points of interest, rover, trucks, beacons, power grid.
- **New:** everything in #872 (deliver parts, permanent bonus), plus two goal rows.
- **Art:** repaired looks for three sites (mockup first), on top of the base models in #332 and #333. This is the most art-heavy chapter.
- **Saves:** sites already opened can still be restored. A site under a player's building cannot be used; the other sites remain.
- **After the log ends:** #889 (contracts that ask for a different colony) is the natural open end, together with #868 (orders from orbit) and #891 (yearbook).

## 6. Decisions for the owner

| # | Question | Recommendation | Alternative |
| --- | --- | --- | --- |
| 1 | Where does the choice go? | Chapter 7, when the ship lands. It follows your starting idea and rewards the signal. | After the first habitat, as #876 says. More replay value sooner, but chapter 7 then needs another new thing. |
| 2 | Tech choice after every chapter (#877)? | Not now. Choosing in chapters 1 to 6 takes away what makes chapter 7 special. | Do #877 and give chapter 7 to the trade ship's orders (#868). |
| 3 | What does the wreck hold? | 2 of the 3 isotope pellets, so the 33 parts stay as decided. | A unique spire part that cannot be made. Stronger story, but it reopens the #854 decision and makes the trip the only way to finish. |
| 4 | Is the rover required for chapter 4? | Yes. It is the expedition, and its parts use what the chapter teaches. | Let players carry the core slowly on foot. Easier, but the rover is optional again. |
| 5 | Can a charter be changed? | No, it is permanent for the run. The dialog says so. | Change it at a ship visit for a price. Friendlier, but the choice weighs less. |
| 6 | Do the big counts stay? | Yes, as optional goals. | Remove them. A shorter log, but goals some players enjoy disappear. |
| 7 | Can the signal storm fail? | No, it only slows the charge. | Charge drains when power is out. More tension, less cozy. |

## 7. Child tickets to post after approval

In this order. Each is meant to be one PR; art is separate, as COLLABORATION.md asks.

| # | Ticket | Chapter | Size | Evidence | Waits on |
| --- | --- | --- | --- | --- | --- |
| A | Finished chapters stay finished | all | S | `logic` | - |
| B | Waiting goals become optional, chapter 4 order fixed | 3, 4, 7, 8 | S | `logic` | A |
| C | Goal: a settler's wish | 5 | S | `logic` | A |
| D | Goal: hands off the line | 2 | S | `logic` | A |
| E | Goal: cable the smelter | 1 | S | `logic` | A, #861 |
| F | Called storm, used in chapter 3 | 3 | M | `logic` | B, #788 |
| G | Start the charge and draw the great storm | 6 | M | `logic` | F, #854, #860 |
| H | Great storm look | 6 | M | `visual` | G, mockup |
| I | Salvage the wreck's core with the rover | 4 | M | `visual` | B, #332 |
| J | Charter choice and its goals (from #876) | 7 | L, split into choice and goals | `UI`, `logic` | B |
| K | Charter bonuses and buildings (rest of #876) | 7 | M | `visual` | J, art |
| L | Restore a site (from #872) and link it | 8 | M | `visual` | I, art |

A to D need no art and no other open ticket. They already remove most of the waiting and give chapters 2 and 5 their new thing, so they are the best first batch. `circuit_day` becomes optional in B and moves into the Workshop charter in J. Chapters 7 and 8 must keep at least one required goal in between, so `six_settlers` and `raise_lodge` only become optional in J and L.

## 8. The open ideas (#863 to #896) and this plan

All of these are still unapproved. This is only how they relate to the chapters.

| Relation | Ideas |
| --- | --- |
| Part of this plan | #872 (chapter 8), #876 (chapter 7, moved) |
| Makes one chapter better | #892 (1), #875 (2), #884 and #886 (3), #869, #870, #871, #893 and #894 (4), #863, #864, #880, #881, #882 and #883 (5), #879 and #887 (6) |
| Fills the time after chapter 8 | #868, #889, #891 |
| Clashes, decide first | #877 (choices in every chapter). #887 if it lands before chapter 6. #878 if it starts in chapter 2. |
| Independent of chapters | #865, #866, #867, #873, #874, #885, #888, #890, #895, #896 |

Two small notes: #885 (a daily pick of a small boost) is a choice too, but it lasts a day, so it does not compete with chapter 7. #874 (caves) could be a second expedition for chapter 4, but it needs a full cave art kit.

## 9. Acceptance check against #855

- Each of the 8 chapters has one named new thing: section 1.
- Each idea lists what it reuses, what is new, and its art: section 5.
- Effect on existing saves per change: section 4 and each "Saves" line.
- Owner approval: **open**. Child tickets wait for it.
