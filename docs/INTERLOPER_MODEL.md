# Interloper model

The Construction Manager's clearance machine. **Step 1 of 6: joints and proportions.** Shapes are
plain on purpose. It is not in the race yet. The gray stand-in in `scripts/race/interloper_rig.gd`
still fights, and nothing in the encounter has changed.

## Try it

Open `scenes/interloper_lab.tscn`, press F6. Keys 1 to 9 pick a pose, Space plays them in order.
Other keys are on screen.

| Key | Pose | When |
|---|---|---|
| 1 | parked | Roadworks. Before the racers arrive |
| 2 | waking | The blades part and the eye opens |
| 3 | skating | The chase |
| 4 | beside | Turned at the waist, cannon on the player |
| 5 | facing | Legs keep skating, the top turns right round |
| 6 | shutting | Drops to the shoulder spot and closes up |
| 7 | ram | |
| 8 | crashed | Into a wreck. The sign on its back goes to 0 |
| 9 | beaten | |

## Where to change things

| To change | Edit |
|---|---|
| Poses, timing, flames, amount of sparks | `POSES` in `scripts/boss/interloper_model.gd` |
| Colours | `COLORS` in the same file |
| Shapes, by hand | `art/source/interloper.blend`, then run `tools/blender/export_interloper.py` in Blender |
| Shapes, by script | `tools/blender/build_interloper.py -- --force`. This replaces hand edits |
| How sparks look | `shaders/fx/scrape.gdshader` |

Modelling rules are the racers' rules (`docs/FRAME_RIG.md`): one object per moving part with its
origin at the joint, rotation zero, scale one, one material per mesh, no image textures.

## How it moves

- `pelvis` carries the legs. `torso` sits on a slew ring, like an excavator, and can turn all the way round.
- `slide_L/R` run along a rail across the back. Closing up runs them in and racks the engines back.
- `upperarm`, `forearm` and `blade` are two bones and a wrist. Blades follow the slew ring but not the lean, so they stay on the road.
- `*_cyl` and `*_rod` are pistons. They look at each other, whatever the bones do.
- `sign` holds `days_before` and `days_after`. Set `accident` to flip it.
- `driver` is a placeholder behind the eye, hidden.

## Size

About 24 m to the top of the mast and 36 m across with the blades out. Shut, 18 m across.
21,000 triangles in 99 meshes. Racers are 22,000 to 30,000 in 120 to 133.

## Check

`godot --headless --fixed-fps 60 --path . res://scenes/interloper_lab.tscn -- --test=res://tests/interloper_model_probe.gd`
