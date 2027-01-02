# Resource-limited propulsion / Momentum-first racing

## Design hypothesis

FRAMECROSS is evolving toward simcade: speed should be inviting, and controlling
it should be demanding. Preserve mass, inertia, steering, road hold, gravity,
thrust direction, armor/energy cost and physical contact. Do not replace those
with scripted trajectory or speed. Avoid compulsory boost lines, featureless
venue-only roads, indistinguishable frames, redundant upgrades and opaque
onboarding. This change does not add progression, onboarding, new track assets,
route shortcuts, or AI-only handling assistance.

## Two independent selectors

- **Experiments → Boost speed regulation**: Capped thrust (baseline) or
  Resource-limited acceleration. Changes the player and every rival equally;
  works with hybrid and legacy forward boost controls. Save settings as default
  to persist it. Existing configs without this key retain Capped.
- **Session → Opponent driver**: Predictive (A), Fast policy (B), Momentum-first
  (C). Launch to apply. C uses B's shared route, blocker checks, traffic and
  authored-gap logic. Original proving ground uses the legacy flight driver
  for all three. Default remains Predictive; no frame tuning is changed.

Suggested first comparisons, with the same frame, course, field, tuning and laps:

1. Fast / Capped (existing baseline).
2. Momentum-first / Capped (decision policy only).
3. Momentum-first / Resource-limited (combined experiment).
4. Solo Capped vs Resource-limited (feel; use full throttle, then hold boost
   above the previous sustained ceiling and release). Try all three frames.

Record telemetry for each race. The experiment snapshot contains
`boost_speed_mode`; racer metadata identifies requested/actual policy. Resource
mode also gets a separate solo best/ghost file so old times are not overwritten.

## Implementation boundaries

- Resource mode replaces the normal paid-thrust cap with an experimental
  generous 2x base-speed cap (not a speed target or global clamp). The ordinary
  cruise acceleration, actual resource consumption, cooldowns, slope gravity and
  collisions are unchanged. Overspeed drag is deferred until the delivered
  thrust is known: a paid forward or forward-diagonal kick or sustain bypasses
  drag; lateral/reverse thrust, unpaid requests and release restore passive drag.
  Existing frame overspeed-drag tuning still governs retention after release.
  A prepaid kick may finish after release, as before. Above the safety ceiling,
  corrective thrust remains possible; existing speed is not forcibly erased.
- A's approximate ground rollout mirrors the new thrust ceiling and drag ordering.
  A and B retain their driving decisions; C has no trajectory rollouts.
- C makes the same curvature speed table advisory (1.14x initial heuristic).
  Drift is considered before coasting for table overspeed; coasting requires
  actual turning demand, and ordinary uphill driving avoids that coast rule.
  Hard brake is reserved for blocked clearance, immediate traffic, outward
  edge risk or severe trajectory error. Forward thrust stays conditional on
  alignment, advisory speed and the same reserve/readiness checks. Directional
  correction remains paid. No new route optimization or rubberbanding.
- Frame physics → Performance comparison remains a capped-mode theoretical
  hybrid calculator, not a resource-mode performance prediction.

## First controlled checks

Godot 4.8, 60 fixed physics ticks per simulated second, shared saved tuning at
base commit 5d0af2d. Four rivals plus the same steering-only automated player
(no boost or jets). Shipyard 40 seconds, one run per configuration. Mean of
individual rival averages (not a human race or full-lap comparison).

| Metric | Fast / capped | Momentum / capped | Momentum / resource |
|---|---:|---:|---:|
| Average rival speed (km/h) | 247.0 | 293.1 | 293.7 |
| Average non-drift braking (% grounded ticks) | 31.9 | 7.5 | 7.9 |
| Resets (all four) | 1 | 1 | 0 |
| Falls (all four) | 0 | 0 | 0 |
| Online physics rollouts | 0 | 0 | 0 |

Reported AI planning CPU averages were about 0.027, 0.032 and 0.040 ms/tick,
respectively, with other tests running concurrently. These are not rigorous
timing comparisons or laptop rendered FPS. The automated player struggled with
the authored gap; its rank on Shipyard is not a human skill benchmark. All four
rivals eventually passed the first gap/checkpoint in these runs. The C/capped
reset was a no-forward-progress event after the gap; high-speed approaches and
later-lap reliability remain open. On a 20-second capped C probe all four
progressed without resets or falls on Speedway and Ridgeline. Speedway placed
the automated player third and Ridgeline fifth at the end of the window; no
direct B comparison for those courses yet.

Direct checks: capped logic still refuses boost at its old ceiling. Resource
mode delivers paid ignition/sustain there, preserves the fuel/armor requirement,
returns drag on release, permits forward acceleration in air and old button
controls, and does not burn fuel against the safety ceiling. Same Shipyard
crest (2972 m): full throttle, no brake and no artificial jump. Same approach
to 2812 m ascent at 342 km/h: B issues ordinary braking while C keeps throttle
and actually enters a drift (using the existing brake button and steering).
The initial ground step loses about 0.95 m/s with B versus gains 0.10 m/s with C.
Menu launch and legacy hybrid regression passed.

Repro:
```
godot --headless --fixed-fps 60 -- --technical --test=res://tests/resource_speed_probe.gd
godot --headless --fixed-fps 60 -- --course='custom_Shipyard (1st level)' --pack --racers=2 --ai=momentum --shared-tuning --test=res://tests/fast_crest_probe.gd
godot --headless --fixed-fps 60 -- --course='custom_Shipyard (1st level)' --pack --racers=5 --ai=momentum --boost-speed=resource --shared-tuning --profile-ai --test=res://tests/fast_policy_probe.gd
```
Replace `--ai=momentum` with `--ai=fast` and/or `--boost-speed=resource` with
`--boost-speed=capped` to isolate changes. Use `--samples=5400` for 90 seconds.

Full combined 90-second Shipyard test: all four rivals validated a lap, with
zero falls and resets by 90 seconds. Lap 1: MICA 54.48 s, BASALT 56.25 s,
KITE 57.32 s, FERRITE 59.82 s. Mean planning CPU was 0.035 ms/tick; no rollouts.
This does not guarantee three-lap reliability or player competitiveness.

The real-physics Speedway check (factory Light, 15 m/s² test overspeed drag)
held forward hybrid boost for 0.5 s from the former 110.92 m/s cap and reached
141.72 m/s; releasing for 0.5 s returned to 134.22 m/s. This is a targeted
physics test, not a claim that these are the player's current saved settings.
