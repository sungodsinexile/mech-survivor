# Fast policy A/B experiment

## Design question

Can an intentionally simple, reactive simcade rival provide an equally entertaining
or better race at a fraction of the decision cost? The human's learned techniques,
the route and physics feedback matter more than an AI's ability to simulate
hypothetical trajectories. Losing ground contact on an ordinary crest is not
in itself a failure; braking merely to remain grounded is not a racing goal.

## Playtest workflow

- Esc / Select → **Session** → choose course, Pack race, grid and frame.
- **Opponent driver**: Predictive (A), Fast policy (B), or Momentum-first (C). See [Momentum-first](MOMENTUM_FIRST.md) for the new comparator.
- Launch / restart. The choice is session-local; Resume discards pending setup.
- Default is A. A's tuning and behavior are unchanged; predictive settings and
  trajectory debug overlay apply only to A.
- The original proving ground uses its existing legacy flight driver for all
  options (the menu and telemetry identify this exception).
- **AI & Racecraft → Race CPU profiling overlay** records inputs, planning,
  collision, rig and tracking time. Toggle off/on for a fresh window.
- Save race data after each run. Schema 7 identifies requested and actual
  policy per rival. Compare the same course, frame, field, settings and laps.

Suggested tests: Speedway (flat-out propulsion), Technical (cornering),
Shipyard (traffic, authored gap and convex crests), Mountain (air and landing).
Try left-thumb runs and normal aggressive driving; note how long the pack
remains within interaction distance, whether overtaking feels natural, and
whether winning requires skill. Don't judge solely by average speed.

## Implementation

- fast_route.gd: shared at launch. Uses the reference racing line, then a
  narrow static lateral graph with swept blocker tests. The closed-loop seam is
  linked and open roads are clamped. It bakes an approximate horizontal
  curvature/braking envelope for each effective frame tune. A live change to
  the relevant frame parameters invalidates the cached table. Explicit gap
  edges are excluded from the ground-corner envelope.
- fast_driver.gd: no physics rollouts. Steering towards lookahead, ordinary
  drift control, forward/vector boost, bounded 4-segment clearance tests and
  nearby traffic checks at a staggered interval. All actions travel through
  RacerMech._read_input; existing movement, armor, energy, collisions and
  reset/checkpoint rules are untouched. If static route compilation cannot
  link a path, the driver uses the reference and bounded local clearance,
  rather than silently changing physics or teleporting.
- Ordinary crest: no vertical braking constraint. Correct actual airborne
  lateral error with paid vector thrust; a declared hole is distinct, using a
  prepared landing aim and ordinary hop/jet inputs.
- B is a first policy, not a new difficulty setting. The few internal pace
  constants are intentionally separate from the Predictive menu sliders.
  Preserve A for evaluation. Do not introduce player-relative catch-up speeds.
- NPC frame roster, start grid, movement tuning, resource rules, course,
  camera, rendering, and IK are unchanged.

## Headless checks

Godot 4.8, --shared-tuning for committed frame/experiment settings, 60 fixed
physics ticks per simulated second. Times below are CPU/headless elapsed time,
not laptop FPS. Player uses the same cheap course-following driver with no jets
or boost in both A/B runs; it is not a human race benchmark.

    godot --headless --fixed-fps 60 -- --course='custom_Shipyard (1st level)' --pack --racers=5 --ai=fast --shared-tuning --profile-ai --test=res://tests/fast_policy_probe.gd
    # A: replace --ai=fast with --ai=predictive
    # Other courses: speedway, technical, descent; --samples=1200 for a short run.
    godot --headless --fixed-fps 60 -- --course='custom_Shipyard (1st level)' --pack --racers=2 --ai=fast --shared-tuning --test=res://tests/fast_crest_probe.gd
    godot --headless --fixed-fps 60 -- --test=res://tests/menu_probe.gd

Initial 40-second Shipyard comparison, four AI:
| Metric | Predictive A | Fast B (clean tune) |
|---|---:|---:|
| Planning CPU / tick average | 2.14 ms | 0.031 ms |
| Planning peak per tick | 74.40 ms | 2.86 ms |
| Headless elapsed tick average | 13.28 ms | 10.92 ms |
| Headless elapsed tick p95 | 29.73 ms | 18.97 ms |
| Mean rival speed | 262.4 km/h | 249.5 km/h |
| Falls / resets | 0 / 0 | 0 / 0 |

B's first build failed repeatedly at the explicit gap around station 1440–1470 m:
it incorrectly treated the gap's changes in horizontal direction as normal
ground corners. The authored-gap technique and gap-aware curve table fixed the
four rivals' crossings in the revised run. Increasing the horizontal corner
speed heuristic beyond the clean tune caused two armor-depletion resets without
improving overall pace, so the clean tune was retained.

Short 20-second B checks on Speedway, Technical and Mountain passed with all four
rivals ahead of the automated player and no falls or resets. B is not proven
faster than A overall; user playtesting and a wider sample of full races remain
essential. CPU spikes still arise from movement and rig work; rendered GPU cost
has not been measured here. This experiment does not attempt to optimize IK.

A 90-second B-only Shipyard run with the same configuration recorded a clean
validated lap for every rival: FERRITE 1:02.57, BASALT 1:05.67, MICA 1:05.83,
KITE 1:06.17. All four had zero falls and resets by the end of the run.
The actual convex straight crest near station 2972 m was also tested directly:
full throttle, zero braking, forward boost demand, no artificial jump command.
