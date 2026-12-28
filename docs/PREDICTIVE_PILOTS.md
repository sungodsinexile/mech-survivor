# Predictive pilots — grounded racing experiment

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

This is a new **Predictive** rival policy, not a replacement for Expert. Classic,
Sport and Expert remain comparison controls. The original gap/mesa course still
uses the old bespoke jump controller. No chassis, player inputs, damage, charge
or handling laws changed. No catch-up, special steering, or AI velocity writes.

## Playtest pack composition (current)

Esc / Select → Session → Race format → Pack race / 3 laps → Starting grid size.
Choose 2–16 total racers (1–15 AI opponents), default five. Changing the
count reloads the race; the requested count survives restarts, course/frame
changes and solo/lab switches but resets on game launch. The actual count
is limited by validated start slots; the menu disables counts beyond capacity,
and a course with insufficient slots falls back to solo. Existing pack and
checkpoint/reset restrictions are unchanged. The grid retains its original
five slots, then adds front/rear rows without crossing the first checkpoint,
nearby authored blockers, narrow edges or overlapping another slot. The
original jump course spaces extra rows farther apart for its legacy AI.

Rivals retain alternating Light/Heavy defaults, with stable per-slot names,
colors, normal frame presets and a complete peer list. A later roster editor
can replace the slot's frame ID without changing race bookkeeping. No driving
policy or physical rules change. Larger fields are deliberately a stress test,
not a guarantee of real-time performance or clean racecraft.

Reproducible launch: `--pack --racers=12 --course=technical`.
`tests/roster_probe.gd` tests dynamic field construction, identity/frame/peer
records, clearance, ranking, count menu and reload. With `--grid-only` it
tests the given count directly; without it, default 5 → 12 → 2 via menu.
Validated 16-machine starts on Technical, Autocross Mix, Hill Test and the
original proving ground (all rivals moving after five seconds with bot P1).
A 12-machine Technical pack completed one validated lap for every racer,
without crashes or falls (one rival scrape); no full three-lap or real-time
performance guarantee.

## Fundamental race pace — Phase 3 (current)

Owner control experiment: on Ridgeline against ten NPCs, holding ordinary
throttle and steering/drifting, without quick boost or lateral thrust, beat
the entire field. Visible exhausts pulsed as rivals chased speed targets.
The owner also discovered a useful lift-off rotation, followed by ordinary
throttle/boost and optional lateral correction. The objective is to teach
the AI to race using those same inputs, not to increase chassis performance.

### Policy

- Try an acceleration-first rollout on each complete corridor before trying
  the speed-envelope grip fallback. The ordinary throttle stays down on an
  open, aligned route; the chassis controls its own speed limit. Curvature is
  still used for boost spending and the capped fallback, not as an absolute
  speed governor for the race candidate. Existing swept blocker, road-edge,
  moving-peer and emergency escape tests remain authoritative. Crest and
  incomplete-corridor limits and severe heading recovery remain constraints.
- If a full-throttle trajectory is rejected, test the existing full, reduced
  and emergency pacing alternatives. The capped controller now cuts throttle
  when braking instead of alternating an arbitrary 20% command near the
  target. If the attack rollout held full throttle safely, skip the redundant
  fast-grip simulation; skip drift search when that safe rollout has little
  steering demand. The Phase 2 scheduler, broad phase and LOD remain.
- Ordinary orientation drift no longer requires energy. Lift for larger
  heading rotation, resume ordinary throttle as the heading becomes useful,
  and spend boost only when charge and alignment permit. Release the brake
  input at the end of drift, allowing a powered exit. This is a short
  approximate rollout, not a fully solved lift/rotate/exit technique.
- NPCs still use their prior sustained/side propulsion inputs. Hybrid
  directional ignition and sustain, armor-backed depletion planning, dynamic
  road loading and actual airborne trajectories are separate follow-up work.
  No player handling, resources, frame tunes, collision rules, course geometry,
  catch-up or invisible speed changes.
- The CPU profiling overlay now shows current throttle, ground-time full
  throttle percentage since this driver was created, and the latest lift
  reason even when no brake is applied. The displayed speed envelope is
  advisory for the acceleration-first candidate. Time by lift reason is
  accumulated from issued commands (not hypothetical rollouts); reason
  totals print in the lap probe. Airborne time and countdown are excluded
  from the grounded percentage.

### Matched headless comparison

Baseline branch head `9ceb9cdc`; same shared committed Light frame, solo
first validated lap, fixed 60 physics ticks. Race times are simulated seconds,
not measured rendering FPS. Local source checkout with actual GLB assets
and temporary silent audio fixtures (not part of the commit).

