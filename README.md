# Mossfall Colony

A cozy colony sim prototype (game logic in 2D, being ported to a 3D view, see `docs/plan-3d-port.md`) made with **Godot 4.8**. You crash-land on a lush alien planet, mine resources and build a colony.

Design doc: https://claude.ai/artifact/M5513nLdChUeEf4Zft76mi

## Play it

1. Open Godot 4.8.
2. Click **Import**, pick `project.godot` in this folder, then **Import & Edit**.
3. Press **F5** (or the play button) to run. The game opens on the main menu: pick **Single player**, choose a colonist, then **Launch**.

Each colonist has two perks that apply to the player who picked them: **Nova** mines rock and ore 20% faster and scans 10 cells further; **Kael** speeds up a machine by 25% while standing beside it and builds 11 cells away; **Mira** gets 1 extra from wild plants and hand-harvested garden beds and always gets a sapling from a felled tree; **Juno** walks 10% faster and drives the rover 25% faster.

## Online co-op

**Co-op** on the main menu hosts a new or saved colony for up to three friends (four players, all starting at the one crash pod; one shared screen holds two), lists games on your network and joins by address. The host listens on UDP port 47522 (the list uses UDP 47523); over the internet the host must forward 47522 on their router. An address can be typed on the keyboard or on the on-screen keypad with a gamepad.

### Steam invites (test)

With the GodotSteam plug-in installed, the main menu also has **Multiplayer**, which hosts a new or saved colony for Steam friends. Steam must be running. The host picks **Invite friends** in the pause menu; the friend opens **Multiplayer** in the game and accepts the invite in Steam. No router setup is needed. Until the game has its own Steam app id it uses Valve's test app 480, so Steam shows both players in Spacewar, and accepting an invite while the game is closed does not start it.

The plug-in is optional and not in git: run `python tools/install_godotsteam.py`, then `godot --headless --path . --import`. Release builds only get it when the release workflow runs with `steam` ticked.

## Local co-op

**Co-op**, then **Same screen** on the main menu opens a new or saved colony for two players on one screen. Nobody can join in any other run. A two-player save opened with Continue or Load game keeps player 2 and their things stored until it is opened from Same screen again, where they join as below.

## Controls

