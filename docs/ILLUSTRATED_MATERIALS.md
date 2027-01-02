# Illustrated materials

## Try a race

In **Visuals**, select **Haze Ink** and enable **Illustrated materials**. Compare the same spot with the switch off. The preview replaces the shared road and sand material, selected industrial kit surfaces and tagged frame parts. Frame and hull paint colors still come from the source. Ghosts, lamps, booster effects, track edge lights and custom shaders keep their existing treatment. Prototype restores the original assignments. Neither preview edits the course.

Choose **Hand Drawn** and try **Surface ink mix** around 0.65. The slider blends the palette ink with a dark tint sampled from the nearer opaque surface at each edge. This uses the lit screen color, so fog and lighting influence the tint. Zero restores the depth-only pass and avoids the extra screen copy. The slider and the materials switch work independently. Start with both off for a baseline.

At Dry Dock, compare all four combinations in the sluice shadow and at the bright ship exit. Check whether a rival's limbs separate from the hull, the next route is obvious, and the rail is legible behind hot exhaust. Check frame time with the pack in view. The materials add per-pixel lighting, and the screen copy can be expensive on integrated graphics.

## Author a prop

Open `res://scenes/illustrated_materials.tscn` and press F6 to see each material on flat and rounded surfaces. Drag a preset from `res://materials/illustrated/` onto **Material Override** for a single finish. For meshes with several finishes, leave that field empty and use **Surface Material Override** per surface. A direct assignment stays visible even with the preview off.

| Preset | Use |
| --- | --- |
| pavement | Warm, light running surface |
| concrete | Cooler walls, bridge piers and barriers |
| structural_steel | Dark girders, crane trusses and rails |
| painted_steel | Weathered hull plates and painted machinery |
| safety_paint | Small, high-visibility route accents |
| lacquer | Glossy armor and racing stripes |
| alloy | Exposed joints and polished edges |
| machinery | Recesses, vents and dark mechanical parts |
| suit | Flexible matte sections |
| stone_ground | Broken cool grey tones for exposed ground |
| dirt | Earth and ochre patches for shoulders |
| rusty_steel | Oxidized orange plating with dark streaks |
| damaged_steel | Dark pitting, exposed metal and corrosion |
| scratched_steel | Bright hairline wear across cooler steel |
| stained_concrete | Rust and green runoff on dock walls |

These six presets use world-space texture projection for static scenery. **Pigment** controls the strength of the **Patina** and **Runoff** colors. **Scratches** exposes the glint color. Keep **Wear** above zero to enable these effects. **Fade M** controls where detail disappears. Existing clean finishes keep the original shading. Duplicate a preset before tuning it for a single asset.

Duplicate a preset before changing one prop. Editing the original changes every user of that resource. **Paint** sets the main color. **Shadow** sets an additive color floor and **Ambient Fill** controls the environment contribution. **Highlight** controls the hard reflection and **Rim** the silhouette accent. Use the same light as the rest of the scene when judging these values.

The first five presets share `grain.tres`. **Wear** sets the stain strength, **Repeat M** its world scale and **Fade M** the distance by which it disappears. The projection needs no UVs and can show seams on curved surfaces. Keep Wear at zero on moving props so they never slide through the texture. The last four presets already do this.

## Regression checks

Run from the project root.

```sh
godot --headless --fixed-fps 60 --path . -- --test=res://tests/illustrated_probe.gd
godot --headless --fixed-fps 60 --path . -- --test=res://tests/ink_probe.gd
```

These tests check material selection, live updates, preservation of effects and switching the screen read off. Judge final colors, aliasing and GPU cost in a rendered race.

## Capture a development race

Press **F10** to save the viewport or **Shift+F10** to hide the race HUD for one capture. **F11** toggles the HUD until you switch it back or reload. PNG files go to `user://shots`. Godot prints the absolute filename in Output. In the editor, use **Project → Open User Data Folder** and open **shots**.

Use **F12** to pause the race. Leave the camera alone for a gameplay reference, or use the mouse to look around, WASD to fly, Q/E to descend or rise, Shift for faster movement and the wheel to zoom. Press **F12** or **Esc** to restore the chase camera and resume. Shader time can still advance while simulation is paused. Close development panels before using these shortcuts. They are disabled in the campaign.