| Course | Old lap | Phase 3 lap | Old full throttle | Phase 3 full throttle |
|---|---:|---:|---:|---:|
| Ridgeline | 44.05 s | 41.35 s | 51.0% | 72.4% |
| Speedway | 39.15 s | 36.52 s | 55.6% | 91.1% |
| Technical | 32.40 s | 30.80 s | 47.7% | 60.0% |
| Hill Test | 35.62 s | 32.18 s | 49.8% | 75.7% |

All four solo laps validated (no severe crashes/falls/scrapes in the final
runs). Eleven-machine Ridgeline pack: all ten rivals completed a validated
first lap; fastest/slowest rival improved from 45.03/49.00 s to 38.97/42.78 s.
No crashes, falls or scrapes in that final pack run. Heavy pilots spent about
21–34% of their grounded first lap drifting, much more than Light; verify
that this looks and feels appropriate in the owner's playtest.

Both 70 m/s rolling blocker probes (Light/Heavy, Hill and Autocross Mix)
passed with no scrapes, severe crashes or falls. Synthetic control checks
cover full throttle at the ceiling, unrestricted race candidate, crest and
incomplete corridor braking, and drift at zero energy. Ten-machine Phase 2
launch and profiling probe passed. Technical with propulsion disabled
completed a clean lap in 33.47 s with 3.10 s of actual drift, no boosts or
shunts. Ridgeline without propulsion completed a clean 44.67 s lap (80.3%
grounded full throttle, 3.02 s of drift). Existing headless shutdown warnings
remain.

Eight-machine Hill Test, 12 race seconds after 2-second warm-up, sequential
headless samples: mean planning CPU 3.92 → 3.75 ms/tick, P95 17.08 → 18.88,
peak 39.23 → 34.25. This is one local sample, not a hardware guarantee.
Eleven-machine Ridgeline full-lap pack had 10,193 → 11,330 rollouts total;
tail planning spikes and complex obstacle-heavy packs remain important
performance risks. The owner previously reported smooth eight-machine packs
on Hill and Scrapyard but unacceptable Hill performance above eight; do not
assume the new policy changes that limit.

Eight-machine Hill and Scrapyard full first-lap comparisons also completed
for every machine, but the faster policy has a contact cost. Hill fastest
and slowest rivals improved from 36.17/41.37 s to 31.50/34.77 s (one armor
depletion reset in the new run, versus none in baseline). Scrapyard improved
from 22.17/26.83 s to 20.28/25.63 s; both runs had one armor depletion reset,
and the new run had more crashes/scrapes. No falls in either course's new
run. These are not clean-pack guarantees; investigate the accuracy of
predictions in close traffic before making risk-taking more aggressive.

Reproduce:
```
godot --headless --fixed-fps 60 --path . -- --course=ridgeline --pack --racers=11 --shared-tuning --test=res://tests/predictive_lap_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=technical --shared-tuning --no-propulsion --expect-drift --clean --test=res://tests/predictive_lap_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_hill%20test --pack --racers=8 --shared-tuning --test=res://tests/ai_stress_probe.gd
```

### Point-to-point packs and next priorities

The owner repeated the steering-only experiment on Speedway: every frame
placed seventh/eighth of eight, active drift and boost were required to win,
and a pack persisted longer after launch. This supports the acceleration-first
direction without requiring additional AI speed bonuses.

The summit-to-sea descent now supports packs. The shared racing line and
corridor wrap stations only on circuits; open routes include both endpoints
and clamp at the terminal station. Grid positions, checkpoint order, ranking,
recovery, finish order and times recognize the single A-to-B run. Descent
progress uses horizontal distance, including during flight. Solo records and
ghosts are unaffected; as with circuit packs, the session ends when the
player finishes. General authored open-course packs are not enabled yet.

The initial headless five-machine run exposed false crest braking before
authored gaps, repeatedly stranding Heavy rivals. The planner now excludes
the artificial vertical discontinuity at these gaps from its crest speed cap,
while retaining normal corner and crest constraints. Actual flight uses the
existing physics and airborne heading policy, not a dedicated ballistic or
landing planner. No thrust, resource, or stat bonuses are granted.

Validation with shared tuning and a delayed automated player: all entrants
in five- and eight-machine fields crossed all 44 checkpoints and finished;
there were no falls or resets. In the eight-machine run the rivals finished
in 127.55–138.12 seconds. A sixteen-machine launch and synthetic first-place,
checkpoint-skip and reset checks passed; a five-machine Technical circuit
first-lap regression also completed. These fixed-step headless runs do not
establish real-time laptop performance, nor human competitiveness downhill.
See [The descent](DESCENT.md) for commands.

