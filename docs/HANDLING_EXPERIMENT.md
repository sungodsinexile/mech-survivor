# Momentum handling experiment

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

## Purpose
The owner and partner found that Technical rewarded a 98/100 drift-grip tune, whereas wider courses and traffic rewarded smooth racing lines. A new player expected steering to control travel direction and did not understand why strong steering caused slip. Both wanted independent sideways quick-boosts. FRAMECROSS should be about anticipation AND contextual reaction: overtaking, defending, evading obstacles, baiting mistakes and active recovery. Grounded skating is central; aerial shortcuts are meaningful but secondary.

## Comparison modes
Esc/Select → **Handling: Momentum experiment** (default) or **Handling: Legacy comparison**. Changing modes restarts the scene; the lab retains the last selected scenario for the session. Legacy keeps the prior frame presets, original heading steering, absolute drift grip, 0.35 drift scrub factor, old boost controls and existing user tuning files/ghosts. Momentum uses separate frame tunes and `best_momentum_*.dat` ghost files. **Storage update:** development Save now writes `res://tuning/momentum_<frame>.cfg` (or `legacy_<frame>.cfg`); prior local files can be loaded/imported and are never overwritten by development Save. See [tuning workflow](TUNING_WORKFLOW.md). Camera and audio tuning remain shared across frames.

### A. Steering
Heading and velocity remain separate. For normal skating, let requested yaw be stick × current speed-dependent maximum turn rate and grip yaw budget be effective grip / speed. For a request that increases the heading/velocity mismatch, reduce only the excess above this budget by `steer_saturation` (default 0.65). Corrective turns toward travel retain full authority. This is soft saturation, not a hard cap on heading or a velocity snap. At zero the original request is unchanged. Orientation drift bypasses saturation. `yaw_accel` optionally limits rate of ground yaw change (rad/s²); default 0 retains instant response and isolates the steering experiment. HUD adds a slip cue for large normal-driving divergence.

### B. Lateral thrust
L1/R1 or keyboard Z/C: a fresh press adds a fixed-direction sideways impulse over a short interval in either ground or air. It does not change heading, directly restore forward speed, teleport, or auto-target. The direction is captured from the frame/road normal at activation. Cost is paid in full up front from boost fuel (also the armor reserve in Shared); insufficient charge or cooldown denies activation. Simultaneous left/right presses cancel; holding a shoulder is not auto-repeat. Crash/reset interrupts thrust without refund; grip temporarily drops during the shunt and ordinary grip returns when the pulse ends. Sustained forward boost may be combined with it. Ordinary collision response still decides what happens when shunting into a wall or opponent. No invulnerability or automatic attack.

| Parameter | Light | Heavy |
|---|---:|---:|
| side_delta_v (m/s, before grip) | 18 | 14 |
| side_duration (s) | 0.18 | 0.18 |
| side_cost (charge units) | 0.35 | 0.35 |
| side_cooldown (s) | 0.8 | 0.8 |
| side_grip_factor | 0.35 | 0.35 |

Expert closed-course AI may request the same shunt when committed to a pass, travelling on a shallow-curvature section, with sufficient charge and a clear anticipated lane. It checks lateral stopping distance, road margin and nearby peers; it does not get direct movement privileges. Classic, Sport, and the original course's obstacle-specific controller do not proactively shunt. The AI's new orientation drift strategy is deferred; high-grip legacy drift planning remains available. Do not infer player balance from the AI's current preference for conventional clean lines.

### C. Orientation drift
Enter as before: steer hard then press brake above minimum drift speed. Holding brake while already braking remains trail braking. The body uses the distinct drift turn rate, brakes stop applying, grip is `grip × power_slide_grip` (0.8 default), and slip scrub uses `power_slide_scrub` (1.0 default, same loss rate as ordinary slip). This gives orientation freedom rather than guaranteed extra grip. Throttle and sustained thrust still act along heading; no entry/exit impulse. The pilot must decide when to redirect momentum and when to release. In Momentum Frame tuning, disable `orientation_drift` for an isolated A/B using original drift grip and scrub; the legacy drift grip slider becomes applicable. Set it to your prior tune if desired. Saturation and shunt settings stay unchanged. This remains provisional: loss of fine control in tight corners would justify revisiting the model, not automatically restoring high grip.

### D. Provisional Heavy tune
Heavy remains slower to launch, less agile, more planted and impact tolerant. Changes are deliberately modest relative to the first candidate (104 m/s, 23 m/s² acceleration, 2.2 capacity, 6 overspeed drag). That initial tune made Expert Heavy too fast across tracks. Final starting values:

| Parameter | Previous | Momentum |
|---|---:|---:|
| top_speed (m/s) | 92 | 100 |
| accel (m/s²) | 17 | 19 |
| fuel_max (units) | 1.15 | 2.0 |
| overspeed_drag (m/s²) | 9 | 7 |

Other Heavy stats are unchanged except the new shunt. Greater capacity also enables more airtime and protection because the reserve is shared; aerial-route balance must be tested separately. Light's original base numbers are unchanged. These are hypotheses, not optimized balance values.

