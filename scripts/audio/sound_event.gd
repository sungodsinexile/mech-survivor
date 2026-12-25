@tool
class_name SoundEvent
extends AudioStreamPlayer
## One sound in the game, as a node on the sound board (sounds/sound_board.tscn).
## The NODE NAME is what the game asks for (Sfx.play("punch")). Mix it here:
##   Volume Db   — its level (the main thing you'll touch)
##   Bus         — which mixer group it goes through (Flight, Combat, …)
##   Max Polyphony — how many copies can overlap
## Tick "Playing" in the Inspector to preview it. The stream is an
## AudioStreamRandomizer filled from every file named <key>_NN by the board's
## "Sync audio files" button.

## Files named <key>_01, <key>_02 … are this sound's variants.
@export var key := ""
## 3D: heard from where it happens (louder near, panned). Off: always the same level.
@export var positional := false
## For positional sounds: roughly how far away (m) it's still clearly heard.
@export_range(10.0, 3000.0, 10.0) var range_m := 220.0
## Random pitch per play, e.g. 0.07 = ±7%. Stops repeats sounding robotic.
@export_range(0.0, 0.5, 0.01) var pitch_jitter := 0.0
## Ignore a repeat within this many seconds (stops a mash stacking up).
@export_range(0.0, 3.0, 0.01) var min_gap := 0.0
## A loop the game drives itself (engine, wind, the Cutter…), not a one-shot.
@export var loop := false
## When it plays, and what it's for.
@export_multiline var notes := ""

@export_group("Stand-in")
## No files of its own yet? Play this key's files (or one file: "clang_02") instead, shaped by the settings here
## plus the node's own Pitch Scale and Bus. The moment real files named <key>_NN exist,
## "Sync audio files" switches to them and clears the shaping.
@export var borrow := ""
## Set by the sync: true while this sound is using borrowed files.
@export var stand_in := false
## The bus to go back to once real files arrive (stand-ins often sit on an effect bus).
@export var home_bus := &""
## Stop after this many seconds (0 = play it all). Turns a long recording into a short hit.
@export_range(0.0, 5.0, 0.01) var cut := 0.0
## Fade out over this long at the cut.
@export_range(0.01, 2.0, 0.01) var release := 0.08
## Start at a random point between these two times (s). For slicing different hits out of
## one long recording, and so several copies of a loop don't run in step. (0, 0) = the start.
@export var start_between := Vector2.ZERO
## Other sounds on the board to play at the same moment.
@export var also: PackedStringArray = []

var last_play := -99.0


## Does it need trimming, or can it simply be played?
func trimmed() -> bool:
	return cut > 0.0 or start_between.y > 0.0


func start_point() -> float:
	return randf_range(start_between.x, start_between.y)


## Real recordings have arrived: drop everything that was only there to disguise others.
func retire_stand_in() -> void:
	stand_in = false
	pitch_scale = 1.0
	cut = 0.0
	start_between = Vector2.ZERO
	also = PackedStringArray()
	if home_bus != &"":
		bus = home_bus
