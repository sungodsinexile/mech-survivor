# Competitive AI — campaign readiness

The December 28 campaign experiment makes competitive momentum preservation
and economical propulsion the next AI priority. Freeze further rail-following,
branch selection and general freeform navigation work; retain the existing
traversal architecture and behavior. Track Lab remains the authoring workflow.
No player physics, frame balance, resource costs, geometry or campaign changes.

## Phase 1 — isolate and measure

Session → Opponent frames: choose each rival by grid slot, or use **All match
player** (copies the pending selected player frame) / **Auto rotation**.
Auto retains the original Light/Heavy alternation. Launch applies pending
choices; resume discards unlaunched edits. Overrides are session-local, not
changes to shared frame resources. Existing driver comparisons remain intact.

Headless commands (from the imported Godot project root):

```sh
godot --headless --fixed-fps 60 --path . -- --course=ridgeline --pack --racers=6 --frame=medium --rival-frames=medium --shared-tuning --ai=momentum --bench-seconds=30 --bench-output=/tmp/ridge --test=res://tests/competitive_ai_benchmark.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_Shipyard%20%281st%20level%29 --pack --racers=6 --frame=medium --rival-frames=medium --shared-tuning --ai=momentum --bench-seconds=40 --bench-output=/tmp/ship --test=res://tests/competitive_ai_benchmark.gd
godot --headless --fixed-fps 60 --path . -- --course=descent --pack --racers=6 --frame=medium --rival-frames=medium --shared-tuning --ai=momentum --bench-seconds=30 --bench-output=/tmp/mountain --test=res://tests/competitive_ai_benchmark.gd
python tools/analyze_race.py /tmp/ridge/*.json --sector 850:1100 --checkpoint-sector 8:16
python tools/analyze_race.py /tmp/ship/*.json --checkpoint-sector 11:16
python tools/analyze_race.py /tmp/mountain/*.json
python -m unittest discover -s tests -p test_analyze_race.py
```

Use a comma-separated roster (e.g. `--rival-frames=light,heavy,medium,auto,heavy`)
or a single frame for the entire field. When comparing complete runs, use
identical shared tuning, course revision, frame roster, policy, propulsion
mode, armor restrictions and starting resources; inspect settings_history
and actual driver IDs in each export. The benchmark runs full racing physics
and normal AI logic, with a scripted no-jets CourseDriver for P1. This is
a consistent traffic participant, **not a human pace reference**. Fixed
physics ticks and configuration enable repetition, not guaranteed bitwise
determinism. The ordinary race ends at P1 finish; other racers can be censored.
A partial window is not a full lap or race result.

Schema 11 records validated progress, drift starts, spinout/destruction
recovery duration, and gate-transition speed/station. Offline analysis includes
per-racer resources, progress per cost unit, ignition/sustain share, time near
rivals, rank changes, checkpoint/lap gaps, and first clean station-sector
traversals. Use `--json` for full metrics and nearest-gap history. Physical
proximity alone can confuse layers and adjacent hairpins; racing proximity
requires both world and validated progress separation within the threshold,
and vertical separation <=7 m. Excludes first five seconds by default,
finished racers and unmatched samples. This is an observation, never a
runtime catch-up target. It is an approximation, not a connectivity solver.
Gate numbers are the count of checkpoints cleared, not zero-based indices.
Checkpoint sectors use lap one; incomplete/reset traversals are null.
Station sectors use sampled crossing times, at 10 Hz; interval min speed
can include part of the entering sample. Cost and recovery counters show
exposure, not a causal estimate of seconds lost. Older missing fields are null.

## Initial controlled baseline

Code base abf9fa4 plus Phase 1 instrumentation, Godot 4.8 headless; six Medium
frames, Momentum, committed shared tuning, hybrid, resource-limited speed,
armor-backed propulsion without active-only ignition, recharge scale 0.05.
No AI policy changes. [Machine-readable baseline summary](benchmarks/competitive_ai_phase1.json). Ranges below are the five AI rivals only, not P1. A second Ridgeline run reproduced the displayed sector, pace and resource metrics to the reported precision.

| Course | Simulated window | Mean speed km/h | Ignitions | Armor propulsion cost | Drift s | Resets |
|---|---:|---:|---:|---:|---:|---:|
| Ridgeline | 30.017 s | 330–363 | 20–21 | 3.92–5.05 | 4.1–6.2 | 0 |
| Shipyard | 40.017 s | 218–378 | 11–28 | 3.4–6.4 | 2.7–7.5 | 0–4 |
| Mountain | 30.017 s | 438–487 | 9–11 | 3.40–4.08 | 0–0.5 | 0 |

Ridgeline 850–1100 m, first pass:

| Rival | Entry km/h | Minimum km/h | Exit km/h | Sector s |
|---|---:|---:|---:|---:|
| AI01 | 501 | 234 | 243 | 3.2 |
| AI02 | 463 | 144 | 206 | 3.4 |
| AI03 | 472 | 201 | 233 | 3.1 |
| AI04 | 469 | 232 | 237 | 2.8 |
| AI05 | 496 | 244 | 250 | 3.2 |

Shipyard CP11–16: four clean completions (7.1–13.3 s), minimum
speeds 0.7–361.7 km/h. AI03 repeatedly reset (four times) before
completing the sector. Mountain is a useful guard against needless
conservatism: little drift, no resets, lower ignition rate.

Initial profiling (ms/physics tick, inputs including AI / AI planning
average): Ridgeline 0.49/0.03, Shipyard 0.60/0.04, Mountain 0.45/0.02.
Headless hardware and import state differ from the player's laptop;
Shipyard/Mountain overlapped other checks. These are diagnostic timings,
not evidence of laptop frame-rate compliance.

Human references reprocessed from the three supplied schema-10 exports (see [human reference summary](benchmarks/competitive_ai_human_reference.json) for source hashes, tuning, lap times, checkpoints and resource metrics):
Shipyard player 138.15 s, 29 ignitions, 8.79 armor vs 109–137 ignitions /
16.06–17.17 armor for mixed-frame rivals; first-lap gap 16.9 s.
Ridgeline player 101 s, 14 ignitions, zero armor, 0.2 s drift; CP8–16
mean/minimum 411/349 km/h vs four clean rival traversals 267–279/112–170; one rival reset within the sector. Mountain two Heavy rivals
beat the Medium player. Match the original mixed roster as a secondary
regression; the same-frame test isolates driving, not frame balance.
The original full-race logs are now summarized in Git; unfinished rivals are censored, not assigned invented finish times.

## Phase 2 — momentum and corner anticipation (experimental D)

Current FastMovementControl uses a speed-scaled lookahead clamped to 12–50 m.
At 500 km/h, 50 m is only 0.36 s. FastRoute already caches a reference-line
speed envelope per frame, but Momentum treats it as advisory and starts
coasting when steering demand rises rather than anticipating a future
trajectory loss. Drift can begin from steering demand even when momentum
conservation would be preferable. FastDriver also periodically changes the
local lane target; this may increase corrections. These are likely causes,
not an attribution of every individual slowdown.

The A/B option **Momentum preview (D)** uses a 0.65 s steering lookahead
(15–85 m), reads the existing back-propagated speed envelope 0.30 s ahead
(10–45 m), and begins modest straight-line braking when materially above
the advisory envelope. A larger trajectory-error threshold initiates drift.
Original Momentum (C), Fast (B), and Predictive (A) are retained.
No physics or traversal algorithm changes.

The objective remains to approach with a feasible line and entry
velocity; avoid drift/recovery until justified by actual trajectory error.
Avoid blanket lower speed caps: improve sector elapsed time and minimum/exit
speed together, with whole-window progress and reset checks. Retain the
existing policy comparison so changes can be A/B tested. Keep Mountain's
successful behavior and measure Shipyard separately. Do not touch traversal.

### First controlled preview outcome

Same frames, course revisions, test windows and settings as Phase 1.
Run benchmark commands above with `--ai=momentum_preview`. Details:
[preview baseline](benchmarks/competitive_ai_phase2_preview.json).
Means across five rivals (C → D):

| Metric | Ridgeline (30 s) | Shipyard (40 s) | Mountain (30 s) |
|---|---:|---:|---:|
| Speed km/h | 347 → 385 | 316 → 372 | 464 → 479 |
| Validated progress m | 2852 → 3206 | 3229 → 4125 | 3654 → 3784 |
| Drift s | 5.10 → 3.62 | 6.08 → 1.76 | 0.18 → 0 |
| Total resets (field) | 0 → 0 | 4 → 0 | 0 → 0 |
| Ignitions | 20.6 → 22.8 | 23.2 → 26.8 | 10.2 → 11.4 |
| Propulsion cost / validated km | 3.86 → 3.72 | 4.24 → 3.45 | 2.56 → 2.58 |
| Armor propulsion cost | 4.50 → 5.21 | 5.22 → 5.96 | 3.67 → 4.09 |

Ridgeline: AI02 and AI04 held minimum 479/480 km/h in the 850–1100 m
sector (1.7/1.8 s), and AI04 achieved 5.8 s in CP8–16 (human 6.8 s).
All five cleared the station sector with higher minima and greater
whole-window progress than C, although traffic/line differences prevent
isolating each of the changes. Shipyard: all five clear CP11–16, two in
6.9 s, matching the human reference; two still suffer near-stops. Mountain
preserves/improves opening-window pace. These are promising short-run
results, not proof of full-race competitiveness, laptop frame rate or
economical driving. Absolute armor consumption and ignition counts rise;
resource management is still the next required pass.