Next: human descent and laptop performance tests, sector comparisons, hybrid
propulsion, landing prediction and full tactical racecraft. Course familiarity,
risk, recklessness, aggression and resource discipline are future personality
traits, separate from skill and frame tuning.

## Competitive piloting — Phase 2 (historical benchmark)

Owner stress test: Speedway remains smooth with roughly eleven active racers,
while six on Scrapyard can tank frame rate even without the outline or dust
effects. Hill Test racers brake on a wide uphill sweeper, launch inconsistently
and are too slow on open tracks. Technical packs already provide some challenge.
The desired difficulty is tough but learnable; same physics and opportunities
are the ideal, visual approximations are permitted only if they preserve it.
There is no catch-up, invisible speed grant, resource bonus or player-relative
pace adjustment.

### Architecture and behavior

- **Launch:** a brief collision-checked grid-lane acceleration phase starts at GO.
  It responds to actual closing speed, not the assumption of a stationary pack.
  Its duration is staggered by slot to distribute the first full plans; it
  returns control to Predictive and falls back earlier when a lane is obstructed.
- **Elevation:** removed the absolute grade speed cap. Actual convex crest
  curvature and horizontal corner limits still feed the backward braking
  envelope. This is not yet a full airborne/landing planner.
- **Shared course data:** the racing line owns an immutable world-XZ blocker
  broad phase with cached inverse transforms. Each lattice layer shares its
  conservative candidate set across all edges; precise slab/cylinder sweeps
  remain authoritative. Decoration outside the local corridor no longer enters
  every hypothetical step. Existing exact V2 station projection from the real
  body is reused on the next input tick.
- **Routine versus tactical:** a checked smooth direct path is tried only in
  sufficiently gentle geometry. Tight corners and blocked direct paths retain
  the lattice. Full-speed safe routine plans skip advanced rollouts and replan
  less often, waking early when traffic enters the local vicinity. Alternate
  lanes are evaluated for pass opportunities or when the primary path slows,
  stops or predicts collision. Urgent cases retain the braking escape and
  dynamic lattice fallback. Predictive inputs still execute every physics tick.
- **Scheduling:** the course-shared line accepts one ordinary expensive replan
  per physics tick; a pilot retains its previous validated plan while waiting.
  Missing, nearly exhausted or hazardous plans and a wait exceeding 100 ms
  can bypass the limit. This is a best-effort CPU budget, not a hard real-time
  guarantee. No decisions depend on where the player is ranked or looking.
- **Boost and racecraft:** straight-line speed envelopes permit spending most
  charge, with a smaller reserve and tighter boost-to-speed gap; near technical
  limits, avoid spending just to brake again. Predicted low-relative-speed
  co-directional side contact is a utility penalty rather than an automatic
  rejection. Fast closing and world collisions remain hard hazards. The real
  chassis collision rules, energy consumption and contact consequences do not
  change. This is an initial passing/contact policy, not deliberate ramming,
  blocking or pilot personality.
- **Visual LOD only:** a rival farther than 140 m from the camera samples its
  visual skate-ground rays at staggered 20 Hz, holding the previous pose
  correction between samples. Nearby racers, active attacks and P1 stay full
  rate; rig solve, attack clock, road physics, collisions and AI stay unchanged.
  Toggle it in AI & Racecraft for comparison.

### Live profiling and playtest

Esc/Select → AI & Racecraft → **Race CPU profiling overlay**. It shows cumulative
mean and peak CPU milliseconds per physics tick (sum across machines):
inputs (includes AI planning), the AI planning subtotal, move-and-slide,
track projection, procedural rig/visual FX, and other body logic. Do not add
planning to inputs again. Counts of plans/routine plans/rollouts and the nearest
rival's actual/target speed and brake reason are also shown. The envelope
distinguishes a corner, crest, speed ceiling or blocked corridor; heading
recovery, reduced pace and emergency/traffic are separate clues. Use the
trajectory overlay for geometric inspection, but disable it for stress tests.
Toggle the CPU profiler off/on to reset the sample. It is not a GPU profiler
and includes timing overhead. Use Godot's profiler for rendering and engine
costs outside these scopes.

Reproduce the fixed-tick performance sample (12 race seconds following a
2-second warm-up, bot P1, same frame tuning, not actual rendered FPS):

```
godot --headless --fixed-fps 60 --path . -- --course=custom_scrapyard_test --pack --racers=10 --shared-tuning --test=res://tests/ai_stress_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=speedway --pack --racers=10 --shared-tuning --profile-ai --test=res://tests/phase2_probe.gd
```

### Headless validation (Phase 2)

