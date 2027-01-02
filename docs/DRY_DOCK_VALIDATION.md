# Dry Dock validation

[Return to the playtest checklist](../PLAYTEST.md)

## Costs

Godot 4.8 headless, fixed 60, shared tuning, Medium rivals. Mean milliseconds per physics tick. The start averages 120 ticks. The following four 90-tick windows alternate full, reduced, reduced, full with the camera turned away. Visual times include the player. Limb pose work is part of the rig. Timing excludes GPU rendering.

| Rivals | Start movement & collision | Start rig | Later full rig | Later reduced rig |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 2.58 | 2.32 | 2.76 | 1.68 |
| 2 | 10.00 | 7.08 | 5.04 | 4.00 |
| 4 | 9.70 | 4.44 | 3.19 | 1.95 |
| 8 | 25.75 | 11.04 | 21.18 | 3.63 |
| 12 | 28.28 | 10.71 | 8.48 | 2.52 |

Different sections and shared CPU load confound comparisons, particularly the eight-rival run. Repeat on the target laptop before setting a field limit. At 12 rivals pose work averaged 4.20 ms at the start. Even eliminating it leaves the movement cost. Movement timing wraps move_and_slide or rail travel, including contacts between racers. It cannot identify a particular expensive collider.

The visible mesh determines what the player sees. The collision shape determines what can snag the moving capsule. Keep panels, bolts and weathering in the art. Fit broad bevelled shapes to the playable rock faces, fill blind pockets and preserve the visible gaps large enough to drive through. Test one area at a time with the same grid and line. For the Boat, replace the 49,159-face concave collider only after a separate deck, ramp and tunnel proxy preserves both routes. A single convex hull would close the tunnel.

## Course

The scene already stored reversed handles in history. The originating edit is uncertain. Correcting the guide changes route distances, so recheck highway timing. Dry Dock has 36 gates including 12 added on open ground. Last gate moved from 6,904 to 14,680 m. Automatic gates require clear floor and run-up. Inspect the scan before manually pinning a gate. Near 7,900 m the road has a gap, then ramp2 is roughly 27 m beneath the guide, below the 15 m scan depth. Check the intended landing before moving the guide. See [open ground](OPEN_GROUND.md).

## Race director

Mode 0 retains the existing rig settings. Mode 1 skips pose and associated visual work on distant off-camera rivals, keeping driving and strike timing active. Mode 2 adds assistance for trailing fast-policy rivals on linked point-to-point pursuit courses in full races. The first two grid rivals regroup more closely before and during the encounter and near the finish. Route travel can credit gates already cleared by the player. Rivals must return to physics to pass or finish. Look for route_begin and route_return in the race log. Keep this mode separate from independent driving tests.

## Reproduce

Run from the repository root with Godot on PATH. Racer count includes the player.

```bash
for n in 1 2 4 8 12; do
  godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --shared-tuning --rival-frames=medium --racers=$((n+1)) --test=res://tests/rival_performance_probe.gd
done
for field in auto light; do
  godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --shared-tuning --racers=6 --rival-frames=$field --seconds=280 --test=res://tests/course_completion_benchmark.gd
done
godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --pack --shared-tuning --racers=3 --test=res://tests/directed_dock_probe.gd
```

## What this tests

The earlier AI comparison supported keeping Momentum preview (D). The earlier all-Medium and all-Heavy completions came from a different layout with fixed handles in a copy. They cannot predict completion on the current bridge. Leave the older drivers in place while other courses still use them.

The pacer moves at 100 m/s on the guide. It is collisionless and does not trigger the cutscene or weapons. Both rivals drive physically until the director intervenes. A star beside a gap in the log means a route-only rival. A negative gap means a rival ahead. Require a physical rival within 150 m at the line. This is a staging check, not evidence that a player saw a rival or enjoyed the race.

An initial run on the walled version ended with both rivals still on the route, 103 and 93 m behind. Earlier release got both back to physics but they were 166 and 157 m back after getting trapped near the last gate. This led to a shorter catch-up threshold on approach. The last section needs a collision pass even if a directed run passes.

The independent completion benchmark parks the player. No director catch-up or player-relative checkpoint help is available. A reset count can include armor depletion, falls and missed gates. The reported checkpoint is where recovery resumes, not necessarily where impact happened.

Before the highway walls were merged, the scripted target timing test found 18 candidates. At 110, 140 and 166.67 m/s it scheduled 8, 7 and 7 rams respectively. All warning and quiet-approach checks passed. The 76 Track Lab checks, eight rig checks and pursuit checks passed. Some headless runs reported object/resource cleanup warnings on exit. Import also logged missing external model textures. Neither issue was addressed here.

## Independent completion with highway walls

One 280-second run per field, five opponents, shared tuning. The mixed field had three Lights and two Heavies.

| Field | Finishers | Resets | Finish times |
| --- | --- | ---: | --- |
| Mixed | 3/5 | 62 | 3:20.33 Heavy, 3:20.83 Light, 3:42.52 Heavy |
| Light | 2/5 | 75 | 3:19.85, 3:32.72 |

Start by duplicating a scene and simplifying the collision on SmallRockPile and BigSharpRock near 950 m (four mixed, six Light resets in the bin), then PillarRock6 near 1,900 m (five mixed, three Light). Retest before touching the art. Check Railings2 around 7,100 m and the bridge landing. The Light run had nine resets near 8,550 m with groundcollision, plus twelve across 8,950–9,050 m. Boat appeared near 14,200 m and 14,900 m in the mixed run. Both runs logged resets near 14,750 m. Contact names are clues, not proof of the cause. Inspect guide projection on falls as well. One rival in each run was credited through gate 27 but projected kilometres earlier at timeout.

## Directed result

All 12 handoff checks passed, including retry and early release near the finish. On the final pacer run both rivals were physical at the line, 80 and 94 m behind after ten returns to physics between them. Both had been trapped near the last checkpoint. At 9 km one was 78 m behind and the other 386 m ahead. The director helps trailing racers only. A full human run with boss attacks, a retry, and both outcomes is still needed.
