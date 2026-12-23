# Track Lab V1 human playtest — three independent workstreams

Owner's test: manually built an oval with an uphill/downhill banked sweeper and a tight open-edge corner. Editor limited desired turn/elevation variety; descent sometimes launched racers and felt stair-stepped/mogul-like. All NPCs went off the outside edge at the tight turn and appeared not to recover. The exact owner scene is not available for reproduction. These observations supersede the earlier assumption that V1 was adequate for movement experimentation.

## 1. Track authoring (current revision)

V1 coupled XYZ in one Catmull-Rom spline, linearly interpolated cross-section, used approximately 4 m samples and two vertices across each road ring. Two full-width flat-shaded triangles per span can create physical diagonal ridges on a twisting, nonplanar road. Changing visual normals cannot fix collision. V1 restricted grade (advisory after first fix), bank to ±15°, minimum road width to 18 m, marker spacing to 12 m, loop length to 300–12000 m and required pack reset width even for solo sessions. Preset sweeper/crest geometry was approximate point insertion rather than a defined arc/profile. The track lab must expose weaknesses, not prevent difficult experiments.

V2 separates horizontal alignment, elevation and cross-section, defines exact arcs and freeform tangent handles, uses subdivided adaptive geometry, continuous surface queries and format-specific validation, and adds open solo experiments and repeatable rolling entries. Keep V1 and stock tracks as controls. See [active guide](TRACK_DESIGNER.md). V2 does not prove all authored surfaces are traversable or establish player handling balance. Existing waypoint/centerline projection still cannot disambiguate arbitrary connected/branching space.

## 2. Movement / ground contact (deferred, do not change in track build)

Observation: racers flew airborne on steep descents; some surfaces felt jagged. Geometry ridges may be a cause, but there could also be contact loss on smooth convex transitions. The current body has a 48° floor angle, 1.6 m floor snap, collision normal driven heading and an existing preservation of prior rising velocity on loss of contact. Do not assume a steep grade is itself a defect: a smooth crest with sufficient convex curvature at speed naturally launches. Ideal horizontal crest contact limit is sqrt(g*R); with saved Light gravity 30 m/s², at 100 m/s that is about 333 m radius. This is a physics approximation, not a claim about actual Godot ground-following.

Next task: compare V1 and V2 on matched alignment/height and entry speeds, then test single-variable changes to slope-transition curvature, bank, floor snapping and contact strategy. Track grounded flags, surface/collision normals, speed, vertical velocity, explicit hop inputs and unintended loss of ground. Consider bounded skating suspension/ground following only if the smoother road still exhibits unwanted departures. Preserve deliberate hops, ballistic launches and landing skill; do not clamp to a centerline or glue to every surface. Test both frames and both handling modes; do not alter tuning in the geometry revision.

## 3. Rival reliability (deferred from track build; independent follow-up underway)

See [Predictive pilots](PREDICTIVE_PILOTS.md) for the implemented experimental comparator and current validation boundaries. The following records the original track-build findings.

Observation: entire pack left an open outer edge. Earlier successful benchmarks on conventional tracks and Autocross Mix only showed those routes are navigable, not general robustness. RacingLine samples roughly every 12 m; curvature/cost and RacingDriver steering largely flatten movement to XZ. The backward braking envelope addresses line curvature but not predicted departures based on actual lateral momentum, width changes, grades/vertical curvature or banking. Clamped local offsets do not ensure a feasible trajectory to a target. Relying on exterior walls conceals bad approaches.

Correction: NPC reset code DOES exist (RacePack connects each rival's fell signal to _respawn; low speed for >4 s also resets). User's observed failure is unresolved, not evidence of absent code. Current RacerMech falls after dropping 15 m below tracked course elevation; nearest progress may jump, high-speed falling may not trigger stuck detection, fixed reset lanes may be blocked, or rivals may retry an impossible approach. place_at also does not explicitly clear every planning/contact state. Instrument fall detection, reset reason/position, post-reset state, repeated failures and checkpoint correctness before changing recovery.

Next task: use V2 geometry queries to plan safe feasible trajectories from actual velocity; account for available grip/yaw, braking distance, boundaries, obstacles, peers, vertical curvature/bank and resource budget. First robust conservative solo completion on viable new tracks and reliable fall recovery, then traffic passing and higher-risk behavior. Compare both chassis and committed tune; intentional risk/failure is allowed, permanent stranding is not. AI may only use existing player inputs and resource/physics rules. No invisible grip/speed bonus, no rail confinement, no auto-recovery that gives an unfair advantage. Do not infer frame balance from current AI policy.

## Evidence / boundaries

Separate geometry correctness tests from contact behavior and rival policy tests. A collision raycast, successful automated lap or source roundtrip does not establish human ride quality. Keep the owner’s real track as a future reproduction case if shared. Track V2 revision changes course/session infrastructure only, not RacerMech, tuning, contact or AI controllers.
