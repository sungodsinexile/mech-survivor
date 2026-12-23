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

## Competitive piloting — Phase 1 (current)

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
