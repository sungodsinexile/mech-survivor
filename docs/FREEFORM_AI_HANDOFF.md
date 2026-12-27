# Freeform navigation and rival AI — implementation handoff

> **Archived experiment:** Track Lab is the owner’s chosen authoring workflow for circuit and A-to-B races. Preserve this prototype for compatibility; do not continue these freeform-specific phases as prerequisites for racing AI. See [current AI architecture](AI_ARCHITECTURE.md).

**Status:** approved development direction, not implemented. Owner wants a separate AI workstream while the environment authoring engine is developed. This is the current specification for that work, not a request to rewrite the existing driving policy. Keep old experiments and tests runnable.

## Why this work exists

FRAMECROSS is moving from purpose-built spline circuits toward underground point-to-point races through coherent, repurposed environments: roller derby meets rally meets Fury Road. Shipyard's obstacle encounters and Mountain's single-run descent have been more interesting to the owner than repeated laps or isolated technical corners. Recent owner playtests also found that substantially higher grip/turning made mistakes clearer, freed attention for combat and appeared to improve AI competitiveness. This is qualitative, not a measured pace result.

The owner tried a wide Track Lab course with scattered containers, ramps and upper decks. Rivals repeatedly crashed at the same point even with containers marked Obstacle. The scene/run has not been isolated here; do not treat a hypothesized cause as a verified diagnosis. Obtain the saved scene and telemetry before claiming a fix.

Track Lab's 200 m dock limit is not the central problem. Its V2 compiler allows up to 1,000 m, but its swept road and single reference corridor remain the assumptions. **Update, 27 Dec 2026:** the owner is keeping Track Lab in active use and wants it improved. It is not deprecated. Preserve saved courses and controlled tests.

## Architecture and parallel-work contract

Separate three responsibilities:

1. **World/environment:** arbitrary authored 3D geometry, traversable surfaces, collision, permanent props, materials and landscape. The same world can host several layouts or modes. The environment engine owns creation, generation and editing of this world. It does not generate a race from a spline.
2. **Gameplay layout:** references a world and supplies start grid, directed checkpoint/finish volumes, reset transforms, allowed playable region/kill bounds and optional route guidance. Race, arena and other modes can have different layouts. The race owns progress, rank, gate validation and reset rules.
3. **Navigation and piloting:** consume the layout's guidance and the world's actual traversability; produce ordinary mech inputs. AI owns route choice, local planning, steering, thrust and recovery decisions. Do not write racer position or velocity as a substitute for driving.

The interface below is a **proposed semantic contract for the two agents to agree on**, not a claim that these nodes, names or API calls already exist. No specific file/class naming is mandated. Agree a small testable interface before independently changing shared runtime files.

| Data supplied by environment/layout | Navigation consumes it as |
|---|---|
| World-space collision surfaces and semantic traversability | Ground query, surface height/normal, headroom, edge and obstacle clearance |
| One ordered, open 3D guide (Phase 1), optional width/corridor metadata | General direction and distance along the run; not a physical road or mandatory racing line |
| Directed checkpoint volumes and finish | Ordered progress; accepted entrance/crossing rules shared with player |
| Start grid transforms and safe respawn transforms | Spawn/reset orientation, clearance; no guide-derived reset into a wall or hazard |
| Explicit playable bounds, kill zones; authored jump/landing hints if needed | Distinguish a valid lower route or airborne shortcut from a fall |
| Later: directed route edges with common entrance/rejoin gates, traversal attributes/constraints | Route-specific cost/speed, reachable alternatives and meaningful frame choices |

For Phase 1, a freeform adapter may use the existing Course query contract for compatibility (center, forward, lateral_dir, road_width, nearest_s, delta_s, respawn_xform, surface_at/normal where relevant, in_gap/crosses_gap, off_course, kill_y). Those calls must no longer imply that the guide creates geometry. In new worlds, query real collision geometry at candidate positions, distinguish missing ground from a legal gap, and respect authored bounds. Keep legacy Course / DescentCourse / AuthoredCourse behavior for stock courses; avoid making all existing courses migrate simultaneously. A guide may remain a Path3D or sampled polyline; unlike Track Lab, it must not sweep a physical road, restrict the player to a narrow line, or be the only source of surface height.

The AI workstream may develop against an independently authored minimal test fixture while the environment tool is incomplete. Coordinate changes to race loading, Course interfaces, progress/reset and shared tuning/telemetry with the environment workstream. Do not build a second terrain editor or introduce a competing world format. A tiny scene plus route/gate metadata is sufficient for development.

## Reuse the current engine