Current committed frame tunes; original driver at `2e19b5e` compared against
Phase 2 with identical 12-second Scrapyard stress procedure. Benchmarks were
made before integrating the separately landed jump-lab changes; the merge
preserves that update to real takeoff physics and is checked independently. These are local CPU
wall-clock timings, not laptop FPS; scheduler contention makes peaks variable.

| Field | Old AI ms/tick | Phase 2 AI ms/tick | Old P95 planning/tick | Phase 2 P95 |
|---|---:|---:|---:|---:|
| 6 machines | 10.81 | 3.32 | 59.25 | 21.12 |
| 10 machines | 18.29 | 8.66 | 98.95 | 34.97 |

The ten-machine final sample overlapped the 16-machine regression probe; an
earlier Phase 2 sample measured 6.07 ms/tick. Both show substantial improvement,
not a hard frame-budget guarantee. All machines completed one validated lap in
10-machine Technical, Speedway, Ridgeline, Hill Test and Scrapyard packs; one
Scrapyard rival required a no-progress checkpoint reset. The 16-machine
Technical launch/profile probe passed, as did both 70 m/s obstacle probes on
Autocross Mix and Hill Test (Light and Heavy, no severe collisions, falls or
scrapes), menu and rig regressions. Existing engine shutdown resource warnings
remain.

Race pace is mixed: fastest rival first laps on Speedway, Technical, Hill and
Scrapyard were 39.75, 31.97, 36.87 and 22.63 seconds, respectively, versus
39.93, 31.92, 37.57 and 23.02 for the previous driver with these same current
tunes. The slowest Speedway racer took 51.17 seconds vs 47.90 before; improving
consistent high-speed pack pace still needs tactical and energy work.
These are pack race-clock results with different interactions, not identical
solo lines or a guarantee of beating the owner.

Acceptance still requires the owner's laptop at full art/FX and actual human
sector comparisons. Track and frame tuning files are not changed by Phase 2.
The original jump/mesa fallback remains; deliberate flight routing, strategic
defense, named pilot styles and difficulty calibration remain future work.

## Competitive piloting — Phase 1 (historical benchmark)

Owner playtest: obstacle navigation is mostly adequate, but experienced humans
escape the pack easily. The previous control law deliberately prevented drift
entry, released any drift immediately, and disallowed boost during drift. It
also treated traffic as a hard collision constraint. Phase 1 addresses solo
pace, not contact strategy or difficulty. The existing corridor, inflated
blocker/edge checks, slower pace alternatives, emergency braking and same
player-input interface remain. The original gap course still uses its bespoke
fallback.

- Each complete corridor adds a faster speed envelope (closer to actual grip,
  less conservative braking allowance, and a modest thrust-assisted curvature
  hypothesis) and evaluates normal steering alongside an orientation-drift
  candidate. A candidate can press brake while steering hard, lead heading
  into the intended velocity correction, boost along that heading and release
  drift when the correction is finished. It can lose if ordinary grip is faster.
- The approximate rollout now models the brake edge, drift hold/release, drift
  turn rate, grip and scrub, no ordinary braking during drift, resource refill,
  disruption-dependent grip and actual thrust limits. The engine's real
  physics still exclusively owns movement and collision. Prediction uses 0.1 s
  steps and assumes ground contact; it is not an exact future simulation.
- A lateral shunt can be evaluated for a smaller shift and alongside the faster
  vector policy. It still uses real charge and cooldown. It is only proposed at
  the start of a rollout; future timed shunts are not solved yet.
- Score progress and exit velocity along the course, rather than rewarding
  speed in any direction. Static blockers, edges and peer collisions retain
  their previous rejection behavior. Grade/crest safety limits are unchanged.
  The debug overlay labels the selected grip / fast grip / vector policy.
- No player tuning or physics changes, speed bonuses, extra resources, rubber
  banding, identity profiles or difficulty settings.

### Measured first-pass comparison

Godot 4.8 headless, fixed 60 FPS, shared committed tuning, solo first validated
lap, same course/starting position, previous branch head `0aec8fd`. Reported
race-clock times (seconds), not wall time. No crashes, scrapes or falls in
these ten runs.

| Course / frame | Previous | Phase 1 | Actual drift + boost time |
| --- | ---: | ---: | ---: |
| Technical / Light | 30.87 | 28.85 | 0.75 s |
| Technical / Heavy | 31.98 | 29.57 | 1.03 s |
| Speedway / Light | 38.35 | 38.02 | 0.00 s |
| Autocross Mix / Light | 29.23 | 26.77 | 0.00 s |
| Hill Test / Light | 35.15 | 34.13 | 0.23 s |

