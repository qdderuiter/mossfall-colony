# Survey map case (#476)

The crash pod threw this portable case into the meadow. At zoom 1.25 the orange belt
and cyan pulse should help players spot it among grass clumps by day and at night.

The complete case spans about 0.60 × 0.48 cells (0.88 × 0.70 m) and stands 0.48 m tall.
Centre the origin on the footprint at Z = 0. All four feet sit flat there. The handle
faces Blender -Y (Godot +Z). The case's right flank appears on the viewer's left in
the game and top views. Keep every detail at least 0.04 m thick.

| Part | Tier | Colour | Approximate size (m) | Views |
| --- | --- | --- | --- | --- |
| Bevelled shell and closed lid | Primary | IVORY | 0.76 × 0.66 × 0.34 | All |
| Four shock-absorbing skid feet | Secondary | CHARCOAL | 0.14 × 0.14 × 0.08 each | Game, elevations, three-quarter, scale |
| Four wraparound corner guards | Secondary | CHARCOAL | 0.12 × 0.12 × 0.36 each | All |
| One horizontal belt at mid-body | Accent | ORANGE | 0.07 high, centred at Z = 0.21 | Game, elevations, three-quarter, scale |
| Two front safety latches | Accent | ORANGE | 0.08 × 0.04 × 0.15 each | Game, front, front-right, scale |
| Recessed folding front grip between latches | Secondary | BRUSHED, CHARCOAL recess | 0.28 span, 0.04 grip | Game, front, front-right, scale |
| Clipped map tube with compass end cap along right flank | Secondary | BRUSHED, CHARCOAL clips | 0.10 diameter × 0.42 long | Game, front, right, back, front-right, top, scale |
| Raised central telemetry bezel | Secondary | CHARCOAL | 0.32 diameter × 0.08 | All |
| Recessed locator lens | Accent | CYAN | 0.22 diameter × 0.05 | Game, three-quarter, top, scale |
| Two open guard rails flanking lens | Accent | ORANGE, CHARCOAL mounts | 0.30 long, 0.04 section, top at Z = 0.48 | All |
| Short whip folded along rear lid edge | Secondary | CHARCOAL | 0.26 long, 0.04 diameter | Game, back, three-quarter, top, scale |

## Runtime hookups

Name the emissive lens `emit_beacon` and centre the light anchor `lamp_beacon`
just above it. Pulse both together while the case awaits discovery. Keep the centre
of the lens clear of the cage. The stills show the bright phase.

## Views

| File | Camera and composition requested | Attempts |
| --- | --- | --- |
| [Game](game.png) | Orthographic 48° down, handle toward viewer | 1 |
| [Elevations](elevations.png) | Level 0°, front, right, back, left in equal slots on one baseline | 3 |
| [Three-quarter](three-quarter.png) | 48° down, front-right then back-left at the same scale | 1 |
| [Top](top.png) | 90° down, handle edge at bottom | 2 |
| [Scale](scale.png) | 48° down, silo (2.52 m diameter × 3.00 m), colonist (1.65 m), case | 3 |

## Provenance

Generated with the built-in OpenAI image generator as the owner-approved fallback
for Nano Banana. All prompts used [the colony](../../reference.png) and
[the observatory](../334/game.png) for style. The game view anchored every later
view. The scale prompt also used [the shipped comparison](../335/scale.png).

The shared brief called for the closed case above in matte, bevelled low-poly
forms on plain light grey with only a soft contact shadow. Keep the cyan lens
clear between two orange rails. Omit terrain, labels, outlines and weathering.
Corrections levelled the elevations and restored the rear tube cap, hid the
front wall in plan and reduced the case beside the colonist.

## Known mockup differences

- The elevations show a little lid surface. The front and back extend slightly
  into the next slots. The tube-side antenna belongs at the rear (screen left).
- The three-quarter views favour the broad faces over a precise 45° turn.
  The tube remains visible along the far edge in the back-left view.
- The tube and folded whip look longer and the lens smaller than the table
  specifies. The compass sits under a plain end cap.
- The scale image redraws the shipped references. The case spans about 40% of
  the silo base instead of 35% (0.88 / 2.52). Use the dimensions above for modelling.

## Accepted deviations (owner)