## Phase 3 — economical propulsion (initial experimental E)

The current Momentum vector intent is recomputed every physics tick.
Neutral-to-active hybrid thrust can incur another ignition after rearm
and cooldown; short pulses and reactive correction pay repeatedly.
Predictive's existing efficient_propulsion setting does not cover
Momentum. **Momentum economy (E)** adds a small compositional
MomentumPropulsionIntent helper on top of preview D: for fresh forward
gestures, require useful room based on the frame's nominal kick impulse
(0.8 × triangular impulse, clamped to 5–14 m/s). Keep already-active
forward intent near an unrestricted ceiling rather than rearming the
ignition there. The driver records the actual prior command after hazard
overrides, because RacerMech clears vector_in before calling drive().
No new intent is held through a corner speed restriction, recovery, or
blocked propulsion. Lateral commands retain the old logic. The helper
does not run in air or the authored gap controller; ordinary propulsion
payment/cooldown remains in RacerMech.

Run the same benchmark commands with `--ai=momentum_economy`.
The isolated decision tests are in `tests/momentum_propulsion_probe.gd`.

### Initial outcome (D → E)

| Metric | Ridgeline | Shipyard | Mountain |
|---|---:|---:|---:|
| Mean speed km/h | 385 → 372 | 372 → 356 | 479 → 465 |
| Mean ignitions | 22.8 → 17.0 | 26.8 → 23.2 | 11.4 → 9.2 |
| Propulsion cost / validated km | 3.72 → 3.37 | 3.45 → 3.72 | 2.58 → 2.40 |
| Armor propulsion cost | 5.21 → 4.40 | 5.96 → 5.74 | 4.09 → 3.30 |
| Total resets | 0 → 0 | 0 → 1 | 0 → 0 |

E reduces ignition and armor expenditure in the short windows but
does not meet the all-course no-pace-loss criterion; notably Shipyard
cost/km regresses relative to D. Keep E experimental, recommend D as
the first playtest comparison. Neither is the new default.

### Mixed-frame longer Ridgeline regression

100.017 s scripted-P1 runs, roster P1 Medium / Light, Heavy, Light, Heavy,
Light as in the human capture. Same settings and course as the short runs.
The reference P1 is slower than the human (no jets) and creates different
traffic, so finishes cannot be treated as direct head-to-head wins.

| Metric (AI field) | Original C | Preview D | Economy E |
|---|---:|---:|---:|
| Mean validated progress m | 8644 | 9424 | 9345 |
| Mean average speed km/h | 318 | 343 | 341 |
| Mean drift s | 25.2 | 11.7 | 11.8 |
| Mean ignitions per validated km | 10.22 | 9.25 | 8.61 |
| Mean propulsion cost per validated km | 3.28 | 3.20 | 3.18 |
| Mean armor propulsion cost | 12.76 | 13.73 | 13.49 |
| Total resets | 1 | 0 | 1 |
| Finishes by 100.017 s | 0 | 2 | 1 |
| Actual finish time(s) | — | 97.067, 99.250 | 96.367 |

Both D finishers and the E finisher were Heavy. Human reference P1
finished in 101.000 s with 1.40 ignitions/km and zero armor expenditure.
Even E spends substantially more than the human, so this is only an
early efficiency experiment. The recorded full data summaries are in
[Phase 3 benchmarks](benchmarks/competitive_ai_phase3_economy.json).
Concurrent headless tests make wall-clock profiling noisy; do not infer
a laptop frame rate from them.

Next: frame-specific impulse/sustain payoff, anticipation of upcoming
acceleration zones instead of continuous requests at any apparent
opportunity, energy recovery windows and explicit armor risk preference.
For fair comparison, require a matched progress/pace and recovery check
alongside resource cost, particularly for Light frames.
Do not simply lower boost frequency: compare progress/elapsed time,
ignition fraction, resource cost per validated kilometre, recovery and
late-race reserves. No changes to physical input costs.

## Phase 4 — competence versus personality

Expose grouped, understandable competence settings for anticipation,
line precision, resource planning and recovery. Keep that separate from
aggression, willingness to spend armor and style preferences. All entrants
have identical physics for a given frame. Six entrants are the primary
profile target; share route information and bound expensive queries.

## Human acceptance

Use same-frame six-racer runs first, then repeat the exact mixed-frame
campaign tests. Save telemetry from the menu after each race. Compare
Ridgeline CP8–16 and station 850–1100, Shipyard CP11–16 and lap-one deficit,
Mountain's Heavy finishing pace and Light performance. Evaluate pack
proximity after the first 5 s (30–60% is an observational target, never
a runtime objective), progress, collisions, recovery, propulsion spend
and laptop frame time. Exceptional driving must still permit escape.
