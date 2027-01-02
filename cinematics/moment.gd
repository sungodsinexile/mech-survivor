@tool
class_name RaceMoment
extends Resource
## Reusable staging instructions. Playback state belongs to the race.
@export var cinematic: PackedScene
## Use the stage Environment keys, retaining the final lighting after release.
@export var animate_lighting := false
@export var skippable := true
## For standalone road cues. The grid already holds racers and pursuit always brakes.
@export var emergency_brake := false
@export var release_caption := ""
@export var silence_music := false
## Optional replacement for the playlist until Escape. Use a looping stream.
@export_group("Pursuit")
@export var chase_music: AudioStream
@export_range(1,5,0.1) var distance_multiplier := 2.6
@export_range(0,20,0.5) var extra_height := 6.0
@export_enum("Left","Right") var flank := 0
## Sideways distance to the boss between attacks. It is about 35 m wide with its blades out.
@export_range(8,60,0.5) var separation := 30.0
## How far behind you it sits when you are slow, and when you are fast.
@export_range(-20,20,0.5) var near_gap := 0.0
@export_range(-10,40,0.5) var far_gap := 18.0

@export_group("Ramming")
## Name above the counter-based health bar when the chase begins.
@export var boss_name := "INTERLOPER"
@export var charges_enabled := true
## Plan an intercept before each reachable marked vehicle. Explicit Ram points always win.
@export var use_ram_targets := true
## Distance from the intended pass to the front of the target, in metres.
@export_range(15,140,1,"suffix:m") var counter_lead := 45.0
## Fallback only. Each number is a fraction of the distance to Escape (0.35 = 35%).
@export var charge_beats := PackedFloat32Array([0.35,0.54,0.73,0.92])
## Dropping back, shutting, and the yellow lane that follows you.
@export_range(0.3,3.0,0.05) var tracking_seconds := 1.1
## From DODGE (the lane turns red and stops) to the boss reaching you.
@export_range(0.2,2.0,0.05) var dodge_seconds := 0.6
## How much faster than you it is going as it passes.
@export_range(40,220,5) var closing_speed := 100.0
@export_range(0.3,3.0,0.05) var recovery_seconds := 0.75
@export_range(0.0,1.0,0.05) var ram_damage := 0.35
## Width of the part that hurts. The painted lane is always 16 m, as wide as the shut blades,
## so anything under 16 is forgiveness.
@export_range(2,16,0.5,"suffix:m") var hit_width := 8.0
@export_range(1,8) var hits_to_disable := 2
## How far outside a wreck the middle of the boss can be and still hit it.
@export_range(0.5,8,0.1) var counter_margin := 2.6
@export_group("Weapons")
@export var weapons_enabled := true
## An empty slot uses the standard pattern. A Ram point can override it.
@export var assault: AssaultPattern
