@tool
class_name SoundFiles
## Finds every audio file in the project and groups them by key: the file name
## minus its trailing number. punch_01.wav … punch_04.wav are four variants of
## "punch". Folders with a .gdignore (like _originals) and tests/docs/tools are
## skipped.

## Sounds made by code (see SoundSynth). They only count while a key has nothing better.
const SYNTH_DIR := "res://sounds/provisional"
const EXTS := ["wav", "ogg", "mp3"]
const SKIP_DIRS := ["tests", "docs", "tools", "addons", "scripts", "scenes", "shaders", "materials", "data"]


static func key_of(file_name: String) -> String:
	var stem := file_name.get_basename().to_lower().strip_edges()
	var re := RegEx.create_from_string("[ _-]*\\(?\\d+\\)?$")
	return re.sub(stem, "").strip_edges()


## key -> sorted Array of res:// paths
static func scan(root := "res://") -> Dictionary:
	var out := {}
	_scan_dir(root, out)
	for k in out:
		(out[k] as Array).sort()
	return out


static func _scan_dir(path: String, out: Dictionary) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			var sub := path.path_join(f)
			if not f.begins_with(".") and not f.begins_with("_") and not f in SKIP_DIRS and not FileAccess.file_exists(sub.path_join(".gdignore")):
				_scan_dir(sub, out)
		else:
			var name := f.trim_suffix(".import").trim_suffix(".remap")
			if name.get_extension().to_lower() in EXTS:
				var key := key_of(name)
				var full := path.path_join(name)
				if not out.has(key):
					out[key] = []
				if not full in out[key]:
					out[key].append(full)
		f = d.get_next()


## Real recordings replace synthesised ones: drop the code-made files of any key that has both.
static func prefer_recorded(found: Dictionary) -> Dictionary:
	for k in found:
		var real: Array = (found[k] as Array).filter(func(p): return not String(p).begins_with(SYNTH_DIR))
		if not real.is_empty():
			found[k] = real
	return found


## Every variant of a key ("clang"), or the one file with that name ("clang_02").
static func named(found: Dictionary, what: String) -> Array:
	if found.has(what):
		return found[what]
	return found.get(key_of(what), []).filter(func(p): return String(p).get_file().get_basename() == what)


## Is this stream one of the code-made ones?
static func is_synth(st: AudioStream) -> bool:
	if st is AudioStreamRandomizer:
		var r := st as AudioStreamRandomizer
		return r.streams_count > 0 and is_synth(r.get_stream(0))
	return st != null and st.resource_path.begins_with(SYNTH_DIR)


## An AudioStreamRandomizer holding every variant of a key (no repeats).
static func randomizer(paths: Array, pitch_jitter := 0.0) -> AudioStreamRandomizer:
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	r.random_pitch = 1.0 + pitch_jitter
	for p in paths:
		var st = load(p)
		if st is AudioStream:
			r.add_stream(-1, st)
	return r
