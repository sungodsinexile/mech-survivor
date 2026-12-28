extends Resource
## Individual pilot preference data, independent of physics and global AI tuning.
@export var legacy_aggression := 0.75

## Preference for comparable-time rail opportunities; zero disables intentional use.
@export_range(0.0,2.0,0.05) var rail_interest := 1.0


## Weight applied to estimated traversal risk, expressed as a cost in seconds.
## Zero ignores relative risk (hard feasibility checks still apply).
@export_range(0.0,3.0,0.05) var traversal_caution := 1.0