Relevant files and historical docs:
- `scripts/course/descent_course.gd`: stock point-to-point Mountain. Open (non-wrapped) station distance, horizontal projection ignoring height in flight, surveyed gaps, safe checkpoint placement. Its generated road, lateral off-course test and road-relative kill height are NOT a general freeform-world model.
- `scripts/course/course.gd`, `scripts/track/authored_course.gd`: existing route and surface query contracts; adapter boundary.
- `scripts/race/race.gd`, `race_pack.gd`: player/rival session, checkpoints, finishes, ranking, reset, telemetry. Review both paths to avoid disagreement.
- `scripts/race/predictive_driver.gd`, `pilot_corridor.gd`, `pilot_blocker_index.gd`, `racing_line.gd`: current predictive controller, local corridor, spatial broad phase, route cache. Preserve short momentum rollouts, occupancy/peer clearance, scheduler/LOD, boost and recovery logic where applicable.
- `scripts/race/fast_driver.gd`, `fast_route.gd`: alternate Fast/Momentum-first policies and shared route data. Current README identifies Predictive (A), Fast (B), Momentum-first (C); don't silently change default policy or remove comparators. Phase 1 may support one selected policy on freeform courses first, with explicit reporting of any unsupported policy; no silent fallback.
- [Predictive pilots](PREDICTIVE_PILOTS.md), [Momentum-first](MOMENTUM_FIRST.md), [Race telemetry](RACE_TELEMETRY.md), [Track Lab findings](TRACK_LAB_FINDINGS.md), [Descent](DESCENT.md). Historical docs may describe retired controls; read current source and saved settings.

Known architectural constraints: `PilotCorridor` currently samples lateral fractions of a single reference corridor with a fixed lane count. Its point queries derive from Course samples or AuthoredCourse.surface_at. Kit blockers compile only if flagged and near the generated road (bottom within about 4 m vertically); geometry up on decks is excluded. Actual physical collision can still exist even if not in the AI blocker list. These facts are plausible contributors to the reported crash, not proof of its cause. A simple wider road may make fixed lateral samples too sparse; expanding the width cap alone does not solve navigation.

## Phase 1 — Guided freeform A-to-B navigation (implement first)

- Use one broad, manually authored guiding route through an arbitrary collision world. Reuse Mountain's open-route progress and predictive driving where appropriate.
- Local planner must identify reachable, collision-clear ground routes under actual mech dimensions and grip/turning capability, infer safe speed from trajectory/terrain and avoid physical obstacles. Include actual bounds/clearance, slopes, edge/drop detection and headroom. Support lateral detours; never require following the guide exactly.
- Build/cache a static traversability/obstacle broad phase or explicit authoring metadata from world collision as appropriate. Use bounded probes/sweeps and local queries; no full-scene scans or dense unbounded raycasts per racer per physics tick. Avoid relying exclusively on an Inspector Obstacle flag or on a nearest road-height check. Bridges/tunnels need clearance-aware representation, not a whole solid bounding box filling an otherwise open passage.
- Handle single-level irregular terrain and wide pads with scattered obstacles, a coherent detour, slopes, and an authored straightforward jump or ramp/landing if required by the first fixture. Overlapping multilevel topology and independent alternative-route planning are Phase 2. Reject unsupported geometry clearly rather than silently driving into it. Do not require fully autonomous flight pathfinding.
- Preserve player-level inertia, steering, drift, hybrid directional thrust, energy/armor, mass/contact, boost and existing reflexive combat. Retain rival aggression, passing/blocking and traffic decisions where safe; optional ranged attacks remain under existing experiment controls. No rank-dependent speed, free energy, bonus grip, teleport-to-line, or AI-only escape impulses. Common explicit checkpoint reset remains permitted with normal penalties; repeated reset/crash loops must be diagnosed.
- On no clear route, slow/stop and replan/attempt a bounded alternate detour; don't repeatedly charge the same solid object or pick a fictitious clear lane. If truly stranded, use normal recovery with a diagnostic reason.
- Checkpoint progression must be grounded in real ordered gate crossings, not nearest-guide projection alone. Airborne passage through an allowed gate is valid per layout; skipped gates, opposite-direction crossings and wrong-level passes must not grant credit. A legal lower route must not count as off-course simply because it lies below a guide. Keep progress ordering and finish rules identical for human and NPC.
- Provide a visual diagnostic mode for guide, current local route, blocked links, relevant collision/surface samples and intended reset. Make it usable by the owner in Godot/playtest build; no permanent overlay clutter by default.

## Owner direction — open rally through designed worlds

The experiment is to move beyond closed circuits toward rally-style racing through spaces with volume, obstacles, elevation and several plausible ways to reach the next race objective. Circuits remain valid layouts/comparison controls. Do not replace a generated road with an invisible compulsory racing line.

One candidate for the next navigation experiment is a designer-authored node graph. Sparse nodes could denote useful route choices, entrances, exits or traversal opportunities; directed connections express potential transitions, not automatically safe paths or prescribed steering. A rival selects a reachable next objective, then the existing local piloting layer chooses and adjusts its trajectory using the actual collision world, its momentum/grip/energy state and traffic. Overtaking, blocking, evasion and contextual aggression should arise from this local interaction rather than requiring an authored combat line. The player is governed by race gates/bounds, not the graph; route choice must not change the rules for progress.

