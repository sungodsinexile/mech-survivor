extends SceneTree
## Moves sounds out of the board's "New" group into their categories, with the
## right bus and settings, keeping the volume you set.
##   godot --headless --path . -s res://tools/file_new_sounds.gd

## name: [category, bus, positional, range, loop, jitter, gap, polyphony, notes]
const FILE := {
	"boost_kick": ["Flight", "Flight", false, 0, false, 0.05, 0.4, 1, "The moment you cross into boost (the burner lighting)."],
	"drift": ["Flight", "Flight", false, 0, true, 0.0, 0.0, 1, "Loop while drifting (L2 held with the stick)."],
	"drift_boost": ["Flight", "Flight", false, 0, false, 0.05, 0.2, 2, "Letting go of a drift that turned you: DRIFT BOOST."],
	"flyby": ["Flight", "Flight", false, 0, false, 0.08, 0.25, 2, "CLOSE CALL / THREAD THE NEEDLE: passing close to rock or a shot."],
	"spin": ["Combat", "Combat", false, 0, false, 0.06, 0.1, 2, "The SPIN attack (attacking out of a drift)."],
	"overdrive": ["Combat", "Combat", false, 0, false, 0.0, 0.5, 1, "Overdrive fires (L3): the blink-chain."],
	"player_death": ["Player", "Player", false, 0, false, 0.0, 1.0, 1, "MECH DOWN."],
	"flare_dump": ["Boss", "Boss", true, 800, false, 0.0, 0.5, 1, "The BURST: the flare stacks erupt after their tell."],
	"flare_blast": ["Boss", "Boss", true, 900, false, 0.0, 0.5, 1, "The BLAST: the siphon fires its jet along the locked line."],
}


func _init() -> void:
	var path := "res://sounds/sound_board.tscn"
	var board: SoundBoard = (load(path) as PackedScene).instantiate()
	var moved := []
	for n in FILE:
		var e: SoundEvent = board.find_child(n, true, false)
		if e == null:
			continue
		var f: Array = FILE[n]
		var cat := board.get_node_or_null(String(f[0]))
		if e.get_parent() != cat and cat != null:
			e.get_parent().remove_child(e)
			cat.add_child(e)
			e.owner = board
			moved.append(n)
		e.bus = f[1]
		e.positional = f[2]
		e.range_m = maxf(float(f[3]), 10.0)
		e.loop = f[4]
		e.pitch_jitter = f[5]
		e.min_gap = f[6]
		e.max_polyphony = f[7]
		e.notes = f[8]
	# the old empty slots are superseded by the user's files
	for nm in ["burst", "blast"]:
		var old := board.find_child(nm, true, false)
		if old != null and (old.stream == null or (old.stream is AudioStreamRandomizer and (old.stream as AudioStreamRandomizer).streams_count == 0)):
			old.get_parent().remove_child(old)
			old.free()
			moved.append("(removed empty %s)" % nm)
	var newcat := board.get_node_or_null("New")
	if newcat != null and newcat.get_child_count() == 0:
		board.remove_child(newcat)
		newcat.free()
	var ps := PackedScene.new()
	ps.pack(board)
	print("filed ", moved, " save err ", ResourceSaver.save(ps, path))
	quit()
