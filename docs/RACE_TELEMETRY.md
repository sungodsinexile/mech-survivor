# Race telemetry

Use this tool to compare human and rival pace before changing AI difficulty. A
human who holds throttle, corrects only after understeer, and accepts wall
contact may still outrun an apparently smooth, cautious pilot. Treat that as a
legitimate game-specific benchmark, not improper real-world driving. Compare
elapsed time and consequences, not visual smoothness alone.

## Playtest workflow

1. Select your course, frame and field size; launch a race (solo, circuit,
   point-to-point or section).
2. Drive normally. Recording starts automatically at GO.
3. Pause with Esc / Select. The top of the playtest menu has **Save race data**
   and **Open data folder**, independent of the selected tab.
4. Save after the relevant section or at the finish. Open the folder and share
   the resulting `framecross_race_*.json` file. Each save has a unique name;
   saving again preserves the whole run, including its earlier samples.
5. Save before restarting, changing frames or launching another course. A new
   race starts a fresh in-memory recording; there is no automatic disk export.

Files are local under `user://race_telemetry` (on Windows normally
`%APPDATA%\Godot\app_userdata\FRAMECROSS\race_telemetry`). The Open data
folder button uses the actual Godot path; no need to find it manually.

For a useful comparison on the same track and frame, save separate runs:
- Solo, throttle and steering only (no intentional drift, boost or lateral thrust).
- Six-machine pack, the same inputs. Include naturally occurring mistakes.
- Six-machine pack, drive your best using all mechanics.
- Optional: repeat the solo and pack comparison for a different frame.

No changes to AI, controls, frame stats or track physics are made by recording.
The test is meant to find the bottlenecks, not to make a predetermined
difficulty target pass.

## File format (schema versions 1–8)

Schema 8 appends freeform navigation risk, last plan latency, and cumulative shared collision query/cache/link/blocked-link totals. Freeform metadata adds world and layout IDs and the catalog revision. Legacy rows retain preceding column order and have empty/null navigation fields. See [Phase 1 checkpoint](FREEFORM_PHASE1.md).

One JSON export contains:
- `metadata`: course ID, custom course fingerprint (if available), start/finish,
  checkpoint stations, race format, requested AI policy (schema 7), section geometry if applicable, UTC recording
  time, sampling rate and physics tick rate.
- `settings_history`: full effective numeric tuning per individual racer,
  experiment controls and Predictive settings at GO, plus changes detected at
  menu resume or export. No personal system information or other files.
- `columns`: the shared ordered sample header. Every racer has its identity,
  frame, initial AI aggression/lane if applicable, effective AI policy (schema 7), and arrays of samples.
- `events`: checkpoint/lap/finish transitions, including resets and explicit
  reset reasons. Checkpoint times are the actual race system's validation
  times, not interpolated geometric gate crossings.
- `recorded_duration_s`, `race_elapsed_s`, `race_state`, `truncated`,
  and `recorder_cpu` (mean/peak capture work in microseconds).

Time is unpaused simulation time from GO, in seconds. Spatial measurements are
metres, speed and velocity m/s, yaw and slip radians or radians/s. Energy and
armor values are the live game resource units, not percentages. Cumulative
resource and impact counters are the existing mech counters. Schema 6 appends
`slope_speed_gained_mps`, `slope_speed_lost_mps`, `landing_speed_retained_mps`
(cumulative contributions, not net speed change), and `floor_normal_y`. Compare
checkpoint/lap and raw station together on closed circuits, where station
wraps. World position and heading can be used to reconstruct lines. Schema 7 leaves the sample columns unchanged: Fast and Momentum-first policies use the same target-speed, mode, throttle/brake reason, plan-count and rollout-count columns (zero rollouts), while Predictive-only preview/escape fields remain empty. The original proving ground reports its actual legacy flight driver even when Fast or Momentum-first was requested. Momentum-first target speed is advisory; mode distinguishes coast, drift, recovery brake, blocked and traffic. The settings history includes boost_speed_mode (capped or resource); older exports without that key use the capped model.

State samples occur at 10 Hz (and at GO, finish and the unsampled tail of a
manual export). Interval aggregates use the preceding real physics-tick
control/state observations, including mean throttle/brake/steering, full
throttle and coasting duration, brake-input duration excluding drift when
grounded, drift and boost time, short side/jump commands and speed extrema.
The brake-state overlap is a diagnostic of the issued inputs, not a direct
measurement of deceleration. Instantaneous values describe consumed mech
inputs, not raw controller HID data. AI target speed, plan mode, limiting
reasons and plan/rollout counts are available for Predictive corridors;
legacy fallback may have no target/plan information. AI reasons are not
guaranteed to describe the real physical cause of a slowdown.

The recorder reads existing state, integrates cheap counters, and writes
nothing until Save. Pause time is excluded, saving does not reset recording,
and finished rivals stop contributing rows. As normal, the session ends when
the player finishes; rivals still on course have a final sample but no
invented finish. Recording is bounded to 120,000 stored racer rows (roughly
12.5 minutes for sixteen active machines). The menu and export indicate
truncation; restart for fresh data.

## Automated check

```
godot --headless --fixed-fps 60 --path . -- --course=speedway --shared-tuning --test=res://tests/race_telemetry_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_Shipyard%20%281st%20level%29 --pack --racers=6 --shared-tuning --test=res://tests/race_telemetry_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=descent --pack --racers=5 --shared-tuning --test=res://tests/race_telemetry_probe.gd
```

The probes exercise the real menu and export parser, record short driving
sessions, pause/resume, modify tuning during the pause, and deliberately
trigger a reset. The descent probe additionally exercises the real finish
tick with a test-only shortcut. These are functional tests, not laptop
frame-rate benchmarks. Short six-machine Shipyard, solo Speedway, five-machine
descent and sixteen-machine Speedway probes passed. In the six-machine
Shipyard probe capture averaged about 0.23 ms/tick (2.87 ms peak); the sixteen-
machine Speedway probe averaged about 0.44 ms/tick, with an isolated ~13 ms
peak. These wall-clock headless measurements include scheduling noise and
should not be extrapolated to the owner's laptop.

### Schema 2 (Phase 4)
Appended columns expose the preview hazard and proposed lane, validated laps
available to the pilot, landing lane/hazard, preview and landing replan counts,
and the destruction-recovery state. Settings snapshots now include armor reserve,
extended-preview enable and destruction delay. Existing column names and units
are unchanged; use the exported column list to interpret samples.


### Schema 3 (Phase 5)
Appended `ai_escape_state`, `ai_escape_attempts`, `ai_retry_lane_m`, and
`ai_retry_lane_count` identify active escape and alternative checkpoint
approaches. The retry lane is null before a no-progress retry, and the retry
count tracks retained recently tried lanes at that checkpoint (bounded).
Settings snapshots include active escape and the advanced crest-hold allowance.
Existing sample column names and units are unchanged.

## Competitive AI comparisons (schema 11)

See [Competitive AI](COMPETITIVE_AI.md) for matched-roster experiments,
benchmark commands and metric definitions. Schema 11 adds validated race
progress, cumulative drift initiations, spinout and destruction-recovery
interval time, checkpoint-event station/speed, and requested rival frames.
Analyze captured exports offline with `python tools/analyze_race.py FILE.json`;
optional `--sector 850:1100 --checkpoint-sector 8:16 --json` returns sector
metrics, lap/gate gaps, resource costs and nearest-rival sample history.
No extra live all-pairs proximity computation is required. Side event
counts mean hybrid ignitions only when hybrid mode is active.
