extends SceneTree
## Remakes the code-made placeholder sounds in sounds/provisional/ from the recipes in
## scripts/audio/sound_synth.gd. The same as "Rebuild synth sounds" on the sound board.
##   godot --headless --path . -s res://tools/bake_synth_sounds.gd [-- --only=countdown]
## Then import them:  godot --headless --path . --import


func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var made := SoundSynth.bake(only)
	print("made %d files" % made.size())
	quit(0 if made.size() > 0 else 1)
