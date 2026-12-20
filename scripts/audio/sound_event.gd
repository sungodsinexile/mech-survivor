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

var last_play := -99.0