Factory (without `--shared-tuning`) also completed clean solo laps; Technical,
Autocross Mix and Hill Test improved, while Speedway slowed from 40.28 to
41.15 s. This is a real tuning-dependent tradeoff, not universal improvement.
The new driver did not execute a shunt in the five shared solo laps; the
factory Technical Light run executed one. Do not interpret predicted
drift/shunt plans as actual maneuver usage.

Shared-tuning rolling 70 m/s blocker probes on both obstacle courses passed
all checks for Light and Heavy (no crashes, scrapes or falls). The shared
Technical pack also completed one lap with all five machines, no crashes,
scrapes or falls, and all four rivals actually drift-boosted; one used a
shunt. These are limited runs, not a full race validation. Peaks exceeded
a 16.7 ms frame in headless tests; concurrent runs make wall-clock timing
noisy, so profile on actual hardware. Existing shutdown warnings persisted.

Reproduce with `--shared-tuning --clean` and `--expect-vector` on Technical
(add `--heavy` for Heavy):

```
godot --headless --fixed-fps 60 --path . -- --course=technical --shared-tuning --clean --expect-vector --test=res://tests/predictive_lap_probe.gd
```

The lap probe prints actual drift and drift+boost seconds, shunt count,
predicted drift-plan count, falls and peak plan cost. `--grip-only` disables
the extra candidate family for the probe's player (not the pack); this is an
ablation with the updated ground predictor, not the exact old implementation.
The old branch commit is the exact A/B control. The ordinary rival HUD/menu
does not expose redundant policies.

Next: compare against owner ghosts and sector times, increase useful vector
and shunt timing opportunities, address sustained boost resource management on
fast courses, profile CPU peaks on the owner's machine, then separate traffic
contact from hard environmental hazards and implement tactical overtaking.
Difficulty and personalities follow once expert pace is genuinely competitive.

## Historical first-pass setup and architecture

Esc/Select → Session → 4 rivals / 3 laps → Rival skill: Predictive. The same
menu enables the trajectory overlay (cyan desired corridor, green predicted
movement, red best rejected prediction; overhead label indicates chosen risk,
target pace and planner wall-clock time). The AI & Racecraft tab provides live
horizon, replan interval, clearance, grip confidence and reserve adjustments.
Save writes `res://tuning/predictive_ai.cfg` in the editor build, or a user
override in exported builds. Restart/reselect to compare against Expert; do not
change frame tuning in the same experiment. The defaults are provisional.

## Architecture

- `pilot_corridor.gd`: station-relative 12 m lattice with nine lateral samples
  plus the desired and current lanes; dynamic programming selects a continuous
  route with lateral slope and slope-change penalties. Swept links are checked
  against inflated oriented boxes and circular cylinders. Road width includes
  physical capsule radius (1.3 m) plus configurable extra clearance. A blocked
  lattice returns its reachable prefix and a stopping target, not a fake lane.
- `predictive_driver.gd`: plans a speed envelope for the chosen geometry,
  including reduced speed on crests and steep grades. It samples steering and
  braking decisions and a possible prepaid lateral shunt from actual heading,
  velocity, yaw, floor normal, grip and charge, predicts ~2.8 seconds of
  movement using a lightweight approximation of the ground equations, and
  chooses progress, exit speed, energy and commitment among feasible rollouts.
  It evaluates alternate lateral goals only near blockers/traffic, and slower
  approaches when the faster prediction is unsafe. If no rollout is safe,
  it considers emergency braking and prefers later/lower-speed predicted
  contact. Existing player control dictionaries are the only actuation.
- The predictor follows the compiled road surface, which is a ground-contact
  assumption, not Godot collision simulation. In air the driver tries to align
  heading with travel and landing direction; it cannot steer its velocity
  outside the same air alignment rules. No new jump or drift technique.
- Nearby peers use observable position/velocity with a short linear prediction,
  not future inputs, private intent, or magical lane reservation. This first
  layer prevents obvious predicted conflict; full racecraft is deferred.
- `race_pack.gd` resets only at the same recorded checkpoint, preserving
  resource rules and clearing the planner; selects a clear lateral slot when
  possible and instruments no-progress resets. No guaranteed safe spawn if the
  entire checkpoint is blocked. A fully blocked track remains an invalid
  grounded racing problem, not an excuse to bypass geometry.

## Initial validation

Godot 4.8, headless, 60 physics frames/s; lightweight source-only checkout with
temporary silent audio fixtures (not included in changes). Test results are
mechanical checks, not human difficulty or real-time performance guarantees.

