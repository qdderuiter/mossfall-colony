# Icon and logo

The game's mark is the **terrarium world** (`c-terrarium-world.svg`): Venus and its cloud bands below, a living colony under glass above. `c-terrarium-world-small.svg` is the same mark with less detail, for 24 px and below.

![The three concepts at 256, 32 and 16 px](concepts.png)

`tools/branding/render_brand.gd` renders `assets/branding/` (window icon, Windows `.ico`, boot splash) from these sources. To switch to another concept, run it and import again:

```
godot --path . --script res://tools/branding/render_brand.gd -- icon=docs/art-direction/branding/b-visor.svg
godot --headless --path . --import
```
