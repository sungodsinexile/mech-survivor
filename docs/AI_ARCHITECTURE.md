# Racer AI composition
Track Lab is the active authoring workflow for both circuits and point-to-point races.
Freeform navigation remains an experiment, not a dependency of the racing roadmap.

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
