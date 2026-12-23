# Machine effects

Exhaust, dust, sparks, hits and skate marks, drawn to match HAZE INK. Flat tones and hard edges, no see-through glow. They change nothing about driving.

## What you see and why

| When | What |
|---|---|
| Throttle | A flame from every nozzle, in the racer's own glow colour |
| Boost | The flame lights with a cough of gas, stretches and shows shock rings |
| Skating on ground | Dust by distance travelled, and scuffed marks that wear away in 3.5 s |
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

## Where to change things

| To change | Edit |
|---|---|
| One machine's flame size, shape, soot or dust | `flame`, `flame_boost`, `flame_square`, `soot`, `dust` in `scripts/racer/rig/rig_frames.gd` |
| All dust, sparks or tracks, up or down | `DUST`, `SPARKS`, `TRACKS` at the top of `scripts/fx/machine_fx.gd` |
| How big or busy one event is | its function in `machine_fx.gd`: `scrape`, `crash`, `hit`, `land`, `blast` |
| How something is drawn | `shaders/fx/`: `exhaust`, `puff`, `spark`, `star`, `track` |

Set off an effect from anywhere with `MachineFx.of(self).hit(...)` and the like.

## Rules

- Dust shrinks away within 19 m of the camera and is gone at 7 m. It must never hide the road.
- Impacts last under a fifth of a second. Trails stay low.
- Colour identifies the racer. Dust identifies the ground. Orange means metal on metal.

## How it works

There are four fixed pools, each one draw call, shared by every racer. A particle is written once when it is born and the graphics card works out the rest from its age, so nothing is created or freed during a race. A full pack costs about the same processor time as the old effects did.

The projected blade is still the temporary bar from the contact experiment. Only its impact uses this system.

## Check

`godot --headless --fixed-fps 60 --path . -- --pack --course=custom_scrapyard_test --test=res://tests/fx_probe.gd`
