extends SceneTree
## Adds sounds to sounds/sound_board.tscn without touching the mix you have.
##   godot --headless --path . -s res://tools/add_board_sounds.gd
## (Edit NEW below. A sound with no files yet shows "(no files)" in the mixer and
## falls back to the sound named in Sfx.FALLBACK until you add some.)

const NEW := [
	# category, name, key, bus, volume dB, positional, range, jitter, gap, polyphony, notes
	["Boss", "chomp", "chomp", "Boss", 0.0, true, 900, 0.0, 0.5, 1, "The mouth SNAPS shut (CHOMPED if you're in it). Falls back to slam_impact."],
	["Boss", "burst", "flare_burst", "Boss", 0.0, true, 800, 0.0, 0.5, 1, "The flare stacks erupt (the BURST). Falls back to slam_impact."],
	["Boss", "blast", "siphon_blast", "Boss", 0.0, true, 900, 0.0, 0.5, 1, "The siphon fires its jet (the BLAST). Falls back to slam_impact."],
]


func _init() -> void:
	var path := "res://sounds/sound_board.tscn"
	var board: SoundBoard = (load(path) as PackedScene).instantiate()
	var added := []
	for s in NEW:
		if board.find_child(s[1], true, false) != null:
			continue
		var cat := board.get_node_or_null(String(s[0]))
		if cat == null:
			cat = Node.new()
			cat.name = s[0]
			board.add_child(cat)
			cat.owner = board
		var e := SoundEvent.new()
		e.name = s[1]
		e.key = s[2]
		e.bus = s[3]
		e.volume_db = s[4]
		e.positional = s[5]
		e.range_m = s[6]
		e.pitch_jitter = s[7]
		e.min_gap = s[8]
		e.max_polyphony = s[9]
		e.notes = s[10]
		cat.add_child(e)
		e.owner = board
		added.append(s[1])
	board.sync()
	var ps := PackedScene.new()
	ps.pack(board)
	print("added ", added, " save err ", ResourceSaver.save(ps, path))
	quit()
