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
## The closest the camera sits during the chase, as a multiple of its normal distance at speed.
@export_range(1,15,0.1,"or_greater") var distance_multiplier := 2.6
## Metres above the normal camera height.
@export_range(0,100,0.5,"or_greater","or_less","suffix:m") var extra_height := 6.0
## Pull back and up on its own, as far as it takes to keep the boss in shot: all of it when it is
## near, part of it when it is far behind. Off leaves the camera at the two settings above.
@export var keep_boss_in_shot := true
## The furthest the camera may go to do that. Raise it to see more of the boss, lower it to keep
## the racer bigger.
@export_range(40,250,1,"or_greater","suffix:m") var furthest_camera := 80.0
## How much of the boss to keep in shot at its furthest. 1 is all of it.
@export_range(0.1,1.0,0.05) var far_share := 0.4
@export_enum("Left","Right") var flank := 0
## Clear road between you and the boss's near side between attacks.
@export_range(0,80,0.5,"or_greater","suffix:m") var separation := 13.0
## How far behind you it sits when you are slow, and when you are fast.
@export_range(-60,60,0.5,"or_greater","or_less","suffix:m") var near_gap := 0.0
@export_range(-60,120,0.5,"or_greater","or_less","suffix:m") var far_gap := 18.0

@export_group("Driving")
## How much it moves about between attacks: surging ahead, swinging wide, cutting across you.
## 0 stays beside you. 1 is never still.
@export_range(0,1,0.05) var restlessness := 0.6
## How often it takes a swipe at you with a blade. It rears up first. 0 never does.
@export_range(0,1,0.05) var swipe_chance := 0.5
## Armor a swipe costs, as a share of a full bar. It also shoves you sideways. It can't finish you.
@export_range(0,0.5,0.01) var swipe_damage := 0.1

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
## The furthest it drops behind you to line up. Nearer keeps it better in shot. It does not change
## when it reaches you or how fast it is going.
@export_range(20,120,1,"or_greater","suffix:m") var lineup_distance := 46.0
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
## The freeze, slow motion and flash when it hits a wreck. 0 leaves only the explosion.
@export_range(0,1.5,0.05) var impact_punch := 1.0
@export_group("Weapons")
@export var weapons_enabled := true
## An empty slot uses the standard pattern. A Ram point can override it.
@export var assault: AssaultPattern
