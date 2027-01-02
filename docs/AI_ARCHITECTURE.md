# Racer AI composition
Track Lab is the active authoring workflow for both circuits and point-to-point races.
Freeform navigation remains an experiment, not a dependency of the racing roadmap.

Current priority: [competitive AI and momentum preservation](COMPETITIVE_AI.md).
Further traversal work (rails, branches, generalized freeform) is frozen;
retain its existing components and behavior while validating racing competence.

**Default since 31 Dec 2026:** Momentum preview (D), on every Track Lab course including open ground.
Predictive (A) stays selectable until the owner has raced against D. Freeform worlds still need A,
so choose it in Session before launching one with rivals.

**Assistance rule (owner, 31 Dec 2026):** a rival the player has caught must never pull away by
unnatural means. Help from behind is fine. `RacePack._can_rejoin` is the first use: a rival that
fails twice from one checkpoint restarts at the next one, already rolling, only if that is at least
150 m behind the player. Otherwise it restarts as before. This replaces the blanket ban on
catch-up in older documents.

- Course / authored track: actual road, gates, collision, race-clock movers and rails.
- RacingLine: shared geometric reference. PilotEnvironment: race-local static index,
  dynamic perception and scheduling. PilotCorridor: local route geometry.
- PredictiveDriver and FastDriver: policy orchestration and telemetry. Their
  ground/air/fast movement controllers translate decisions into ordinary racer
  input; RacerMech remains the physics authority.
- PilotProfile: per-driver preference resource, separate from frame statistics
  and global AI comparison settings. Currently carries existing aggression only.
- Future passes: timed moving-object perception, rail entry/exit opportunities,
  frame-aware racecraft, personality preferences and tuning. Keep these separate
  from the movement controller; avoid alternate NPC physics or rubber banding.

Preserve existing policy comparisons and race telemetry. Validate on static
courses before attributing performance differences to a new tactic.

## Timed obstacle awareness (initial pass)
PilotDynamicHazards collects collision shapes under race-clock Movers once.
It predicts slide/spin transforms, including nested transforms, from the same
pose function as the physics scene. A lifetime swept bound rejects distant
queries; conservative 125 ms bins are cached and shared across pilots.
Only time-overlapping sections of candidate movement are compared. The
predictive policy checks this in its physics rollouts. The reactive policies
forecast a bounded ground route, try lateral alternatives if traffic allows,
and otherwise cap speed using braking distance. Static route geometry no
longer treats explicit moving blockers as permanently parked at rest.
Respawn lane checks also consider current moving collision.

This is deterministic authored-motion anticipation, not learning, arbitrary
dynamic rigid-body perception or an alternate physics system. Bounds may
overestimate rotating/irregular objects. Registration is race-start only;
airborne landing forecasts, moving-platform riding, grind entry/exit and
personality tuning are future work. Existing legacy jump policy is unchanged.
Use the shipyard obstacle test for real playtesting and
tests/dynamic_hazard_probe.gd for isolated time/clearance/lane regression.

## Intentional rail opportunities (first pass)

Stationary authored rails can be discovered without adding new Track Lab markers.
The race-local catalogue tests both directions, samples progress and road width,
checks static collision, and rejects steep/reversing rails, gaps, long detours
and unaligned exits. It is prewarmed during driver setup and shared by the two ground-policy
families. This deliberately supports simple forward rails within the race volume,
not arbitrary off-road shortcuts or checkpoint skipping.

The per-pilot rail controller evaluates approach distance and lateral correction,
estimated relative path length, ordinary hop feasibility for the pilot's frame,
moving-obstacle timing and local traffic. A comparable-time option has a small
rail preference controlled by PilotProfile.rail_interest (zero disables deliberate
approaches). This is an initial heuristic, not a full race-time route solver.

Approach uses normal steering/throttle/brake, with an ordinary one-tick jump
request for a low elevated rail only when the expected hop trajectory
can reach its entry. The existing RacerMech capture, momentum projection,
collision and natural exit are untouched. During grinding, ordinary throttle
and a following-distance cap apply. A missed or blocked attempt releases
control back to the established road/air policy with a short retry cooldown.

Telemetry appends intent state, attempt and capture counts, and last fallback
reason to the existing physical rail-mount/exit records. Test:
`--course=speedway --shared-tuning --test=res://tests/pilot_rail_probe.gd`.
No moving rails, big jumps, corkscrews, powered airborne approaches, transfers
or general branch planning are promised by this first pass.

Playtest course: **AI Rail Lab** (`courses/ai_rail_lab.tscn`) is a straight
A-to-B race with a centered rail, an offset rail and a low elevated rail.
No existing course or rail asset is changed. The larger Shipyard test's
off-road/high/descending rails are intentionally out of scope for this
conservative catalogue and remain available to players.
Run the pack regression with
`--course=custom_ai_rail_lab --pack --racers=5 --shared-tuning --ai=momentum --test=res://tests/pilot_rail_pack_probe.gd`
or replace momentum with predictive. The regression checks catalogue size,
intentional capture, actual traversal and checkpoint-validated finishes.
