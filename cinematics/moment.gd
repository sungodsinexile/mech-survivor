@tool
class_name RaceMoment
extends Resource
## Reusable staging instructions. Playback state belongs to the race.
@export var cinematic: PackedScene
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
@export_range(8,30,0.5) var separation := 12.0
@export_range(2,20,0.5) var near_gap := 7.0
@export_range(8,40,0.5) var far_gap := 16.0
