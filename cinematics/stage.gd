@tool
extends Node3D
## Key these properties on the "play" animation. Camera paths are relative to this root.
@export var shot := "Camera"
@export_multiline var dialogue := ""
## Optional child pivots, keyed by child name. Values are road point names or @finish.
@export var anchors: Dictionary[String, String] = {}
@export_enum("light","medium","heavy") var speaker_frame := "medium"
@export var slide_speed := 0.0
@export var braking_sparks := false
