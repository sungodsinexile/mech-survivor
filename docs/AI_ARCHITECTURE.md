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