This is a promising hypothesis, **not a settled architecture**. Compare sparse authored alternatives against broader guidance with local routing; adopt a graph only if its added authoring effort buys interesting spatial choices, robust navigation and acceptable runtime cost. Keep the tactical driver separate from route selection and retain the existing comparison policies. First finish the Phase 1 performance and human-playtest work; do not implement general graph search, stacked-level routing or new aggression behavior as part of this checkpoint.

## Phase 2 — Candidate authored alternatives and multilevel routes (after Phase 1 validation)

- If the graph experiment is selected, extend one guide to a small directed route graph. Author explicit split/rejoin connections and ordered common progress gates. Multiple routes can have different geometry/length/elevation; no forced alignment or nearest-XZ switching between stacked decks.
- Choose branch using frame-specific capability, predicted time/risk, clearance, velocity, resource availability and traffic. Keep decisions stable enough to commit and re-evaluate if an alternative becomes blocked; don't oscillate across branches every tick. Allow different pilots/frames to prefer different solutions.
- First validate one ground split around a large obstacle and one optional elevated ramp/landing alternative. Route graph must support ordinary ground detours around elevated or narrow paths, not a scripted mandatory stunt.
- Define comparable race progress at common gates or normalized segment progress between them; raw per-route distance is not directly comparable. Document tie/ranking behavior between gates. Never award progress by teleport/projection to another branch.
- Support legible selected-route and blocked-edge diagnostics. Record route commitment and changes in telemetry; evaluate variety as well as pace.

## Phase 3 — broader interpretation (deferred)

Only expand if the authored route graph proves insufficient: dynamic route discovery or complex aerial pathfinding, environment changes, broader autonomous traversal. Arena/boss AI can reuse low-level piloting and local avoidance, but will have different high-level objectives; no arena/boss implementation required by this handoff. No weapon arsenal, frame rebalance, new handling physics, bespoke production art or progression system in this task.

## Acceptance and evaluation

Use the same saved tuning, physics, course fingerprint and field composition across comparisons. Do not tune the entire game to make the AI pass. Minimum reproducible fixtures and checks:

| Fixture | Pass criteria |
|---|---|
| Legacy Speedway and Shipyard | Existing race/AI behavior, grid, finish and reset probes still pass; report comparable pace/falls/resets separately from new work |
| Legacy Mountain descent | Point-to-point checkpoints/finish, gaps, flight progress and legal resets remain functional |
| Wide freeform empty pad | Human and rivals start, race, cross gates and finish; no compulsory generated physical road or unnecessary brakes on clear ground |
| Staggered ground containers / centerline obstruction | A clear feasible detour is used; no repeated collisions or reset loop on the same static obstacle; verify collision/AI registration in debug display |
| Narrow-but-passable and fully blocked passage | Legitimate path remains usable; blocked plan stops/replans or recovers rather than claiming clearance |
| Simple grade, ramp and legal landing | Actual surface respected; safe resets, legal airborne progress; explicitly report unsupported traversal |
| Ordered gate/bounds checks | No reward for wrong-way, skipped or wrong-level gates; legal alternate elevation not automatically off-course; player and AI share rules |
| Phase 2 split and rejoin | Both feasible routes can be completed; meaningful choice across frames/traffic; coherent progress/ranking and no projection-to-wrong-deck |

Run deterministic isolated probes plus several full races with mixed Light/Medium/Heavy where roster supports it; compare 5 and 8 total racers, then stress 12–16 only when baseline is stable. Existing roster/AI stress, A-to-B/descent, predictive, telemetry and physics probes should remain available. Record actual finish completion, pace distribution, crashes/scrapes/falls, resets and reasons, time stuck, chosen paths, energy/boost use, throttle/brake reasons, and mean/peak navigation work (probe timing is not rendered laptop FPS). Avoid hard performance targets without baseline measurements; profile on equivalent settings, keep shared cached data and staggered work, report real slowdown. Owner human playtest, including the steering/throttle-only benchmark, is required before judging competitiveness or fun. The owner should not need to raise AI speed, change physics or redesign a viable path to accommodate arbitrary AI limitations.

Extend telemetry append-only or version explicitly; preserve prior columns and exports. For new navigation record policy, world/layout ID/fingerprint, route/guide identifiers, plan/blocked/escape/reset reason, relevant local planner timing and candidate/query counts; report whether data is sampled or event-based. Don't flood logs every tick.

## Delivery checkpoints

1. Agree interface and confirm the latest branch/other work; document assumptions and test fixture location. Save the regression scene or request it from the owner if not in repo.
2. Implement and test Phase 1 with the old driver and legacy cases preserved. Send a concise handoff to environment agent: exact scene/data contract, working fixture, unsupported cases, test commands and results.
3. Get owner controlled playtest before Phase 2. Do not prematurely build universal navigation or change all race physics.
4. Phase 2 is a follow-up after Phase 1 proves useful. Record findings and policy choice in living README/docs. Make small reviewable commits on agreed branch; coordinate shared code changes with environment workstream, do not overwrite concurrent changes.

The goal is believable, competitive pilots in a place designed for player freedom, not theoretical optimum pathfinding. A race with varied, readable choices and recoverable mistakes is more valuable than perfect deterministic trajectories.
