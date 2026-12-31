@tool
class_name AssaultPattern
extends Resource
## Optional lead-in to a Ram. Durations are ceilings. The ram always has priority.
@export_range(0,4,0.05) var burst_seconds := 1.15
@export_range(2,18,1) var rounds_per_second := 9
## The cannon falls behind a fast pilot and walks onto a slow one.
@export_range(0.05,1,0.05) var aim_lag := 0.32
@export_range(0,0.05,0.001) var round_damage := 0.006
@export_range(0,5,1) var missile_count := 3
@export_range(0.5,2,0.05) var flight_seconds := 0.9
@export_range(0,0.3,0.01) var stagger_seconds := 0.09
@export_range(1,10,0.25) var blast_radius := 4.5
## A salvo can damage the player only once.
@export_range(0,0.3,0.01) var volley_damage := 0.1
@export_range(0,1,0.05) var quiet_seconds := 0.2
