# Freeform navigation — Phase 1 checkpoint

> **Archived experiment:** Track Lab is the owner’s chosen authoring workflow for circuit and A-to-B races. Preserve this prototype for compatibility; do not continue these freeform-specific phases as prerequisites for racing AI. See [current AI architecture](AI_ARCHITECTURE.md).
Status: initial guided navigation prototype; **not Phase 1 acceptance or production-ready**. Developed from the handoff at 3bf02ab and integrated with the environment workstream at 79ccc9d on feature/piloting-lab. No frame tuning, player physics, boost economy, combat or legacy course generation changed.

## Playtest
In Session select **FREEFORM GUIDED FIXTURE**, Pack race / A to B, Predictive (A), and five machines. Eight slots are available; the fixture is a 770 m guide over a hand-authored 100 m wide pad, with three unflagged physical boxes, two checkpoints, a finish and runoff. Enable the existing Predictive AI trajectory overlay to see the guide (gold), gate outlines (yellow), reset markers (magenta), sampled clear/blocked collision cells (green/red) and existing selected/rejected/rollout trajectories. The overlay is off by default. The gray pad and orange containers are placeholders, not proposed production visuals.

Fast and Momentum-first remain selectable on legacy courses; if requested for a freeform pack the session reports that the policy is unsupported and launches solo without changing the selected policy. No silent Predictive fallback.

## Provisional environment workstream interface
The fixture is `layouts/guided_fixture.tscn` referencing `worlds/guided_fixture.tscn`. It uses the environment workstream’s existing `FreeformLayout`, `FreeformCatalog`, `FreeformGate` and `scripts/world/freeform_course.gd`. No competing world format or duplicate Course class. The environment workstream’s yard uses this same adapter. See [environment engine](FREEFORM_WORLD.md).

| Input | Current fixture implementation |
|---|---|
| World geometry | Separate World scene subtree of static 3D physics bodies. No generated road. Root at identity; guide is in world coordinates. World collision uses layer 1 (Game.LAYER_WORLD). |
| Semantic traversable surface | Traversable terrain collision additionally uses bit 4 (layer value 5 = world + ground). All other physical obstacle bodies stay on world layer 1, whether or not any inspector obstacle flag exists. The supporting terrain body is excluded from the body-clearance query, so obstacles, walls and overhead colliders must be separate bodies from traversable ground. The current FreeformTerrain runtime collider now sets this extra layer automatically; ordinary authored traversable geometry needs the same semantic layer. Coordinate before using bit 4 for any other purpose. |
| Guide | Existing layout Guidance Marker3D children, sampled at about 4 m along the 3D guide (horizontal projection). Single open path, no self-intersection/stacked overlap. Broad corridor width in metres limits AI's local search, not player movement or generated track geometry. Guide height is not the source of collision surface height. |
| Gates | Existing ordered Checkpoints FreeformGate nodes and Finish FreeformGate; local -Z is forward, gate_width and gate_height set the extents (bottom local Y=0). Each checkpoint has a child Reset marker (explicit world transform). Gate station derived from guide for ranking only. Gates must be far enough apart that a single physics segment cannot cross several. |
| Start grid | Existing Start Marker3D (player) and ordered additional Grid Marker3D children. Markers are authored safe world-space transforms, not generated lateral respawn offsets. Existing RacePack uses their projected station/lateral values as slot IDs; initial rival resets use its own slot. Subsequent resets use the accepted gate's Reset marker. |
| Playable bounds | World-space AABB; minimum Y is global kill plane. Grounded exits use existing off-course timer. A lower legal surface inside the AABB does not fail merely for being lower than the guide. |
| IDs | World and layout resource paths; existing FreeformCatalog revision hashes world and layout source (not recursively referenced mesh assets). |

Existing catalog discovers both layouts. Race and Session now allow Predictive packs for freeform layouts; active grid slots and checkpoint reset transforms are collision-validated on the first physics tick. Invalid markers halt the session with a diagnostic rather than silently inventing placements. Existing solo and legacy courses are preserved. The layout’s F6 path remains solo by design.

### Planner implementation
- Mountain-style non-wrapped station progress and open-route projection. Both human and rival checkpoint credit pass through one world-space swept directed gate test; the plane intersection must lie inside the authored gate rectangle (airborne allowed). Rank is capped at the next unaccepted checkpoint, independent of later projection. Rival missed gate recovery uses a real plane crossing.
- PilotCorridor samples actual floor collision for candidate path heights and uses a shared lazy 1.5 m static cell cache. Clearance uses ground rays, eight surrounding support samples, an inflated upright cylinder approximating the 1.3 m radius / 4.2 m tall RacerMech capsule plus existing margin and grid quantization, static collision reporting, grade discontinuity and playable bounds. Cells are shared across pilots within one static session and keyed by quantized margin. No full scene scans; links are sampled at half-cell intervals with bounded length, and cache size is capped/fails closed. Clearance is conservative, not exact continuous terrain certification.
- Reuses direct links, adaptive-width lateral lattice (about 5 m between lanes, bounded candidate count), speed envelope, short momentum rollouts, scheduling, traffic/peer prediction, paid boost, drift, and ordinary recovery. A small set of smooth collision-checked offset detours precedes the expensive lattice. A blocked/incomplete route gets a zero end-speed envelope; an unsupported landing target suppresses speculative thrust. No AI-only acceleration, movement, rank-based speed or free fuel.
- Existing debug overlay extended with cached cell samples, guide, gates and intended resets. No extra collision queries for overlay. Telemetry schema 8 adds six columns at the end and freeform world/layout/revision metadata. Counters are cumulative world-shared values sampled at existing 10 Hz, not per-driver totals; per-driver plan ms and risk reason are latest plan samples. Existing reset event carries reason.

