# Settler animations

The colonist, elf, dwarf, orc and minotaur under `assets/models/characters/` use
the same 22-bone rig. Play a loop with `AnimationPlayer.play(clip, 0.2)` and
leave root motion off. The ground-centred `footprint` faces +Z in Godot.

| Clip | Seconds | Pose and placement |
| --- | ---: | --- |
| `idle_a` | 4 | Look around and shift weight. |
| `idle_b` | 3.5 | Check the right cuff. |
| `sleep` | 4 | Lie back with bent knees. Leave room behind the heels for the head and pack. |
| `eat` | 2.5 | Lift a bite from the left palm to the mouth with the right hand. |
| `garden` | 3 | Crouch and press soil in front of the boots. |
| `carry` | 2.4 | Brace a box in both arms while standing. Use the existing walk for travel. |
| `sit` | 3 | Place the footprint 0.64 m ahead of the bench centre, facing the same way. |
| `wave` | 2 | Greet with the right hand. |
| `cheer` | 1.8 | Dip and raise both fists. |

Props stay separate from the rig. For a box, use the midpoint of
`anim_glove_l` and `anim_glove_r` in skeleton space. Place the base of
`buildings/crate.glb` 0.13 m below that point at 0.45 scale, inheriting the
skeleton's orientation and species scale. The palms stay 0.60 m apart in
that space. The right hand also carries `socket_hand_tool`.
