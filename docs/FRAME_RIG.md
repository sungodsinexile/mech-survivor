# Racer models and rig

Light wears concept C (13), Medium wears concept A (07), Heavy wears concept B (44). Medium is
detailed; Light and Heavy are greyboxes. They share one rig, posed entirely by code: no armature, no weights,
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

`tools/blender/build_medium.py` made the detailed Medium. `tools/blender/build_frames.py` made the greyboxes. It refuses to overwrite an existing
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

## IK optimization comparison

**Esc → AI & Racecraft → Cached / distant blended poses (IK A/B)** compares the
existing full-rate analytic solve with the optimized visual path. It is an opt-in session
setting and is independent of **Distant rival foot IK optimization** (the older
ray sampling switch). Use `--optimized-ik` to start with it enabled, or `--baseline-ik` for the original route.

- Each machine has eight two-link chains: its arms/legs and the pilot's arms/legs.
  The optimized chain stores its last solved root-relative joint/end offsets and
  both hinge rotations. Translating its root does not invalidate the solution.
  Reuse requires the current offset and pole to stay within 2 mm / 0.002 vector
  units of the last **solved** inputs; near pole singularities, solve every tick.
  No cumulative drift from comparing adjacent ticks. A changed target goes through
  a fused analytic solve with a shared hinge axis rather than a second IK system.
- The stance springs still interpolate the authored pose targets every tick.
  This retains steering, boost, thruster articulation, stride, balance and
  suspension tuning. Linkages and pilot grips are rebuilt from current sockets.
- Only rivals beyond 90 m from the active camera can use the distant scheduler.
  On stable terrain/stance it alternates complete pose samples and blended display
  transforms (30 Hz solves at a 60 Hz physics rate; one tick of visual latency).
  Stance, attack clocks, ground sampling and FX continue every tick as before.
  A meaningful change in the body, hand/foot goals, planted weight, or sampled
  road height/normal forces a fresh pose. Attacks, recovery spin, proximity,
  hard landings, respawns and live rig settings invalidate the distant sample.
  Rivals safely behind the camera plane (8 m margin) instead hold their invisible
  pose for up to five ticks, with a fresh pose every sixth tick and on stance
  changes. Reappearance and attack/recovery always force a fresh pose immediately.
  The player, tuning bench and ghosts do not use distant or hidden pose LOD.
- `Race CPU profiling overlay` now reports **Pose solving / applying** separately
  from **Rig / visual FX** (the latter includes the former). Compare both with
  the same course, field size, visual options and foot-ray setting.

The original stance data in `RigFrames` is already a small reusable pose library,
but its targets are animated by springs and affected by acceleration, ground,
weapons, and pilot-interface constraints. This experiment does not replace them
with authored clips or bake a bank of complete mesh transforms. A future bake
should sample the existing per-frame stances (including steering and thrust
variants), invalidate on tuning changes, blend root-relative joint rotations,
and correct only the contacting feet / active limbs. First establish from the
A/B timings whether the remaining cost is in springs, solving, node application
or FX; baking a cheap two-link solve alone may not be the largest win.

```sh
godot --headless --fixed-fps 60 --path . -- --course=speedway --test=res://tests/rig_cache_probe.gd
godot --headless --fixed-fps 60 --path . -- --pack --racers=16 --course=speedway --profile-ai --baseline-ik --test=res://tests/ai_stress_probe.gd
godot --headless --fixed-fps 60 --path . -- --pack --racers=16 --course=speedway --profile-ai --optimized-ik --test=res://tests/ai_stress_probe.gd
godot --headless --fixed-fps 60 --path . -- --pack --racers=16 --course=speedway --ik-ab --test=res://tests/ai_stress_probe.gd
```

The cache probe replays identical captured stance inputs for each frame, rather
than inferring savings from race results. Its timings are CPU microbenchmarks,
not rendered FPS. The distant interpolation is intentionally more approximate
than close-up IK; verify it from the chase camera in a real pack race.

### Initial headless results (Godot 4.8)

On Speedway, 16 racers, alternating 30-tick A/B windows within the same
720-tick race: baseline pose work averaged 3.512 ms/tick; the final experimental
path averaged 3.063 ms/tick (12.8% lower). Total rig/FX averaged 7.914 vs 7.502
ms/tick (5.2% lower). Of 5,400 rival pose opportunities in the enabled windows,
1,562 skipped a complete solve. The earlier cache + distant-only version was
slightly slower in the same comparison; the behind-camera hold is the main
additional win. These are host-specific measurements, not laptop FPS estimates.

Replaying 240 identical moving pose inputs per frame passed all three machines:
near contact origins differed by at most 3.6 mm, distant displayed origins by at
most 9.9 cm, and settled targets reused all eight chains. Terrain steps, attack
bypass, hidden refresh, visible reentry and baseline restoration passed. The
existing rig probe's Heavy drive-end comparison failed identically in both modes
(0.452 m difference); the planted-skate, pilot-hand/foot, shock-travel and joint
step checks passed. The existing rig-settings probe passed. Keep the new path
opt-in until visual and performance testing on the actual laptop confirms it.
