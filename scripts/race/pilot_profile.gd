extends Resource
## Individual pilot preference data, independent of physics and global AI tuning.
@export var legacy_aggression := 0.75

## Preference for comparable-time rail opportunities; zero disables intentional use.
@export_range(0.0,2.0,0.05) var rail_interest := 1.0
