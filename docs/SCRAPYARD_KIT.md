# Scrapyard kit

For first-pass architecture at racing scale, see the [Macro architecture kit](MACRO_KIT.md). This smaller kit is for detailing, obstacles and assembling local encounters.

32 greybox pieces for the breaker's yard near Trieste (see the [world guide](WORLD.md)). No piece knows what a road is, so the same kit works for a defined track, a branching route or an open 3D space.

![All pieces, width x length x height in metres](scrapyard_kit.jpg)

## Use it

Drag a `.glb` from `art/kits/scrapyard/` into any scene. Collision, in-game materials and palette colours are already attached. In Track Lab courses, put pieces anywhere under the layout root, in groups if you like. They are carried into the race.

Ready-made groups are in `kits/scrapyard/`: `hull_tunnel`, `gantry`, `container_wall`, `overpass`, `crowd_stand`, `pennant_run`. Right-click one and choose Make Local to pull it apart.

**See it running:** Esc, Session, Course, "Scrapyard kit test", or open `courses/scrapyard_test.tscn` and press F6. It uses the kit three ways: a walled straight, a fork, and a stretch you can race over, under or beside. It looks best in the BORA palette.

## Fitting pieces together

- **Turn on snapping in Godot and set it to 4 m.** Containers, bales, walls, scaffolds, trestles and ramps are all 4 m tall or climb 4 m, so everything stacks.
- **A person is about 2.9 m here**, so real objects are about 1.6 times life size.
- Origins sit at bottom centre. Exceptions: `deck` and `ground` have their driving surface at 0, `gantry_magnet` and `cable` hang, `creeper` hangs off any 4 m edge, and `hull_side` starts at the foot of its inner face.
- `hull_side` and `gantry_beam` have no fixed span. Set two hull rows facing each other at any width. Add beams for a wider crane.
- A racer needs 5 m of headroom. One level (4 m) is a wall or a jump. Two levels (8 m) can be raced underneath.

## Settings on a piece

- **Obstacle** tells rivals to steer round it when it stands on a Track Lab road. Already on for solid lumps, off for tunnels and bridges. Pieces off the road or up on a deck are ignored.
- **Hull Paint** picks teal, red, ochre or bone. They are muted because bright colour belongs to racers, hazards and route marks.

Rivals follow one centre line and cannot choose a branch or use the upper deck yet. Put a splitter off centre: with the bow on the centre line they ran into it, and off centre they do not.

## Detailing a piece

1. Open `art/source/scrapyard_kit.blend`. Every piece is a named empty with its parts underneath, laid out on a shelf. Where it stands in the file does not matter.
2. Edit the meshes. One material per object: `steel rust hull paint dark concrete wood cloth mark lamp leaf bark`. Colours in game come from `materials/kit_*.tres`.
3. Collision is the objects ending in `-convcolonly`. Keep them simple and convex. Skates never touch the detail. The exception is `hulk`, which collides exactly as it looks so its deck can be raced on. Add a name to `EXACT` in `scripts/level/kit_import.gd` to do the same for another large piece, then reimport it.
4. Run `tools/blender/export_kit.py` in Blender's Scripting tab. Godot updates every place the piece is used.

**A new piece** is a new empty with meshes under it. Export, and it appears in the folder. Custom properties `obstacle` and `detail` on the empty set its defaults. `detail` pieces stop drawing past 420 m.

**A new kit** is a new file called `art/source/NAME_kit.blend`. The same script exports it to `art/kits/NAME/`.

`build_scrapyard.py` and `build_scrapyard_scenes.py` made the first versions. Both refuse to overwrite your work unless given `--force`.

## Check

`godot --headless --fixed-fps 60 --path . -- --pack --course=custom_scrapyard_test --test=res://tests/kit_probe.gd`
