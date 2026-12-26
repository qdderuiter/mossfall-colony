# Saddled and ridden Luminant Hart (#486)

The Hart stands on 1 × 2 cells (1.47 × 2.94 m), about 5.0 m to the crystal tips.
Both muzzles face Blender −Y (Godot +Z). Keep the four hooves at ground level,
two long necks, two branching crowns and one short tail from [#456](../456.jpg).
At zoom 1.25 the helmet should read between the necks and the orange hem should
separate the blanket from the luminous flanks.

Use the coat colours from [hart_model.py](../../../../tools/blender/hart_model.py).
INK #15182B, NAVY #243056, BLUE #425784 and PETROL #38778B grade into MIST
#829EC2, SILVER #BBCFEA, PEARL #E3ECFF and WHITE #FFFFFF. Keep the cyan tracery,
translucent teal antlers and violet tips. Colony finishes follow
[building_models.py](../../../../tools/blender/building_models.py).
Gear sizes are approximate metres. Keep visible edges and straps at least 0.04 m thick.

## hart_saddle

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Scooped hide seat behind shoulders | Primary | #7D5438 over #5C3B26 | 0.65 wide × 0.85 long | Sides, three-quarter, top |
| Pommel and raised rear cantle | Secondary | CHARCOAL frame, BRUSHED plates | 0.48 × 0.10 × 0.12 each | Sides, back, three-quarter, top |
| Two lateral tie straps | Accent | ORANGE | 0.07 × 0.30 each | Sides, three-quarter |
| Harness clasp at front of seat | Accent | CYAN in CHARCOAL | 0.10 × 0.06 × 0.04 | Game, front three-quarter |

## hart_bridle

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Two fitted headstalls below antler roots | Primary | CHARCOAL with #5C3B26 | 0.06 straps | Front, sides, game, three-quarter, top |
| One browband per head above eyes | Secondary | #7D5438 | 0.38 × 0.06 each | Front, game, three-quarter, top |
| One noseband per muzzle above nostrils | Secondary | CHARCOAL with #7D5438 | 0.30 across × 0.07 each | Front, sides, game, three-quarter, top |
| Two cheek rings per head | Accent | BRUSHED | 0.14 diameter, 0.04 rim | Sides, game, three-quarter |
| Two reins from inner rings to matching gloves | Primary | #5C3B26, CHARCOAL grips | 0.05 thick, about 1.8 long each | Game, sides, three-quarter, top |

## hart_stirrups

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Two hangers outside blanket | Secondary | CHARCOAL | 0.08 wide × 0.55 drop | Sides, three-quarter |
| Two wide closed loops with flat treads | Primary | BRUSHED, CHARCOAL tread | 0.25 wide × 0.21 high, 0.05 rim | Sides, front, three-quarter |

## hart_blanket

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| One folded quilt with two flank panels | Primary | IVORY, sage-ochre #C9BA9B | 1.20 long, 0.60 drop per side | Game, sides, back, three-quarter, top |
| Broad quilt diamonds | Secondary | #C9BA9B | 0.20 across | Sides, three-quarter |
| Continuous stitched outer hem | Accent | ORANGE | 0.08 wide | Game, sides, back, three-quarter, top |

Leave the glowing shoulder and rump stripes exposed beyond both ends of the cloth.

## Mounted colonist

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| One upright rider astride seat | Primary | IVORY suit, CHARCOAL joints, ORANGE trim | 1.65 standing, about 0.95 seated above saddle | All |
| Forward helmet and visor | Primary | IVORY shell, CYAN glass | 0.45 across | Helmet in all, visor from front and sides |
| Bent arms with hands forward | Secondary | IVORY sleeves, CHARCOAL gloves | 0.15 per glove | Game, sides, three-quarter, top |
| Bent knees with heels down in loops | Secondary | IVORY legs, CHARCOAL boots | 0.27 boot length | Sides, three-quarter, front |

## Attachment and motion

Use the rest pivots in [hart_motion.py](../../../../tools/blender/hart_motion.py).
Coordinates below are Blender world metres in the rest pose. Right is negative X.

- Centre the blanket on the back near (0, 0.10, 2.67). Fit the seat above it,
  with the rider's pelvis near (0, 0.10, 2.90). Both follow `anim_body` at
  (0, 0, 2.20). Treat the seat as a local attachment point on that bone.
- Hang the stirrups from the saddle. Keep each boot sole on its tread through
  walk and gallop. Keep the cloth clear of the upper legs and `anim_tail`.
- Fit the right headstall to `anim_head_r` at (−0.93, −1.32, 3.94) and the left
  to `anim_head_l` at (+0.93, −1.32, 3.94). Leave ears free to pivot.
  Let each rein bow independently between cheek and glove as the corresponding
  `anim_neck_*` and `anim_nape_*` turn. Keep both lines clear of the throat ruffs.

## Views

Orthographic on flat light grey with soft contact shadows. Use the table above
first and the game view second when details differ.

| File | Camera and arrangement |
| --- | --- |
| [Game](game.png) | 48° down, facing the rider from the front |
| [Elevations](elevations.png) | Level, front, right side facing right, back, left side facing left in four equal slots |
| [Three-quarter](three-quarter.png) | 48° down, front-right then back-left in two equal slots |
| [Top](top.png) | 90° down, muzzles at bottom |
| [Scale](scale.png) | 48° down, standing colonist (1.65 m) and silo (2.52 m diameter × 3.00 m high) left of mount |

## Provenance

Generated with OpenAI's built-in ImageGen tool. The tool did not report a
model version. The first prompt used [#456](../456.jpg) for anatomy and coat,
[#335](../335/scale.png) for the colonist and silo, and the
[house style](../../reference.png) for materials and light. The new game view
started from those references alone. Each subsequent view used it as an anchor.

| View | Attempts | Prompt and revisions |
| --- | ---: | --- |
| Game | 1 | Raise the camera above the front pose in #456. Keep the rider behind the necks with boots outside the shoulders. |
| Elevations | 3 | Turn the mount through four level views. Restore both bridles in profile, then put the boots inside the steel loops. |
| Three-quarter | 3 | Use the elevations for the opposite diagonals. Raise the camera, then separate the front view's reins. |
| Top | 3 | Use the diagonal pair for the overhead pose. Sweep the crowns back, then shorten the tips to helmet level. |
| Scale | 2 | Place the mounted Hart beside the colonist and silo from #335. Enlarge the standing colonist and widen the silo. |

## Known mockup differences

- The game and scale views hide the rider's legs behind the shoulders except
  for the boots. The profiles show the seat and leg position more clearly.
- The front elevation retains a downward angle. The profiles stagger the heads
  and overlap the far legs. The stirrup loops turn toward the viewer in profile.
- The back-left three-quarter view extends slightly lower than the front-right.
  Some reins appear to meet outer rings or overlap the other bridle. Route each
  rein independently to its inner ring as shown in the game view.
- The cantle reads as brown leather in several views. Metal plates, charcoal
  hangers and orange ties are clearest only in parts of the set. Use the table
  for finishes and counts. The overhead crowns have more branches than in game.
- Camera angles and relative sizes are approximate. The standing helmet looks
  larger than the rider's in the lineup. Use the dimensions above for scale.

## Accepted deviations (owner)