## Testing and tuning workflow
- Lab: use Tab to cycle scenarios: standing start, high-speed steering, wall, ramp, airborne, **60 m constant-radius turn**, **slalom / lateral thrust**. Ring: follow the yellow line from the east side toward the north, recording quarter crossings; cyan lines mark ±6 m tolerance. Slalom: alternate across eight green target bands around solid orange blockers; misses are counted (no invisible walls). Start/Enter resets. Current settings and scenario carried into exported telemetry.
- Telemetry adds requested/applied yaw, grip yaw budget, measured horizontal lateral acceleration, accumulated slide-speed loss, shunt input/activity/cooldown/count/cost, timed gate crossings and misses (JSON). Lateral acceleration includes impacts and other forces; accumulated scrub is a sum of speed losses, not an estimate of lap-time penalty.
- Compare saturation zero vs 0.65 at fixed everything else before testing optional yaw acceleration. Compare orientation drift on/off at fixed frame stats; avoid simultaneously changing the drift grip and steering. Set side_delta_v to zero to disable shunts independently. Try both sides, on ground, in air, through slalom and in pack traffic; vary impulse strength before cost.
- Alternate Light and Heavy. First Technical, then Ridgeline and Speedway, with the same camera and a stock tune; after three attempts switch to pack racing. Report typical and best times, recoveries, why time was lost, whether movement reads clearly, whether shunts feel useful without being mandatory, and whether Heavy's momentum reward is compelling. Repeat with another pilot.
- No weapons or grip-based rail assists added. Do not chase perfect AI parity or tune every system around Technical. Use existing checkpoint splits for race sectors; old ghost records remain separate by handling mode (not by each slider permutation).

## Follow-up: owner playtest of lateral thrust

The owner considers lateral thrust a major success after tuning its strength, duration and cooldown. Observed uses include avoiding obstacles, aggressive positioning and feints, correcting a bad line, and deliberately redirecting momentum through tight corners. Coordinating lateral thrust, orientation drift, steering and throttle modulation can produce faster cornering than boosting and wall-riding or drifting alone. This is a skillful optional combination, not grounds for making every technical turn require a shunt.

The shared capacitor interaction is especially promising: charge now buys access to maneuvers, not merely straight-line acceleration. A damaged/depleted pilot loses shunt opportunities and falls back to ordinary driving. The owner reports naturally checking charge and armor before each feature and planning accordingly. Preserve basic control when depleted; evaluate whether contact/resource depletion creates excessive snowballing before changing costs or adding catch-up systems.

These observations are qualitative, not timed controlled comparisons. The Light tuning was subsequently saved to the repository in [default tuning update](https://github.com/sungodsinexile/mech-survivor/commit/70964bbdc92f507a7c804931dd6233393c9f42a9), verifying the development save/commit workflow. The saved snapshot (e.g. side_delta_v 23 m/s versus the experiment's initial 18) is not the factory preset or evidence that Heavy is now balanced. Use the current `tuning/` files as the reproducible shared baseline; the tables below and above document the original experiment, not live values. Do not overwrite user tuning in order to reproduce historical results.

The [track design laboratory](TRACK_DESIGNER.md) supports this continuing experiment: build complementary course situations that reward different techniques, then compare normal lines, drift and shunt combinations with both frames, charged/depleted states, solo/pack and more than one pilot. Record entry/exit speed and charge, sector time, corrections, contact and recovery. Avoid tuning toward one track/pilot or mistaking current AI limitations for human handling balance.

## Benchmarks (Godot 4.8 headless)
Matched Expert time trial from standing start, one lap per frame with final Momentum defaults and no traffic. Lower is better.

| Course | Light | Heavy | Heavy advantage |
|---|---:|---:|---:|
| Technical | 28.38 s | 27.65 s | 2.6% |
| Ridgeline | 39.02 s | 37.52 s | 3.8% |
| Speedway | 36.27 s | 35.00 s | 3.5% |

No crashes or scrapes in these six runs. This makes Heavy competitive in the provisional setting, but it is still quicker in all three bot comparisons. Light's orientation-drift and shunt techniques are not optimized by solo AI; do not claim balanced human performance yet. The original high-grip AI report was also reproduced in Legacy (24.90 s Light / 30.55 s Heavy on Technical at drift grip 90). The initial Momentum candidate produced a much larger Heavy advantage (e.g. 31.85 s Heavy vs 36.03 s Light on Speedway in the prior AI harness), hence the reduced final pace/capacity.

Validation includes the dedicated handling rule probe (44 checks), both frame lab suites including timed gates, Legacy movement and lab regressions, camera probe, Expert time-trial runs and pack smoke tests. Controlled AI tests confirm that a clear passing lane can request a paid shunt and a narrow/curved lane cannot; natural shunts were not observed in the first two pack smoke tests. Further human pack playtesting and AI opportunity tuning are needed. See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md); rendered feel and controller hardware were not tested here.

Commands:
```sh
godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/handling_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=technical --test=res://tests/handling_laps.gd
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test --heavy
godot --headless --fixed-fps 60 --path . -- --legacy-handling --test=res://tests/racer_probe.gd
godot --headless --fixed-fps 60 --path . -- --pack --course=technical --test=res://tests/pack_probe.gd
```
