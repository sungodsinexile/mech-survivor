@tool
extends Node3D
## Key these properties on the "play" animation. Camera paths are relative to this root.
@export var shot := "Camera"
@export_multiline var dialogue := ""
## Optional child pivots, keyed by child name. Values are road point names, @finish, or @wall:
## on the ground beside the nearest tall wall, a little behind the player and facing them.
@export var anchors: Dictionary[String, String] = {}
@export_enum("light","medium","heavy") var speaker_frame := "medium"
@export var slide_speed := 0.0
@export var braking_sparks := false
@export_group("Boss reveal")
## Metres the player skids before stopping at the root of this scene.
@export_range(0,80,1) var skid := 0.0
@export_range(0.1,3,0.05) var skid_seconds := 0.95
## Used while the shot is "Orbit". 0 is the normal chase view, 1 is over the player's shoulder
## looking at Enemy. Key it up to swing round and back to 0 to hand control back without a cut.
@export_range(0,1,0.01) var orbit := 0.0
## Key these. A pose from InterloperModel.POSES, the cannon firing over the player's head, and
## one-off events: "missiles" or "slam" (the blades hit the road and Props are thrown about).
@export var boss_pose := "parked"
## 1 hides the boss in shadow, apart from its lamps and eye.
@export_range(0,1,0.01) var boss_shade := 0.0
@export var gunfire := false
@export var boss_event := ""
## Shows the boss name from the Moment.
@export var title := false