- Autocross Mix: rolling entry at 70 m/s, both chassis traversed 300 m of
  blocker section with no crashes, scrapes or falls. Swept segment, impossible
  corridor and outside-edge checks pass.
- Hill Test: same rolling entry and both chassis passed the 300 m blocker
  section without crashes, scrapes or falls after revising contact-risk pacing
  and airborne alignment. Heavy selected a shunt at least once. Earlier
  revision crashed Light while airborne; the ground predictor is not an
  airborne simulator. Full Hill Test lap and high-speed varied-entry behavior
  remain unverified.
- Technical solo Light: validated lap in 32.03 s, zero crashes/scrapes/falls.
  Not evidence it beats Expert. The first-pass planner is conservative.
- Autocross Mix predictive pack: all four rivals and bot player completed a
  validated lap; zero crashes/scrapes/falls in the run. This is not a full
  three-lap or human-versus-rival benchmark.
- Menu regression passed with the additional AI tab and comparator. The established Technical Classic/Sport/Expert benchmark also passed all checks on both frames (Light 32.28/30.78/28.15 s, Heavy 32.40/30.22/27.65 s). See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) (investigated subsequently).

Commands:
```
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_mix --test=res://tests/predictive_probe.gd
godot --headless --fixed-fps 60 --path . -- "--course=custom_hill%20test" --test=res://tests/predictive_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=technical --test=res://tests/predictive_lap_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_mix --pack --ai=predictive --test=res://tests/predictive_lap_probe.gd
```

## Historical first-pass boundaries and follow-up

The lattice discretization can miss narrow routes; its conservative inflated
boxes may reject routes a human can thread. Obstacle mapping currently covers
authored TrackBlocker geometry, not arbitrary newly added physics colliders.
The predictor approximates movement, does not share a fully extracted physics
integrator, and assumes grounded geometry; validation must evolve with physics
changes. Pulse boost, deliberate orientation drift, complex aerial maneuvers,
defense and group planning are not implemented here. Replanning is staggered
per rival and avoids extra alternatives on clear sections; peaks can still
exceed a 16.7 ms frame (observed ~30 ms player-planner peak during the final Autocross Mix pack probe) and require profiling on the owner's machine. Do not
hide mistakes by modifying racer physics.

Next: compare with Expert on matched speeds and charge, measure actual
clearance, falls, contact, lap pace and prediction error on custom courses,
profile worst-case pack planning and improve the conservative ground model,
then develop dynamic overtaking. Once reliable, authored pilots should have
recognizable styles (risk, commitment, resource use, overtaking preferences),
and visual identity; no final names or character assignments yet. Existing
names are temporary placeholders. Do not confuse personality with stat
bonuses; do not deliberately induce crashes as a difficulty setting.

## Phase 4 — propulsion parity, hazard anticipation and recovery

The Shipyard telemetry exposed a mismatch between the shared-physics ideal and
the inputs actually emitted: rival forward/side commands were still using the
older buttons path in hybrid mode. Now bots submit an eight-sector vector to
the same ignition, release/rearm, direction, speed cap, sustained thrust and
energy-first/armor-second payment functions as P1. Legacy buttons mode remains
available. Ground rollouts estimate both resource pools, kick decay, held
thrust and the recharge lockout; they are still approximate ground-only
predictions, not an exact physics replay. No velocity gifts or catch-up.

AI Armor reserve (default 40% of capacity) is a policy threshold, not extra
protection: a pilot may deliberately spend armor above it on propulsion,
leaving a buffer for contact. It does not prevent impact damage or guarantee
a survival margin. The globally tunable setting is a starting point for future
pilot-specific risk personalities.

Static authored blockers get shared lazy 24 m preview bins, indexed by station
and safety margin. Only the reference/center route is scanned and a few
candidate lanes are checked, with no per-racer raycast field or physics clone.
Local swept corridor and traffic checks remain active from the first lap.
The optional Extended preview after first lap setting permits each pilot to
look farther around the next corner (up to 620 m instead of 190 m), only
after that pilot completes a checkpoint-validated lap. Point-to-point
races never receive that extended preview. This simulates familiarity,
not learned or stored driving history, and does not depend on player position.
Airborne control estimates touchdown from gravity and velocity, retains a lane
around identified landing hazards, and can issue ordinary paid lateral
propulsion. This is a heuristic; a badly oriented jump may still be lost.

A physically missed checkpoint does not add progress. Rivals detect passing
an unvalidated gate and return to the last valid checkpoint after landing
(or a timeout if stranded in air); ordinary fall/reset behavior retains
resource depletion. Destruction instead has an equal player/NPC timed recovery
(default 2 s, adjustable 0–5 in Experiments). The race clock continues, the
wreck is non-colliding and cannot recharge or propel itself, and the timer
pauses with the dev menu. Afterward the existing destruction respawn refills
the pools and requires release of propulsion. Zero seconds restores the old
instant behavior; lab resets are unchanged.

