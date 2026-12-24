# Racer models and rig

Light wears concept C (13), Medium wears concept A (07), Heavy wears concept B (44). All are
greyboxes ready for detailing. They share one rig, posed entirely by code: no armature, no weights,
no keyframes. The rig poses the machine; RacerMech owns movement. In Contextual melee mode a paid shove resolves at the rig’s strike event.

## Try it

- **Bench:** open `scenes/rig_lab.tscn`, press F6. F steps through the machines. Other keys are on screen.
- **In a race:** J shove, K kick, L spin are presentation-only previews in Physical/Enhanced modes. Contextual melee mode disables these debug keys; Circle/F selects a nearby rival and uses a real paid shove.

## Where to change things

| To change | Edit |
|---|---|
| Poses, springs, IK joints, flames, colours | In the game: **Esc → Visuals → Racer motion & IK** |
| The factory values behind those sliders | `scripts/racer/rig/rig_frames.gd` |
| Which sliders exist, their ranges and notes | `scripts/racer/rig/rig_settings.gd` |
| Timing and motion of a shove, kick or spin | `scripts/racer/rig/rig_moves.gd` |
| How the parts follow the targets | `scripts/racer/racer_model.gd` |
| The models | `frame_a.blend`, `frame_b.blend`, `frame_c.blend` in `art/source/` |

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
the Racer motion & IK panel, not from Blender. Image textures are not supported yet: `StyleDirector`
and the toon shader only use flat colours.

Optional parts. The rig drives whichever a machine has:

| Part | Where it rides | Used by |
|---|---|---|
| `engine` | chest, single | C |
| `engine_L/R` | chest, tilt apart in turns | A |
| `booster_L/R` | chest, tilt apart in turns | B, behind the neck |
| `pod_L/R` | pelvis, tilt apart in turns | B, at the hips |
| `nozzle`, `nozzle_L/R`, `booster_nozzle_L/R` | empties: where flames start | all |
| `fin_L/R` | airbrakes, on the engine or the shoulders | all |
| `shock_coil_L/R` | stretched along the shock | A, C |

`tools/blender/build_frames.py` made the greyboxes. It refuses to overwrite an existing
.blend unless given `--force`.

## Tuning in the game

**Esc → Visuals → Racer motion & IK** works like Frame physics. Pick a machine, pick a category, move a
slider. Unsaved changes are starred and the other two machines' values are shown for comparison.

- **Preview** plays a test over and over while the race is paused: flick, boost, side thrust, brake, hop.
  It shows the machine you are editing, even if you are driving another.
- **Pose** categories hold that pose still. Both hands move together unless you untick the box.
- **View** switches between the chase camera and three close cameras. Judge size from the chase camera.
- **Save machine** writes `tuning/rig_<machine>.cfg`, ready to commit. It wins over `rig_frames.gd`.
  Until a machine is saved it uses the factory values.
- Everything here is looks only, except **Attack duration**, which also changes when a melee hit lands.
- To add a slider, put the number in `rig_frames.gd` and add a row to `rig_settings.gd`. The menu builds itself.

Not sliders: shove, kick and spin timings (`rig_moves.gd`), and the airbrake hinge, which follows the model.

## Loose arms and aiming thrusters

`_follow()` in `racer_model.gd` adds motion on top of the stance. Tune it under **Arms** and
**Thrusters** in the Racer motion & IK panel.

| Machine | Arms | Thrusters |
|---|---|---|
| Light | Long and light: swing the furthest, rock once, settle | One engine that swings like a tail |
| Medium | A sprinter's: inside claw down to the road, outside one up | A pair that snaps over, one just after the other |
| Heavy | Shields: slow, outside one comes up to guard | Swing late. Hip pods turn against the neck pair |

- The chase camera sees out and up. A hand that only moves forward or back hardly shows.
- To judge weight, change arm spring speed and damping first, then the outside hand. The panel says how
  far a spring overshoots. Above about 20% arms start to look like paper, and so does any slow shake.
- It never moves the chest and runs before shoves and strikes, so those still land where they did.
- Rivals over 90 m away (`FOLLOW_RANGE`) hold their last arm and thruster pose.

## Gameplay hook

`RigMoves.struck(move, side, world_point)` fires on the tick a limb is fully extended.
RacerMech listens in Contextual melee mode only for a paid, latched shove target. It validates the strike point against that target’s capsule and clear geometry, then applies reciprocal impulse and disruption. Other previews remain cosmetic.

## Medium's handling is a placeholder

Medium has no numbers of its own yet. It uses Light's factory values from `FrameStats`, not
Light's saved tune. Tune it in the menu and press Save to create `tuning/momentum_medium.cfg`.
Rivals still alternate Light and Heavy (`race_pack.gd`).

## Findings

- At top speed the racer is small in the chase camera, so moves are hard to read. Judge
  detail and move size from there, not from the bench.
- Pilots' legs are shorter than the machines'. Stirrups slide on struts to cover the gap.

## Check

`godot --headless --fixed-fps 60 --path . -- --test=res://tests/rig_probe.gd`
`godot --headless --fixed-fps 60 --path . -- --pack --racers=4 --course=speedway --test=res://tests/rig_settings_probe.gd`
