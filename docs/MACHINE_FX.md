# Machine effects

Exhaust, dust, sparks, hits and skate marks, drawn to match HAZE INK. Flat tones and hard edges, no see-through glow. Dust can be made see-through in the menu, but solid is the default. They change nothing about driving.

## What you see and why

| When | What |
|---|---|
| Throttle | A flame from every nozzle, in the racer's own glow colour |
| Boost | The flame lights with a cough of gas, stretches and shows shock rings |
| Skating on ground | Dust by distance travelled, and scuffed marks that wear away |
| Drifting | More dust, fanned to the outside of the slide, and wider marks |
| Braking | Dust thrown ahead |
| Skating on kit steel | Sparks instead of dust, no marks |
| Scraping a wall | Sparks along the wall. Rock also powders, steel does not |
| Crash, shove or blade hit | A drawn star for a few frames, sparks, bits of plate |
| Hard landing | A skirt of dust along the ground, bigger for heavier machines |
| Jets close to the ground | Dust blown outward underneath |
| Side thrust | A blast on the opposite side |

Dust takes its colour from the road in the current palette, or from the concrete if that is what the racer is on.

**Each machine burns differently.** C has one long needle. A has a matched pair. B has short square flames and leaves soot.

## Adjusting them in the game

**Esc → Visuals → Machine effects** has a switch for each effect and sliders under it, in races and in the lab. Effects freeze while a menu is open, so pause at a messy moment and adjust what is on screen. Two things only show once you drive on: raising an amount above what it was when the dust was thrown, and **Extra when sliding**.

100% is the original strength. The defaults for dust are lower. **Save settings as default** at the top of the tab writes everything to `tuning/visuals.cfg`, ready to commit. **Undo unsaved effects** goes back to the last save and **Reset effects** to the values in the code.

Most dust on screen is raised by rivals ahead of you, so **From rivals** and **Clear distance** matter more than they sound.

**Speed lines** (`scripts/fx/speed_lines.gd`) are drawn at the edge of the view and start at a share of each machine's own top speed. They keep growing past it with **Speed follows velocity** on. See [speed feel](SPEED_FEEL.md), which also covers the ragged orange flame of burning armor.

To add a setting, add a row to `FIELDS` in `scripts/fx/fx_settings.gd` and read it in `MachineFx.apply_settings()`. The menu and saving follow by themselves.

## Where to change things in code

| To change | Edit |
|---|---|
| One machine's flame size, shape, soot or dust | **Esc → Visuals → Racer motion & IK → Flames, soot & dust** |
| Defaults and ranges of the sliders | `scripts/fx/fx_settings.gd` |
| How big or busy one event is | its function in `machine_fx.gd`: `scrape`, `crash`, `hit`, `land`, `blast` |
| How something is drawn | `shaders/fx/`: `exhaust`, `puff`, `spark`, `star`, `track` |

Set off an effect from anywhere with `MachineFx.of(self).hit(...)` and the like.

## Rules

- Dust shrinks away near the camera (from 19 m by default). It must never hide the road.
- Impacts last under a fifth of a second. Trails stay low.
- Colour identifies the racer. Dust identifies the ground. Orange means metal on metal.

## How it works

There are four fixed pools, each one draw call, shared by every racer. A particle is written once when it is born and the graphics card works out the rest from its age, so nothing is created or freed during a race. A full pack costs about the same processor time as the old effects did.

The projected blade is still the temporary bar from the contact experiment. Only its impact uses this system.

## Check

`godot --headless --fixed-fps 60 --path . -- --pack --course=custom_scrapyard_test --test=res://tests/fx_probe.gd`