Kit obstacle authoring: ensure the GLB Import Script is
`res://scripts/level/kit_import.gd` (reimport if necessary) and the instantiated
KitPiece's Obstacle switch is on. Imported solid meshes without this metadata
can collide in physics yet remain invisible to the planner. Check compiled
blocker footprints in Track Lab; Drums2 in Shipyard should be visible to it.

Regression: run `godot --headless --fixed-fps 60 --path . -- --course=custom_Shipyard%20%281st%20level%29 --pack --racers=5 --shared-tuning --test=res://tests/pilot_phase4_probe.gd`.
The probe exercises actual paid hybrid thrust, preview cache and recovery.
Repeat the human left-thumb and unrestricted Shipyard races with telemetry,
including at least two laps to compare familiarity and the landing obstacle;
don't infer human competitiveness from automated lap completion alone.


## Phase 5 — committed approaches, active escape, and crest pace

Three phase-4 Shipyard recordings (revised fingerprint 74bebe00481ccf5b21ba)
contained 52 rival no-progress resets: 49 near the new PileLarge13 area at
1.92 km, three near Drums2 at 1.66 km. A Light sometimes retried the same
checkpoint lane every 7.9 seconds. The preview recognized the pile and
recommended a right-side approach, but the lattice used its own reference-line
preference instead of the preview. Familiar preview therefore did not guarantee
a usable passing route.

- Both direct and lattice routes now use the same committed approach, including
  traffic-biased candidates. Prefer the selected lane before the footprint and
  retain it through the exit. Validate candidate lanes over the whole obstacle
  plus a margin; a closer obstacle or invalidated lane can replace a commitment.
  The cached static preview also checks the incoming lane within near sight
  range; normal sweep and traffic clearance remain authoritative.
- A low-speed blocked pilot gets a bounded, four-second escape attempt using
  short clear lateral/forward/backward waypoints, ordinary steering and low
  throttle, with an optional paid lateral flick when room permits. It waits for
  nearby traffic, then replans. No physics writes; failure still triggers the
  ordinary six-second no-progress checkpoint reset. A retry selects a clear
  checkpoint slot favoring a viable forward passage and penalizes recently
  tried slots at that checkpoint; never advances beyond the checkpoint or
  refills charge on a normal reset.
- Advanced ground rollouts may consider a fraction of actual road-hold pull
  when estimating crest speed. A safe acceleration-first candidate can test
  the advanced envelope and slightly more alignment error under boost. The
  regular gravity-only and grip candidates remain; gaps and non-hold mode
  are excluded from the added allowance. This is a bounded experiment, not
  exact suspension/airborne prediction. It has not established a faster
  same-frame human-equivalent skill ceiling.
- AI & Racecraft: Active blocked-corridor recovery (default on); Advanced
  crest hold allowance (0.45 default, 0 restores gravity-only). The prior
  extended-preview switch still controls familiarity. Save predictive AI
  settings to persist. Telemetry schema 3 includes escape state/attempts and
  retry lane/count for diagnosing repeated failures.

The updated Shipyard geometry was not present in the repository while testing.
The regression `tests/pilot_phase5_probe.gd` creates a physical synthetic
obstacle in memory on the committed Shipyard and checks commitment, lattice
route, retry variation, real low-speed escape and crest comparisons. No course
scene is changed. Run with `--course=custom_Shipyard%20%281st%20level%29 --shared-tuning`.
The normal predictive lap probe additionally accepts `--two-laps`.
Repeat the three human captures on the unchanged revised Shipyard before
tuning pilot personalities or adding dynamic difficulty. If failure persists,
commit/share the exact scene and imported obstacle metadata for reproduction.


Regression results on the *committed earlier* 4.69 km Shipyard scene (Godot
4.8, five machines including AI P1, shared hybrid tuning; no added user pile):

| Pilot / frame | First lap (s) | Second lap (s) |
| --- | ---: | ---: |
| AI P1 / Light | 58.70 | 56.45 |
| Mica / Light | 60.40 | 58.63 |
| Ferrite / Heavy | 52.45 | 52.13 |
| Kite / Light | 60.78 | 56.55 |
| Basalt / Heavy | 55.95 | 51.23 |