| Action | Player 1 | Player 2 |
| --- | --- | --- |
| Join (local co-op, only in a colony opened from Co-op, Same screen): pick Join player 2 in the pause menu, or press anything on a free gamepad and a toast says how to join; then pick a colonist. The arrow keys join through the pause menu only. Player 1 keeps gamepad 1 if it was connected when the run started; any other pad, or one plugged in while playing, can join. In every other run a gamepad is player 1's, also when plugged in while playing | none | Pause menu, or A on a free gamepad; then left/right or the stick to choose, Enter / A to join, Backspace / B to back out |
| Leave: what you carry goes into the nearest crate, then the crash pod. Joining again brings back your colonist, gear and buddy bot. The pause menu also has Player 2 leaves | none (player 1 hosts the run) | Hold Backspace or gamepad Back for 1.5 s |
| A gamepad unplugged mid-run pauses the game with a "reconnect controller" banner for its player; plug it (or another pad) in to carry on | automatic | same |
| Move | WASD or gamepad 1 stick | Arrow keys or the gamepad that joined |
| Walk slowly (so a wild animal does not bolt) | Hold Shift while moving, or tilt the stick lightly | Hold Numpad . while moving, or tilt the stick lightly |
| Greet a calm Luminant Hart you face; with biomass you offer 1 (once a day per Hart) | Space or E, or gamepad A | Enter, or gamepad A |
| Mine a rock or tree next to you with the mouse | hold the left button on it | the same mouse |
| Mine / collect water / use building (takes output, never loads, except that use on a Habitat stocks its pantry with your biomass and use on the Signal spire loads the parts you carry) | Space or E, or gamepad A (hold) | Enter, or gamepad A (hold) |
| Load the machine, crate, burner or buddy bot you face from your inventory (takes nothing) | F, or gamepad d-pad down | Insert, or gamepad d-pad down |
| Quick-stack matching item types from your bag into crates and silos within 3 cells | T | Numpad 2 |
| Pick a wild plant (moss berry, sun herb, glow petal; grows back after 3 days; also gives a garden seed): face a twinkling one | Hold Space or E, or gamepad A | Hold Enter, or gamepad A |
| Sit on a bench, or on a bonfire (with no festival active): camera eases in, nearby settlers get +1 social mood once per hour; at dusk (17:00-21:00) time runs at 4x automatically | Space or E, or gamepad A (E or gamepad RB toggles 4x while seated; move, Esc or Space to stand) | Enter, or gamepad A (Page Down or gamepad RB toggles 4x while seated; move, Backspace or Enter to stand) |
| Fishing: smelt a rod (3 wood + 1 iron plate), face water at the shore, tap use for a short cast, or hold the long-cast key to charge the power bar and release (further out means rarer fish; some only bite at dawn, at night or in the rain, see the Fish tab of the colony log); reel in with the same key or use within 1 s of the bite, or it escapes (walking away stops) | Tap Space or E; long cast: hold Y, or gamepad d-pad right | Tap Enter; long cast: Numpad 3, or gamepad d-pad right |
| Sleep until 06:00: face a habitat with a free bed between 20:00 and 04:00 (stocking biomass comes first). The screen dims and time runs at 8x while the colony keeps working; a storm warning, moving or cancelling gets you up, and a morning summary closes with any key | Space, or gamepad A (move or Esc to get up) | Enter, or gamepad A (move or Backspace to get up) |
| Scanner pulse: fabricate a scanner (1 circuit + 1 glass), press to send a 30-cell pulse (45 cells once upgraded with a focus lens; 6 s cooldown) that reveals deposits for 20 s and points toward the nearest unseen mineral | Tab, or gamepad right trigger | Numpad 1, or gamepad right trigger |
| Name a sign post, crate, silo or beacon you face (up to 24 characters; Enter saves, Esc leaves it) | Space on a sign post, Shift+Space on the others; gamepad A on a sign post, left trigger on any of them, then D-pad or left stick over the on-screen keys, A types, B leaves | Enter on a sign post, Shift+Enter on the others; gamepad as for player 1 |
| Waypoint beacon: travel to the chosen beacon / pick the next one | Space or E, Q / gamepad A, LB | Enter, Page Up / gamepad A, LB |
| Machine recipe panel | Use a smelter, refinery or fabricator with nothing to take; Q/E or up/down to pick, Space to choose, F to queue +1, Shift+F to queue +10, X to clear queue | same, with the second player's keys |
| Tap a machine that shows a gold sparkle: double speed for 30 seconds. Ignoring it costs nothing | Space | Enter |
| Overdrive on the machine you face: 1.5x speed for 2.5x power. It turns itself off when the grid runs short | Shift+Q | Shift+Page Up |
| Rebind keys: Settings > Controls, click a key, press the new one. A key already in use warns and offers to swap; Reset keys restores all defaults. Both players' keyboard keys can change; gamepad buttons are fixed. Keys in this table are the defaults; in-game hints name your bound keys | mouse | mouse |
| Build menu on/off (does not pause the game) | B, or gamepad Y | Numpad 0, or gamepad Y |
| Paint buildings: pick one of 12 colour swatches (or Reset) at the bottom of the build dock, click or Space a building (Shift to paint all of that type, U or Ctrl+Z to undo, Esc or right-click to cancel). No cost | Mouse / Space / Shift | same |
| Quick-build hotbar: place one of the last 5 buildings you placed again (or click it beside your inventory) | 1 to 5 | none |
| Game speed: 1x, 2x, 3x (in online co-op only the host) | Ctrl+1 to Ctrl+3 (Cmd on macOS) | none |
| Copy a layout: hold Shift and drag a box over buildings. Ids, rotations and positions are kept; unique buildings, the crash site and vein extractors are skipped. There is one copy, and it is still there after a restart | Shift+drag (mouse) | none |
| Paste the copy: a ghost per building, green where it goes up and red where the spot is taken or the materials run out. Placing builds the green ones and says what all of it costs and what is missing; U or Ctrl+Z takes back the whole paste. An upgraded drill or home costs every step | V (or Ctrl+V), then left click or Space; R turns it; Esc or right-click leaves | none |
| Pipette: start placing the building under the mouse, turned the same way. The copy key works while the mouse has moved since you last walked, or while building | Middle click or C, or gamepad LB | Numpad 4 while placing |
| Wear gear (pick, backpack, boots): craft it at the fabricator, then click it in your inventory bar. One per slot, only upgrades | Left click | the same mouse |
| Inventory bar: move a stack into the crate, silo, or crash pod you face (whole stack / half rounded up / 1 item), or sort your bag | Ctrl+click / Shift+click / Right click; sort button | the same mouse |
| Menu: switch group tab | Q / E or gamepad bumpers; mouse click | Page Up / Page Down |
| Menu: move focus, pick a building in the open group | WASD or arrows, 1-9, Space or Enter; mouse hover and click | Arrow keys, Numpad 1-9, Enter |
| Cancel the menu, placement or recipe panel; with none open, the pause menu (resume, save, load, join or leave, colony name / flag / banner, a random tip with the All tips page, quit) | Esc, or gamepad B | Backspace or gamepad B (cancel only) |
| Quick save / quick load (the autosave slot; the game also autosaves every dawn and when you quit) | F5 / F9 | same |
| Place building / rotate if supported | Left click, Space, E or gamepad A / R or gamepad right stick click | Enter or gamepad A / End or gamepad right stick click |
| Remove building (refund limited by inventory space). It first asks "Are you sure you want to delete …?": use (Space / Enter / gamepad A) or Delete removes, cancel (Esc / Backspace / gamepad B), right click or Cancel keeps it; Settings > Gameplay > Confirm before removing turns the question off | X (with the menu closed or while placing), or gamepad X | Delete or gamepad X |
| Drone and truck logistics on a crate, silo, depot or the pod you face: E adds the next stored item to its filter (up to 4, then clears), Q steps priority low / normal / high; on any of those or a machine, Shift+E steps the request (item and target count); Shift+Q on a crate or silo picks the item icon it shows (by default its first filtered item) | E / Q / Shift+E / Shift+Q | Page Down / Page Up / Shift+Page Down / Shift+Page Up |
| Upgrade a home you face (Habitat to Cottage to Lodge), then furnish the Lodge | Q | Page Up |
| Build from storage: what you don't carry is taken from crates and silos anywhere on the map, nearest first (all or nothing). Undo and removal send it back, or to you when the storage is full. Loading a machine draws the same way, up to its input cap | automatic | same |
| Buddy bot: craft its kit (1 circuit + 2 iron plates) in a fabricator and carry it. Face it: use takes what its 4-slot bag holds, the load key fills the bag, E switches follow-and-fetch / hold, Q empties it into crates within 6 cells | Space / E / Q / F, or gamepad A / RB / LB / d-pad down | Enter / Page Down / Page Up / Insert |
| Rover: build a rover kit in a fabricator (2 frames, 1 circuit, 1 power cell), place the Rover from the Gather tab, then use it to drive at 3x walking speed. It crosses trees and plants; water, deposits and buildings stop it. Load stores your items in its 16-slot trunk and Q takes them out. Headlights come on at dusk | Space or E, W/A/S/D, F, Q | Enter, arrows, Insert, Page Up |
| Adjacent hand-off: drills, extractors, pumps and machines push one item a second into a crate, silo or machine touching them, trying neighbours clockwise from north and respecting filters. An arrow on the build ghost shows where. Turn it off in Settings | automatic | same |
| Pause (the world freezes; building still works) | P | same key |
| Zoom. With two players the camera frames both and zooms out up to 1.6x; past that the one walking away is pulled back and an arrow at the screen edge points to them | Mouse wheel | same |
| Photo mode (also on the pause menu): hides the HUD and stops time (online the colony keeps running). Pan with the move keys, Q/E orbit, R/F tilt, Z/C roll, - / = or the wheel zoom, drag to orbit (left) or pan (right), Tab for the warm, cool and golden hour filters, G depth of field, Space saves a PNG at twice the window size to `user://photos/`, O opens that folder. Pad: sticks pan and orbit, triggers zoom, LB/RB roll, X filter, Y depth of field, A save | F12 (Esc leaves) | same (gamepad: from the pause menu, B leaves) |
| Creative tools (Creative runs only; online only for the host): spawn any item, skip forward to a time of day, a weather, a calm sky or a season, and mark every mineral deposit on the world map | F1 (Esc closes) | same key |
| Fullscreen on/off (starts fullscreen) | F11 or Alt+Enter | same |
| Show or hide the help text (hidden by default) | H | same |
| Show or hide the FPS and frame-time readout (hidden by default, bottom right) | F3 | same |
| Dev chat to a T3 Code thread (debug builds with `user://dev_chat.cfg` only, see [docs/dev-chat.md](docs/dev-chat.md)) | F10 | same |
| Open or close the world map | M, or gamepad 1 d-pad up | same (player 1's map) |
| Open or close the recipe book | K | same key |
| Always show names on / off | N | same key |
| Turn the camera | Q / E | same keys |
| Show or hide the zone overlay (veins, springs, fertile and sunny ground, drone hub ranges) | Z | same |
| Show or hide settler speech bubbles | Settings -> Gameplay (`CHATTER`) | same |
| Footprints, walk dust and bending grass on / off | Settings -> Gameplay (`FOOTPRINTS`) | same |
| Slight camera nudge on every mining hit on / off | Settings -> Gameplay (`MINING CAMERA NUDGE`) | same |
| Open or close the colony log (goals, hints, rewards and the 33-medal shelf; the next goal shows top left) | L, or gamepad 1 d-pad left | same (player 1's log) |
| Mailbox beside the crash pod (a postcard from orbit arrives every few days; its red flag is up while mail is unread): face it and use to read; arrows step between postcards, use claims the enclosed parcel, build or demolish closes. The colony log has a Letters tab to reread them | Space or E, arrows, Space or E, B or X | Enter, arrows, Enter, B or X |
| Alerts column under the top left hint (full drills, idle machines, empty pantry ...): hover for the text, click to centre the camera, right click to mute a type (restore in Settings) | Mouse | same |
| Bulletin board by the crash pod: read the daily tasks, pick one and claim its reward (or click Claim). Build or remove, L or Esc closes. Player 2 claims everything that is done | Space or E, W/S, Space | Enter |
| Open or close the colony stats (items made and used per minute, power and settler graphs; does not pause) | G | same |
| Upgrade a drill you face (Drill to Mk2 to Mk3) | Q | Page Up |
| Upgrade a drone hub you face to Mk2 (or pick the Mk2 card in the build menu and point at the hub); on a Mk2, step how far ahead it stocks machines | Q | Page Up |
| Switch auto-restock off or on for a machine you face, when a Mk2 hub reaches it | Q | Page Up |

### Gamepad layout

Names follow an Xbox pad. Buttons are fixed. Each player uses their own pad; the log and map are player 1's.

| Control | Does |
| --- | --- |
| Left stick | Walk (tilt lightly to walk slowly); move the focus in menus |
| Right stick | Aim: turn to face a direction without walking, which moves the target marker |
| A | Use, mine (hold), pick, place |
| B | Cancel: close the log, map, menu, placement or panel; with nothing open, the pause menu (player 1) |
| X | Remove a building |
| Y | Build menu |
| RB / LB | Next / previous: building while placing, group tab in the build menu, and the Q / E actions on what you face |
| Left trigger | Name the sign post, crate, silo or beacon you face |
| Right trigger | Scanner pulse |
| D-pad left | Colony log |
| D-pad up | World map |
| D-pad down | Load what you face |
| D-pad right | Fishing |
| Left stick click | Undo |
| Right stick click | Rotate |
| Back | Player 2: hold to leave |

## Project layout

| Path | What it is |
| --- | --- |
| `scenes/menu/` | Main menu (start screen) and character select |
| `scenes/main.tscn` | The game scene |
| `scripts/audio/`, `assets/audio/` | 5-layer adaptive ambience (`ambience.gd`, with rain droplets), recorded music for menus, day, night and storms (`music.gd`, `menu_music.gd`), footsteps and rising pickup chime (`pickup_chime.gd`) across Master/Music/Ambience/SFX buses; CC0 recordings, and WAVs synthesised by `tools/audio/make_sounds.py` (`docs/audio-credits.md`) |
| `scripts/core/` | Building definitions, unlocks and costs in `buildings.gd`. Stack transfers in `inventory.gd`. Save slots in `save_system.gd`. |
| `scripts/world/` | `world_gen.gd` generates maps. `world.gd` handles collision, placement, snapshots and spawning from building script paths. `logistics.gd` assigns drone jobs. |
| 3D view | `space.gd` maps logic pixels to metres. `terrain_view.gd` draws terrain. `prop_view.gd` draws deposits, palms and trees, `drone_view.gd` the drones, `building_view.gd` the buildings, `stopgap_views.gd` the colonists, `juice.gd` batches mining chunks, 3D pickups and floating pickup numbers, and `build_ghost.gd` draws placement previews. |
| `scripts/player/` | Controls, survival and camera. Preview and construction both use `Player.ghost_error()` for placement and cost checks. |
| `assets/characters/` | Rendered colonist sprite sheets (color + recolor mask) |
| `assets/resources/` | Rendered ore, mineral and tree sprite sheets |
| `tools/blender/` | Blender scripts that model and render the colonist, ores and trees, and export them as 3D models |
| `assets/models/` | glTF models for the 3D port: `trees/`, `deposits/`, `buildings/`, `characters/` (see 3D models below) |
| `scripts/buildings/` | Shared behavior in `building.gd`, recipe processing in `machine.gd`, individual building scripts for special rules. |
| `scripts/npc/` | Settlers (`settler.gd`) and the `Colony` that brings them in, feeds them and plans their paths |
| `scripts/ui/` | HUD, build menu (`build_menu.gd`, `model_icons.gd` renders the card pictures from the glb models), and `menu/` for the menu screens (theme, animated space background) |
| `tests/` | Automated checks and a screenshot tool |

Search from the project root with `rg -g '*.gd' -g '*.gdshader' -g '*.tscn' -g '*.godot' -g '*.py' 'pattern' scripts scenes tests tools project.godot`.
Check autoloads, dynamic script paths, signals and Blender entry points before removing code.

## Survival basics

- **Power:** the pod makes 6, solar panels up to 8 each in daylight. Batteries store the surplus for the night. Machines slow down when power runs short. Power is a network, and it travels by wire: drag a **power cable** from a generator or the pod to a machine, or click both. A cable joins whatever stands against its sides; buildings that merely touch or stand close share nothing. It costs 1 cable per cell, you start with none, and 1 wood makes 4 by hand as you lay it. Later, a **power pole** powers buildings within 3 cells and links to other poles within 6. A machine with no link idles and shows "No power link". Old saves keep one shared grid until you place your first pole.
- **Day and night:** a day lasts 11.5 minutes (690 s) at 1x.
- **Settlers:** a Habitat dome (Colony tab, unlocks with your first frame) has 2 beds and a pantry for 10 biomass. From day 2, with a free bed and at least 1 biomass in a pantry, a visitor walks in about every 1 to 2 days and waits in the yard: use them (or click them) to open the settler card, then Accept (gives them a bed) or Ask to wait (they ask again after a day and never leave). Every settler has a name, two traits (for example Green thumb: +25% on grow domes), a liked item and a small portrait; E on a habitat shows its residents' cards, Esc closes the card. A resident's card also shows bars for food, rest, comfort and overall mood, red to green, with every mood thought and its value. Settlers work 07:00 to 19:00 at one job each (Night owls work until 22:00 and Early birds start at 05:00), eat 1 biomass each at 19:00 and sleep indoors at night. Without food they stay home with a "Hungry" tag. Use a settler to see its name and needs.
- **Settler jobs:** a **technician** stands next to a linked machine, which then runs 25% faster (plus any trait bonus); a **farmer** does the same for a grow dome, and plants and harvests garden plots from and into your stores (plots come first); a **hauler** carries items by hand, 5 at a time, from full machines to the best storage or along a From / To route you pick; a **prospector** walks out up to 60 cells and marks deposits, listed at the top right of the HUD with their distance and direction. "Let settlers choose" (on by default) puts a technician on each machine, a farmer on each dome (and one for all garden plots) and spreads the rest; picking a job yourself turns it off. Open the Work panel with the **Work** button on the colony card of the pause menu; Esc closes it. Old saves keep technicians.
- **Garden plots:** a 2x2 bed (Make tab, shown with your first iron plate; 8 rock, 2 iron plate; no power, land only). Picking a wild plant gives a seed: moss berry gives moss berry (2 days), sun herb gives sun bean (3 days), glow petal gives glow root (4 days). Face the plot and use it to plant (Q, or Page Up, picks which seed), use it again once ripe: you get the crop, some biomass and the seed back. Growth is 25% faster on fertile ground, in a jungle bloom and in rain, and stops in a dust storm.
- **Trees and saplings:** hold use on a tree to chop it with your pick: 1.5 s per chop, 3 chops, 3 wood, and a 40% chance of a sapling (the stump stays a day). Use an empty spot of meadow, jungle floor or shore to plant a carried sapling; it is a tree again after 4 days, sooner in rain or a jungle bloom. X (demolish) digs a sapling back up.
- **Home upgrades:** face a habitat and press Q to grow it in place: **Cottage** (3 beds; 6 glass, 10 iron plate), then **Lodge** (4 beds; 6 frames, 4 circuits), which is 3x2 and needs the column to its right free. Residents and pantry stay; the tag over the home shows the next cost or why it is blocked. A Lodge has one furniture slot: Q again places a bed upgrade (+2 comfort; 6 wood, 2 glass). Costs come from you and then any crate or silo, and removing the home returns all of them.
- **Roads:** a Road (Make tab; 1 rock) is one paved cell. Hold use or the mouse and move to lay a row, X removes it. Players and settlers walk 30% faster on it, settlers take a road when it is not much longer, and you can build over it.
- **Depots and trucks:** a Depot (Make tab; 2x2, 24 slots; 20 rock, 10 iron plates, 1 circuit) works like a crate. Join two with an unbroken road and a truck hauls between them, up to 24 stacks at 4 cells a second, from 06:00 to 20:00. It brings what the other depot requests, then what that depot has a filter or a higher priority for (E, Q and Shift+E, as for drones). A gap or a building on the road raises an alert until you fix it.
- **Signs and names:** a Sign post (Base tab, shown once you have wood; 2 wood) holds your own words, and crates, silos and beacons can be named the same way. The names show with the name tags (N keeps them on screen), beacon names also in the travel prompt, and on the world map. Names are saved and shared with a joined player.
- **Waypoint beacons:** unlocked once you have made a power cell and a focus lens (Base tab; 6 iron plate, 2 glass, 4 copper wire), up to 8. Use a beacon to travel to the chosen one (Q picks it). A trip takes 1.5 s, costs 1 power cell per 40 cells from your inventory and has a 20 s cooldown. The destination needs a power link.
- **Mood and decor:** mood runs 0 to 10, starting at 5 and adding up the thoughts on the settler card (well fed +1, hungry -2, slept in a bed +1, in an upgraded home +1, comfortable bed +2, decor near home +1, a liked item by the door +1, festival +3). At 6 or better a settler works 10% faster, at 3 or lower 10% slower; nobody ever leaves over it. The Base tab has (from your first frame) a Lamp post, Bench, Planter and Small fountain; decor within 4 cells of a home adds comfort, and repeats of one kind count 100%, 50%, 25%. The pause menu's colony card shows the average mood.
- **Bonfire and festival:** the Bonfire (Base tab, unlocks with your first iron plate) costs 8 wood and 6 rock. With a bonfire and at least 3 settlers, a festival starts at 18:00 on every 10th day and lasts 3 game hours: settlers leave their machines and gather round the fire. Each one who got there earns a +3 mood thought for 2 days and leaves you a crystal in the crash pod. Use the bonfire during a festival to send everyone back to their routine (no rewards).
- **Wishes:** up to 3 settlers at a time ask for one small thing, shown as a pink heart over them and "Wish:" on their card: a bench, lamp post, planter or small fountain by their home, or a crate anywhere in the colony. Build it and they say thank you (a bubble and a toast) and get a +1 or +2 mood thought for 2 days. A wish nobody grants lapses after 3 days with no penalty, and each wish is asked for once per settler.
- **Luminant Harts:** 2 to 4 two-headed deer live alone in the jungle, far from the crash site. They graze by day and rest at night. Walk up slowly and one turns curious; run at it (within 4 cells) and it gallops off, then walks home. Use it while calm to greet it; if you carry biomass you offer 1, once a day. After 3 offerings it no longer runs from your colony. Trust is saved.
- **Bulletin board:** the wooden board beside the crash pod posts 3 tasks every morning (easy, medium, stretch), picked from what the colony can do already. Progress counts from the moment a task is posted. Claim rewards at the board; an unclaimed task stays for 2 days (its own day and the next). Claiming on 3 days in a row adds a bonus crystal (again on day 6, 9 and so on). Missing a day only resets the streak.
- **Signal spire:** the goal building (Colony tab, unlocks with your first circuit; only one). Feed it frames, circuits, hull panels, power cells, lenses and isotope pellets; it then charges for 2 game days at 20 power and sends the signal, which makes a visitor arrive every day. Play continues.
- **Trade pad:** once the signal is sent, a 4x4 pad (Base group; 4 frames, 6 hull panels, 4 circuits; only one) brings a trade ship every second day from 08:00 to 20:00 with 3 or 4 offers and one thing found nowhere else: a prism crystal (amber and azure in one), an orbital chart (click it in your bag to put the nearest unopened site on the map) or a recall flare (click it to return to the crash pod). Use the pad, move with up and down, accept with use. One offer fits faster drones for good.
- **Balance check:** `godot --headless --path . res://tests/production_sim.tscn --fixed-fps 60` runs the production simulation (see `docs/plan-production.md`, section 10).

The colonist, ores and trees are rendered in Blender; terrain and buildings are still placeholder, painted in code.

## 3D models

See the [meadow kit](docs/art-direction/meadow/) for ground-cover dimensions, triangle counts and previews.

The game is moving to 3D (`docs/plan-3d-port.md`). `tools/blender/export_glb.py` turns the same generators
into glTF models under `assets/models/`, headless, with no Blender install:

```
python -m venv /tmp/venv && /tmp/venv/bin/pip install bpy pillow numpy
/tmp/venv/bin/python tools/blender/export_glb.py --asset meadow          # ground cover, stones and the shoreline kit
/tmp/venv/bin/python tools/blender/export_glb.py --asset pods            # three intro states and the matching gameplay pod
/tmp/venv/bin/python tools/blender/export_glb.py --asset copper          # one asset
/tmp/venv/bin/python tools/blender/export_glb.py --asset deposits        # or trees, buildings, colonist, all
```

- Run the exporter with `--asset minerals` for the 12 [faceted deposits](docs/art-direction/deposits/).
  Each uses one vertex-coloured mesh. Keep its `.glb.import` so Godot runs `import_mineral.gd`.
- Plants and trees: Cycles bakes colour + normal (and ambient occlusion for plants) into one atlas per
  model and decimates it (about 3 minutes per asset). Tree crowns are alpha leaf cards (`foliage.py`); every tree
  also has a `_lod` model. The sprite scene's soil mound and grass are not exported: the terrain draws soil rings.
- Rebuild far meshes from the current near GLBs with `powershell -NoProfile -File tools/local-compute.ps1 -Label lods -Exe blender -ArgList "-b -P tools/blender/export_glb.py -- --asset lods"`.
  For wind-driven palms use `-ArgList "-b -P tools/blender/meadow_palms.py -- --lod-only"` instead.
  Compare `tests/perf_report.tscn` with `-- seed=42 meadow=1 frames=90` and the same options plus `far=1`.
- Buildings and the drone (`building_models.py`) are original low-poly models. Part names carry hints: `anim_*`
  nodes are rotated by the game, `lamp_*` empties get an OmniLight3D, `emit_*` materials glow.
  See the [machine palette](docs/art-direction/machines/) for shared finishes and bevel sizes.
- The colonist has `idle`, `walk` and `mine` animations, the pick as nodes `pick_*`, and recolour slots named
  `tint_suit__*`, `tint_visor__*`, `tint_accent__*` that `ModelLoader.tint_colonist` multiplies per preset.
- Model paths: `Items.model_path()`, `Buildings.DEFS[id].model`, `Buildings.DRONE_MODEL`, `Characters.MODEL`.
  Load with `ModelLoader.instance(path)` (fixes leaf alpha). Contact sheets:
  `xvfb-run -a godot --rendering-driver opengl3 --path . res://tests/model_sheet.tscn -- out=/tmp/s.png group=deposits|trees|buildings|colonist`. Screenshot args for the colony: `demo=1 settlers=2` (a habitat with two settlers; `elapsed=330` for the evening with lit windows; add `home=cottage|lodge`, `bed=1`, `face=1` for the home tiers), `demo=1 settlers=4 work=1` (the Work panel) and `demo=1 spire=0.6` (the Signal spire charged 60%, `spire=1` for signal sent).

## Colonist art

`tools/blender/colonist_sprites.py` builds the space-suited colonist from primitives and renders it
from the game camera: 8 directions, an idle frame and an 8-frame walk cycle. Suit, visor and trim are
rendered in grey and recolored in game from a mask sheet, so every preset (and later custom colors)
uses the same art. To re-render, open Blender and in the Python console run:

```
g = {}; exec(open(r"<repo>/tools/blender/colonist_sprites.py").read(), g)
g["build"]()
for d in range(8): g["render_direction"](d, r"<out>/frames")
```

then pack the frames into `assets/characters/colonist_color.png` and `colonist_mask.png`
(9 columns x 8 rows of 256 px cells, rows = directions) with `tools/blender/pack_sheets.py`.

## Resources

Each region has its own deposits (3 rendered variants each):

| Region | Deposits (item) |
|---|---|
| Red plains | rock, iron, copper, titanium (further out) |
| Jungle | coal, bauxite, jungle plant (biomass), jungle tree (wood) |
| Golden highlands | crystal, sulfur, gold, uranium (far out, glows), golden tree (wood) |
| Shores | salt, lithium, palm tree (wood) |

Every deposit except a tree is **poor**, **normal** or **rich** (about 25 / 55 / 20%, fixed by the
world seed): a drill on it works at 0.5x, 1x or 2x. Vein zones have their own purity, which the vein
extractor uses. Rich finds are commoner in the highlands and in veins, and iron near the crash pod is
never poor. The name tag, zone tag and building card show it. Saves from before purity stay normal.

About 1 in 20 rocks and ores is a **sparkling vein**, also fixed by the world seed: every hit by hand drops 2
items instead of 1. A drill on it gets no bonus.

3 to 8 **geothermal vents** steam on the highlands, far from the crash pod, also fixed by the world seed. A
**geothermal tap** (Power tab) stands only on a vent and makes 4 power day and night in any weather. A **hot
spring** (Power tab) goes within 4 cells of a vent: settlers within 3 cells of it get a +2 mood thought, and you
can sit in it. A vent you walk close to gets a pin on the maps and a line on the Colony log's Vents tab. Saves
from before vents existed have none on their map; start a new colony to get them.

**Points of interest:** 6 to 10 sites lie at least 40 cells from the crash pod: wrecked pods, old survey stations,
ruin rings and glowing grottos, fixed by the world seed. Come within 12 cells and the site appears on the minimap and
world map (violet square, grey once searched). Face it and press use once for a rare reward and a story fragment:
2 circuits, a focus lens, an azure crystal or 8 crystal. Nothing there is hostile, and nothing can be built on a site.

**Drill tiers:** face a drill and press Q. **Mk2** (2 circuits, 1 frame) mines 50% faster and draws 4
power; **Mk3** (4 circuits, 2 frames, 1 power cell) mines twice as fast as a Drill and draws 6. The
upgrade keeps the stored ore, takes parts from you and then storage, and removing the drill
returns them.

**Drone hub Mk2:** upgrade a placed hub (12 iron plates, 3 circuits). Its build card shows once
you have made a circuit. It flies 5 drones that carry 15 each, draws 4
power, and keeps every machine with a recipe within 10 tiles stocked from crates, silos and the pod: one batch on top of a
half-full buffer (Q on the hub: 1, 2 or 3 batches). Scarce inputs are split evenly between machines, and low priority storage
is emptied first. Face a machine or the hub to read what is missing.

`tools/blender/resource_sprites.py` builds them procedurally (fractured boulders, mineral crusts,
crystal clusters, leaf-by-leaf trees) and renders them with the colonist's camera and lights:

```
g = {}; exec(open(r"<repo>/tools/blender/resource_sprites.py").read(), g)
g["setup"]()
for v in range(3):
    for k in g["DEPOSIT_TYPES"] + g["TREE_TYPES"]: g["render_one"](k, v, r"<out>/frames")
```

then `python tools/blender/pack_resources.py <out>/frames assets/resources` (needs Pillow and NumPy) writes
`deposits.png` (13 x 3 cells of 448x512, rendered at 2x with a baked soil and grass mound) and
`trees.png` (3 x 3 cells of 448x640). In game deposits are drawn at 0.2x and trees at 0.4x, so both
match the colonist's scale and stay crisp when zoomed in. Resources are placed in organic clusters
(see `docs/plan-organic-map.md`).

## Tests

Import once with `godot --headless --path . --import` on a fresh checkout. The runner uses a separate test save directory.

```
godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60
```

## Windows build

`export_presets.cfg` has a "Windows Desktop" preset (Forward+, pck embedded, starts fullscreen). With the 4.8.0 export
templates installed: `godot --headless --path . --export-release "Windows Desktop" export/MossfallColony.exe`.
Do not commit `export/`.

## Versions and playtest builds

The version lives in the `VERSION` file and shows small on the main menu and the pause menu (`GameVersion.text()`, e.g. `v0.0.1`).

| Version | Meaning |
| --- | --- |
| `0.0.x` | One per playtest build. Testers report bugs against this number. Saves may break between builds |
| `0.1.0` | The playable MVP (end to end) |
| `1.0.0` | Old saves are guaranteed to load. Until then a breaking save change bumps `SaveSystem.FORMAT` |

Cut a playtest build (owner only, after the owner says it is ready): double-click `release.cmd` in the repo root, or run `powershell -NoProfile -File tools/release.ps1`. It waits for open PRs (drafts and the changelog PR aside; `-NoWait` skips this) and for the tests on `main` to pass, then does the steps below.

1. Dispatch #1: run `release.yml` (**Release (manual playtest build)** in Actions, Run workflow). release-please opens or updates a release PR that bumps `VERSION` and `.release-please-manifest.json` to the next version (a feat raises the minor number, a fix the patch number) and lists the feat/fix/perf commits in `RELEASE_NOTES.md`.
2. Merge that PR. Dispatch #2: run the workflow again. It tags `vX.Y.Z`, creates the GitHub Release, exports the Windows Desktop and macOS presets with Godot 4.8 and attaches `mossfall-colony-vX.Y.Z-windows.zip` plus `-macos-apple-silicon.zip` and `-macos-intel.zip`. The Mac app is not signed by Apple: on first start, allow it under System Settings, Privacy & Security.

`CHANGELOG.md` is written only by `changelog.yml`; release-please never touches it.
