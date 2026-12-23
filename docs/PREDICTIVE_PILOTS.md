# Predictive pilots — grounded racing experiment

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

This is a new **Predictive** rival policy, not a replacement for Expert. Classic,
Sport and Expert remain comparison controls. The original gap/mesa course still
uses the old bespoke jump controller. No chassis, player inputs, damage, charge
or handling laws changed. No catch-up, special steering, or AI velocity writes.

## Run and tune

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

## Boundaries and follow-up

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