All five completed both validated laps without checkpoint resets or falls.
The two-lap probe reported mean full-plan cost 8.11 ms and peak 94.68 ms
in headless execution; this is not a real-time frame-budget guarantee.
The synthetic obstacle probe passed the physical escape and alternative
reset-lane tests. Phase-4, Technical, telemetry-export, and descent
finish/checkpoint probes passed. Existing headless shutdown warnings and
the local imported Creeper UID warning remain. These are regression
observations, not proof of human difficulty or a controlled A/B attribution
of the lap improvement to familiarity alone.

## Local traversal choices (Track Lab)

The rail catalogue caches a bounded set of candidate ground lanes over the
same entry-to-exit progress interval as each rail. It uses the existing
reference line, fixed lateral alternatives, static obstacle footprints and
the scanned open-ground surface (including unsupported spans). Both fast
and predictive pilots compare the cached geometry with the rail using
their own frame's ordinary acceleration, speed, braking and cornering
limits. Approach time and lateral maneuver cost are included. Hard
rail access, clearance, moving-obstacle, traffic, map-out, gate and landing
checks still apply before selection; no special AI capture or speed is
granted.

The comparison includes naturally airborne crossings where estimated
momentum clears the lip-to-landing opening with room to come down. It does
not command an active ground-to-ground jump, invent a route outside the
guide, or replace the existing ground/air controller. The ground alternatives
are bounded samples, not an exhaustive graph search. Unknown ground geometry
uses an optimistic uninterrupted-ground comparison rather than an invented
shortcut advantage. A proven full-width hole that has no viable estimated
ground/flight crossing prioritizes a valid rail.

Pilot resource parameters:
- `rail_interest`: preference for a rail at comparable traversal cost;
  zero disables deliberate rail approaches.
- `traversal_caution`: relative weight of entry, hop, off-road and airborne
  traversal risk. Zero ignores the soft risk penalty, not safety checks.
  Existing pilots retain the default of 1; no balance changes to their
  physics, personality assignment or boost economy.

Telemetry schema 10 appends the comparison count, last considered rail,
best alternative type, preference decision, raw estimated rail and alternative
seconds, and risk-adjusted cost advantage. A positive advantage favors the
rail; a null alternative ETA means no reachable candidate was found over
a proven hole (the positive advantage then acts as a priority, not a measured
time saving). These are estimates, not elapsed race times. The comparison is
only evaluated when a catalogue rail passes the approach filters, not on
every movement tick.

Headless regression fixture: run `tests/pilot_route_choice_probe.gd` with
`--course=speedway --shared-tuning --build`, then with
`--course=custom__route_choice_probe --shared-tuning` (without build).
Remove the temporary generated scene afterward. Existing rail and
world-recovery probes exercise real mounting, traversal and release.

## Gap rail commitment and launch windows

The designer's `rail gap confidence test` revealed a distinction between
physical captures and deliberate approaches: the old catalogue recognized
only the edge rail, and a pack's traffic veto abandoned its chosen route
even when there was no viable ground alternative. The capture counter could
therefore increase without the pilot success counter increasing.

- A simple rail may now begin a short distance beyond a gap lip (up to
  12 m to a supported sample). Its catalogue entry records a grounded
  launch station; the controller uses the frame's normal descending-hop
  intersection to acquire the rail. Ground alternatives are priced from
  the supported launch station, not the middle of the hole.
- When the comparison finds an unavoidable hole, pilots keep their
  selected rail approach through ordinary traffic, using forward
  headway and rail occupancy to slow behind another racer. Selection
  favors nearby available rails and accounts for other pilots already
  committed to the same rail. Optional rail approaches still yield.
- Wider turn-in and a controlled overspeed approach are allowed for
  required crossings if the available braking distance is sufficient.
  No capture, boost, steering or collision physics is overridden.
- Authored rails can leave the road guide even with legacy reset rules,
  provided the path meets map-out and gate rules, clears generated
  sidewalls and rejoins safe ground. The cost comparison, rather than
  a fixed length-ratio cutoff, ranks these alternatives.

The confidence lab regression (`tests/pilot_rail_confidence_probe.gd`)
runs directly on the committed course, with `--course=custom_rail%20gap%20confidence%20test
--shared-tuning --pack --racers=5 --ai=predictive` (also tested at nine
entrants). Omit `--pack` for controlled opposite-edge overspeed and off-road
bow tests, including rejection of an intact sidewall and a missed gate.
No course is changed. Open-ground sessions automatically use Predictive.

The rising rail in that fixture ends approximately 15 m above the deck;
deliberate high-release/landing planning is still outside this policy.
The edge rail ends approximately 0.15 m below the deck, so normal body
collision may release it slightly early at the far lip. The physical
crossing remains possible; the regression measures intentional capture,
actual traversal and a reset-free return to the road, rather than
requiring the edge rail to report a clean endpoint release.
