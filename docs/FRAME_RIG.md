# Racer models and rig

Light wears concept C (number 13), Heavy wears concept B (number 44). Both are greyboxes
ready for detailing. They share one rig, posed entirely by code: no armature, no weights,
no keyframes. It changes how a racer looks and nothing about how it drives.

## Try it

- **Bench:** open `scenes/rig_lab.tscn`, press F6. F swaps frames. Other keys are on screen.
- **In a race:** J shove, K kick, L spin, aimed at the nearest racer within 9 m. Looks only.

## Where to change things

| To change | Edit |
|---|---|
| Poses, colours, how heavy each machine moves | `scripts/racer/rig/rig_frames.gd` |
| Timing and motion of a shove, kick or spin | `scripts/racer/rig/rig_moves.gd` |
| How the parts follow the targets | `scripts/racer/racer_model.gd` |
| The models | `art/source/frame_c.blend`, `art/source/frame_b.blend` |

## Detailing a model

1. Open the .blend. Replace or refine the mesh inside any object (Edit Mode).
2. Run `tools/blender/export_frame.py` from Blender's Scripting tab. It lists broken rules.
3. Back in Godot, the model reimports. Press F6 on the bench.

Rules the rig relies on:

1. Each moving part is one object with its **origin at the joint**. Keep its name.
2. Rotation zero, scale one (Ctrl+A).
3. Detail goes on as child objects of the part it is bolted to. Name them anything unique.
4. One material per object: `shell metal dark trim suit stripe glow`. Rivals are recoloured
   through `trim` and `glow`, so keep some of both visible from behind.

Move an origin and the limb lengths update by themselves. Colours in game come from
`rig_frames.gd`, not from Blender. Image textures are not supported yet: `StyleDirector`
and the toon shader only use flat colours.

Parts only one machine has: `engine`, `nozzle`, `shock_coil_*` (C) and `pod_*`, `nozzle_*` (B).
`fin_*` are the airbrakes, tail fins on C and shoulder plates on B.

`tools/blender/build_frames.py` made the greyboxes. It refuses to overwrite an existing
.blend unless given `--force`.

## Hooking up gameplay later

`RigMoves.struck(move, side, world_point)` fires on the tick a limb is fully extended.
Nothing listens to it today.

## Findings

- At top speed the racer is small in the chase camera, so moves are hard to read. Judge
  detail and move size from there, not from the bench.
- Pilots' legs are shorter than the machines'. Stirrups slide on struts to cover the gap.

## Check

`godot --headless --fixed-fps 60 --path . -- --test=res://tests/rig_probe.gd`