## Reproduce
Godot 4.8 headless, project saved tuning (`--shared-tuning`), fixed 60 physics frames:
```sh
godot --headless --path . --fixed-fps 60 -- --course=freeform_guided_fixture --shared-tuning --test=res://tests/freeform_probe.gd --empty
godot --headless --path . --fixed-fps 60 -- --course=freeform_guided_fixture --pack --racers=5 --shared-tuning --test=res://tests/freeform_probe.gd
godot --headless --path . --fixed-fps 60 -- --course=freeform_guided_fixture --pack --racers=8 --shared-tuning --test=res://tests/freeform_probe.gd --medium-player
godot --headless --path . --fixed-fps 60 -- --course=freeform_guided_fixture --shared-tuning --test=res://tests/freeform_clearance_probe.gd
godot --headless --path . --fixed-fps 60 -- --course=freeform_freeform_yard --pack --racers=5 --shared-tuning --test=res://tests/freeform_probe.gd --yard
```
The pack probe holds P1's brake for 10 s before driving normally so the race does not terminate before slower rivals finish; P1's raw finish time is not comparable with opponent pace. Actual mixed roster is unchanged (Light/Heavy alternating), with Medium P1 for the eight-machine test. All runs restart with cold navigation cache after the isolated geometry assertions. Static geometry mutations in the clearance/empty probes are test-only and never saved.

### Measured first pass
| Fixture | Finish result | Crashes / scrapes / falls / rival resets | Mean per-pilot replan range | Worst replan |
|---|---|---|---|---|
| Empty pad, light P1 | 1/1; 7.25 s | 0 / 0 / 0 / — | 15.3 ms | 46.0 ms |
| Staggered boxes, five | 5/5; rivals 7.60–11.08 s | 0 / 0 / 0 / 0 | 11.0–24.0 ms | 263.2 ms |
| Staggered boxes, eight (Medium P1) | 8/8; rivals 7.58–14.55 s | 0 / 0 / 0 / 1 | 12.2–23.4 ms | 232.4 ms |
| Environment editable yard, five | 5/5; rivals 15.00–17.20 s | 0 / 0 / 0 / 0 | 8.8–45.4 ms | 832.9 ms |
| Clearance probe | Narrow 12 m gap, adequate vs low headroom, full blockage/incomplete zero-end-speed plan, continuous grade, discontinuity — all pass | isolated collision probes | n/a | n/a |
The eight-racer reset occurred at the starting grid (no forward progress; restart from its own authored marker). No repeated static obstacle collision/reset loop observed in these runs. It is not yet established whether the stopped player's position caused the stall. An earlier 5-second P1 hold ended the eight-racer session before two rivals finished; that was not evidence of failure to cross the finish gate. These timings are headless process latency, not rendered FPS or stable laptop performance. Five-racer early implementation had ~70–134 ms average replans, so smooth detour checks helped considerably, but cold cache and fallback lattice spikes remain unacceptable for larger live fields. The independently authored yard (terrain stamps and real kit collision) passed a five-racer finish test with no crashes or resets, but its wide corridor produced an 833 ms fallback spike. This is a functional milestone, not a real-time performance claim. No 12–16 stress claim. The world agent’s original solo terrain/gate/reset probe also passes after integration.

Isolated legacy checks on the same source:
- Speedway five-racer roster, grid and movement: pass.
- Mountain five-racer finish-only: open projection, rank cap, no skip, checkpoint reset, finish/stopping field: pass.
- Shipyard Phase 5: static obstacle preview/commitment, alternate reset lanes, actual low-speed escape, crest allowance: pass.
- Speedway telemetry export, schema lengths, pause/resume, settings and reset events: pass.
These are targeted regressions, not full legacy lap-time comparisons. Existing headless resource cleanup warnings still occur.

## Remaining Phase 1 work (before any Phase 2)
1. Profile and bound cold-cache query work per scheduling slice and costly lattice fallback, without tuning or slowing frames artificially. Current cache is lazy and can spike in a single plan; sharing and caps alone do not meet laptop budget. The yard’s 132,009 shared world queries across a 24 s simulated run make it particularly important to introduce a per-frame global new-query budget with deferred/unknown cells, and a bounded lattice frontier. Test wider pads and deliberately blocked live approaches, including stopping/escape over time, not just the speed-envelope test.
2. Improve authoring feedback for invalid grid/reset locations before launch, and validate more malformed layouts; existing FreeformLayout structural/order checks and the new runtime clearance check are in place.
3. Single-level static ground only. Ground bit must not include stacked decks/windows or a solid obstacle top; topmost ray cannot distinguish alternate levels. Separate colliders are needed for obstacle and supporting ground. Unsurveyed gap/step is blocked, not treated as a jump; no authored gap/landing hint yet, no ramp/landing race acceptance, no dynamic world-cache invalidation, no route graph or generalized pathfinding. Narrower paths than the conservative grid/margin model may be falsely rejected. Do not use this adapter for multilevel worlds or assume a path is certified in all meshes.
4. Improve gate/reset visual diagnosis, route persistence and candidate-specific query/timing telemetry. Extend the existing scene/world revision to include relevant dependent resources if needed. Test actual player-gate crossing with human input and the owner's steering/throttle-only benchmark, then comparable full legacy and freeform races.
5. Obtain owner approval of actual gameplay and environment workstream's data contract before expanding topology. Request the original wide Track Lab failure scene and telemetry if it needs diagnosis; it was not reproduced here.
