@tool
class_name SoundBoard
extends Node
## The sound board: every sound in the game as a SoundEvent node, grouped by
## category. Open sounds/sound_board.tscn in the editor to mix.
##
## Adding sounds: drop files named <key>_NN.wav (ogg, mp3) anywhere in the
## project, let the editor import them, then press "Sync audio files" in this
## node's Inspector. Existing sounds get the new variants; new keys appear as
## nodes under "New". Volumes you've set are never touched.

@export_tool_button("Sync audio files", "Reload") var sync_button = sync
@export_tool_button("Stop all previews", "Stop") var stop_button = stop_all
## After changing a recipe in scripts/audio/sound_synth.gd: remake the code-made sounds.
@export_tool_button("Rebuild synth sounds", "AudioStreamGenerator") var synth_button = rebuild_synth


func events() -> Array[SoundEvent]:
	var out: Array[SoundEvent] = []
	_collect(self, out)
	return out


func _collect(n: Node, out: Array[SoundEvent]) -> void:
	for c in n.get_children():
		if c is SoundEvent:
			out.append(c)
		_collect(c, out)


## Refill every sound's variants from the files on disk; add nodes for new keys.
func sync() -> Dictionary:
	var files := SoundFiles.prefer_recorded(SoundFiles.scan())
	var used := {}
	var missing: Array[String] = []
	for e in events():
		var k := e.key if e.key != "" else String(e.name)
		e.key = k
		used[k] = true
		if files.has(k):
			e.stream = SoundFiles.randomizer(files[k], e.pitch_jitter)
			if e.stand_in:
				e.retire_stand_in()
		elif e.borrow != "" and not SoundFiles.named(files, e.borrow).is_empty():
			e.stream = SoundFiles.randomizer(SoundFiles.named(files, e.borrow), e.pitch_jitter)
			e.stand_in = true
		else:
			missing.append("%s (%s)" % [e.name, k])
	var added: Array[String] = []
	var owner_node: Node = self
	if Engine.is_editor_hint() and get_tree() != null and get_tree().edited_scene_root != null:
		owner_node = get_tree().edited_scene_root
	for k in files:
		if used.has(k):
			continue
		var cat := get_node_or_null("New")
		if cat == null:
			cat = Node.new()
			cat.name = "New"
			add_child(cat)
			cat.owner = owner_node
		var e := SoundEvent.new()
		e.name = k
		e.key = k
		e.volume_db = -10.0
		e.bus = "SFX"
		e.stream = SoundFiles.randomizer(files[k])
		e.notes = "New: found on disk. The game doesn't play it until code asks for \"%s\"." % k
		cat.add_child(e)
		e.owner = owner_node
		added.append(k)
	var msg := "Sound board synced: %d sounds, %d new %s, %d with no files %s" % [events().size(), added.size(), str(added), missing.size(), str(missing)]
	print(msg)
	return {"added": added, "missing": missing, "message": msg}


func rebuild_synth() -> void:
	var made := SoundSynth.bake()
	print("Rebuilt %d synth sounds in %s" % [made.size(), SoundFiles.SYNTH_DIR])
	if Engine.is_editor_hint():
		Engine.get_singleton("EditorInterface").get_resource_filesystem().scan()


func stop_all() -> void:
	for e in events():
		e.stop()
