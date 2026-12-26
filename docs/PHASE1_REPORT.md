# Piloting laboratory — Phase 1, initial increment

Status: experimental / ready for human testing, not approved for merge.
Base: Racer commit `5751616137d6da781056e5cc13c1da3c0d32496b`.
Purpose: test handling in isolation, with a single shared vehicle controller. No NPCs,
combat, progression, flight overhaul or new racing mechanics.

## Start here

Run the game as normal. Esc / Select → **Piloting laboratory**. Or run
`scenes/piloting_lab.tscn` directly. Enter / Start resets the current trial.
Tab or Esc → Next lab scenario cycles the scenario. D-pad left/right or 1/2
switches frame and reloads the lab. All experiment tools are also in the menu
(no F-key required). Return to race from the same menu.

| Scenario | Initial speed | Test |
| --- | --- | --- |
| Standing start | 0 km/h | acceleration, braking |
| High-speed steering | 234 km/h | drift, steering, camera |
| Wall approach | 162 km/h | impact and recovery |
| Ramp approach | 198 km/h | ramp, jets, landing |
| Airborne steering | 198 km/h | independent heading and velocity; 25 m altitude |

Each starts with a 1.5-second countdown and full fuel, fixed heading/position,
and cleared incident/transient state. The 1 km square arena has lane markers,
a wall and a ramp. Falling off the platform stops the trial; export or reset.
There are no checkpoints or ghost records in the lab. Physics and sampling
pause while the development menu or tuning panel is open. Reset, scenario
selection and experiment switches discard the current recording; export first.
Frame switching returns to the standing start and default experiment modes.

## Design decisions

### Remove drift release reward — accepted decision, not an A/B experiment
Releasing drift restores normal grip without instant redirecting momentum or
granting speed. Keep trail braking, drift entry and lowered drift grip.
`drift_boost_max` is removed; old saved values are ignored by TuningStore.
The drift duration remains because the audio envelope reads it. The former
drift-boost sound asset is intentionally retained unused. Old race ghosts remain
in their original files; this physics revision creates `best_no_drift_{frame}.dat`.
New best-lap times and split comparisons are isolated from the old physics.

### Crash response — A/B
Forced is the stock impact response: lose speed, spin timer, no ground control
during spinout. Active keeps the same impact velocity loss and bounce but sets
the spin timer to zero, leaving steering/throttle/braking/quick boost available.
This is a minimal hypothesis, not a proper angular-physics recovery model.
Repeated impacts still penalize speed. Race uses Forced. The lab has no course
heading to snap to at the end of a forced spin (unlike the race).

### Air alignment — A/B
Stock uses up to 0.35 radians/s (~20 degrees/s) to automatically bend horizontal
velocity toward heading, without using fuel. Off leaves horizontal momentum
alone when turning without thrust; gravity, jet thrust and quick boost still act.
Use the Airborne scenario and steer with no throttle or jets, then use jets or
quick boost to correct. This is not a full Newtonian flight redesign: rotation
is still yaw-only and ground handling unchanged.

### Camera — A/B/C/D
Stock (55% velocity), Heading (0%), Velocity (100%) and Speed-adaptive
(smoothly increasing velocity weight with horizontal speed). All share the
same smoothing, distance, height and FOV behavior and use heading at low
speed. Yaw interpolation handles reversals and the camera follows the
interpolated player position without double interpolation. No new wall
occlusion solver, altitude-aware camera, or checkpoint look-ahead yet.

### Collision bug found in testing
Godot can return multiple contacts per slide collision. Previously only index
zero was read; a floor contact could mask a wall impact, notably on Heavy.
Select the strongest inward wall contact within the slide and use that contact's
normal/position for the existing scrape/crash rules. Race uses the fix too.
This is a functional change to collision recognition, not a new penalty formula.

## Instrumentation

The HUD shows speed, peak speed, signed horizontal yaw error, fuel, grounded
state, elapsed simulated time, sample count, crash/scrape/hard-land counts and
vertical speed. Yaw error is heading-to-horizontal-velocity; full 3D divergence
is also logged. At negligible velocity yaw is reported as zero.

Esc → Lab: export telemetry writes a CSV and matching JSON in `user://`
(see Frame tuning → Open folder). CSV is sampled after vehicle physics, one
row per tick, capped at 36,000 rows (~10 minutes at 60 Hz); time is simulated,
not wall-clock. It includes velocity, heading, position, inputs and incident
counts. JSON contains the scenario, frame, complete initial tunable values,
camera/recovery/alignment settings, physics tick rate and sample count.
Changing frame tuning in a paused menu triggers a fresh trial on resume if
values differ from the initial snapshot. Saving tuning explicitly shares
those values with the existing store; unsaved changes do not survive a scene
reload. Repeatable initial conditions do not imply deterministic human inputs.

## System ownership / files
- `scenes/piloting_lab.tscn`, `scripts/lab/piloting_lab.gd`: arena, fixed starts,
  countdown, menu integration, scenario controls, HUD and trial lifecycle.
- `scripts/lab/telemetry.gd`: observation/export only; does not affect physics.
- `scripts/racer/racer_mech.gd`: shared movement, drift release removal,
  lab reset, recovery/alignment overrides, multicontact wall detection.
- `scripts/racer/frame_stats.gd`: remove obsolete reward parameter.
- `scripts/racer/racer_camera.gd`: framing variants, camera reset, yaw handling.
- `scripts/ui/dev_menu.gd`: context-dependent race/lab buttons; old tools reused.
- `scripts/race/race.gd`: versioned ghost path.
- `tests/racer_probe.gd`, `tests/lab_probe.gd`: updated drift check and new
  lab probe. No new dependencies or project setting changes.

## Verified in Godot 4.8 (headless)

```sh
godot --headless --editor --import --path .
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test --heavy
godot --headless --fixed-fps 60 --path . -- --test=res://tests/racer_probe.gd
```

- Lab: 26/26 checks passing on each frame (52 total): spawn/sampling, wall and
  ramp behavior, crash and air-rule A/B probes, camera switch, menu pause/resume,
  menu callback, export and tuning resnapshot.
- Racer: 21/21 existing/updated checks passing. Release without throttle:
  74.22 → 73.57 m/s (no reward). Bot laps Light 1:15.95, Heavy 1:20.98.
- No GDScript runtime errors in final runs; Godot reported ObjectDB/resource
  leak warnings at process shutdown; see the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) for the later investigation.
- Project declares Godot 4.7; verification used 4.8. Human gameplay, render
  quality, controller navigation and camera comfort have not been verified.
  Bot laps are regression data, not evidence of fun or balance.

## Suggested playtest (export before each reset)

1. Standing start/High-speed steering: drive smoothly, then deliberately
   initiate and release drifts. Assess whether drift has a useful purpose
   without a reward and whether grip feels readable.
2. Wall approach: repeat similar impacts in Forced vs Active. Try turning and
   quick-boosting away. Compare time to regain useful velocity and agency.
3. Airborne steering: turn without thrust, then attempt an intentional correction
   using existing jets/quick boost, with alignment on and off. Which feels
   controllable and why? Do not confuse heading response with trajectory response.
4. High-speed steering: cycle the camera modes while making comparable slides.
   Can you see where the mech is pointing, where it is going and the next obstacle?
5. Ramp approach: try both frames, with/without jets; evaluate landing readability.
   Use frame tuning if necessary, then export and note which values changed.

The next iteration should use playtest feedback to decide whether recovery,
alignment or camera design needs a more fundamental redesign. Do not add
unified propulsion, combat or new track content until we have that evidence.
