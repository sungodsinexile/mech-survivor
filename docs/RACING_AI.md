# Racing AI experiment

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

> Historical benchmark and controller notes. The optional [Predictive pilot experiment](PREDICTIVE_PILOTS.md) is the current obstacle-avoidance workstream; these controllers remain comparison baselines. The later owner-authored Track Lab test exposed open-edge failures and unresolved rival recovery. See [current AI follow-up](TRACK_LAB_FINDINGS.md#3-rival-reliability-deferred-do-not-change-in-track-build); these results do not establish general track robustness.

## Playtest question
Can competitive racing be enjoyable without new combat abilities? The user and partner enjoyed the pack dimension but could beat every rival without deliberately throwing. Shared capacitor and sustained boost remain the current defaults. Chassis remain unchanged in this build to isolate AI effects; the previous 9 m/s² overspeed deceleration is now an exposed frame tuning parameter with the same default.

## Controls
Esc/Select → **Rivals: Expert** (default), **Sport**, or **Classic** restarts the selected track as a pack race. Classic is the previous conservative controller. Sport voluntarily targets a lower pace and more conservative corner speeds; Expert uses the available grip more confidently and spends more of the capacitor. None changes the underlying frame stats. HUD shows the selected difficulty. Normal solo ghosts are unaffected.

## Architecture
- `racing_line.gd`: shared geometry reference per unobstructed course. Sample the centerline at roughly 12 m spacing, seed an outside/inside/outside pattern from local versus wider signed curvature, then refine via bounded coordinate descent on a curvature/length objective. All sample offsets respect a four-metre wall margin; this is a heuristic, not the optimal line. Racers still steer themselves and can miss it.
- `racing_driver.gd`: interpolated look-ahead, heading/slip feedback, a backward brake envelope from curvature, ordinary grip and yaw rate, plus drift-grip/turn rate when useful. A deliberate drift uses steering and a fresh brake press, just like the player. Release restores braking. Only high-grip tunes that exceed normal grip by 10% are treated as a planned drift technique. No direct velocity changes or special AI control authority.
- Uses boost on launch, exit and aligned open portions, conditioned on speed target and charge. Holds the same boost input as the player. Passing considers nearby traffic, persistent lateral intent, track bounds and closing speed; a blocked lane can cause a brake request. No attacks or intentional shoves.
- `race_pack.gd` shares the line among rivals, stores individual best laps and prints each completed rival lap. Both frames load the same per-frame saved tuning as the player. The old course/obstacle-specific driver is retained for the original aerial proving ground, with higher corner-confidence values in Sport and Expert. It does not use the new racing line around obstacles or gaps. Original course is a compatibility test, not our primary AI benchmark.

## Measured benchmark (Godot 4.8, headless)
Standalone same-seat time trial, one standing-start lap per frame and policy, default resources, no traffic. Classic uses aggression 0.64, reserve 0.28 and centered lane. High-drift tests set drift_grip=90 for both frames; this is a representative test value, not the user's unknown final tuning or a new baseline.

| Track / frame | Classic | Sport | Expert |
|---|---:|---:|---:|
| Technical / light | 32.28 | 30.78 | 28.15 |
| Technical / heavy | 34.53 | 32.13 | 29.55 |
| Ridgeline / light | 43.60 | 42.55 | 38.77 |
| Ridgeline / heavy | 44.98 | 42.17 | 40.30 |
| Speedway / light | 38.35 | 38.62 | 36.03 |
| Speedway / heavy | 39.63 | 39.15 | 38.83 |
| Technical high drift / light | 32.28 | 25.08 | 24.90 |
| Technical high drift / heavy | 34.53 | 30.65 | 30.55 |

Expert beats Classic and Sport in all eight matched cases. Sport isn't uniformly quicker than Classic; difficulty reflects intended pace/risk, not guaranteed rank. Stock benchmarks had no crashes or scrapes; high-drift Expert had three light scrapes and one heavy scrape, with no crashes. High-grip play reduces the Expert/Sport gap and drift entry can be frequent; refine if humans find it nervous. Heavy is still slower in isolated comparisons, confirming the later tuning question.

In headless pack tests with the previous controller driving the player seat, all rivals finished before the player on Technical and Ridgeline, two on Speedway, and all on the original course (the player missed a lap checkpoint there, costing about one extra lap). With drift_grip=90 in the pack, four Expert rivals finished before the old driver on Technical; the fastest completed three laps in 73.18 s. This is evidence of improvement against the prior AI, not proof of beating a skilled human. The two heavy rivals still had many crashes on the original obstacle course. No rubber-banding or extra stat buffs.

## Validation
289 checks passed across 13 headless suites: four paired AI benchmark configs (11 each), five pack configs (Technical 14, Ridgeline 16, Speedway 17, original 14, high-grip Technical 15), two lab suites (71 each), movement (21), and technical regression (6). High-grip pack also confirms actual drift entries using control input. See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) (investigated subsequently). No rendered performance or controller-feel verification.

Commands:
```
godot --headless --fixed-fps 60 --path . -- --course=technical --test=res://tests/ai_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=technical --high-drift --test=res://tests/ai_probe.gd
godot --headless --fixed-fps 60 --path . -- --pack --course=technical --ai=expert --test=res://tests/pack_probe.gd
```
Use Speedway or Ridgeline for other closed-course comparisons; add --high-drift to the technical pack probe for a representative high-grip setup.

## Next human test
Start on Technical with the saved preferred drift tune and Expert; repeat with Sport and Classic. Do at least three races on Technical and Ridgeline, preferably both frames and both pilots. Note actual lap times, rival gap, whether passing is readable, whether mistakes can be recovered, and most importantly whether the act of chasing/defending is fun without weapons. Use Speedway to distinguish raw speed from racing-line skill. Do not retune armor, boost or drift between AI comparisons. Chassis differentiation, shoving, drafting, weapons, additional catch-up mechanics and content remain deferred until evidence justifies them.
