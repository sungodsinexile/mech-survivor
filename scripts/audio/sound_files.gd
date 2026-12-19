@tool
class_name SoundFiles
## Finds every audio file in the project and groups them by key: the file name
## minus its trailing number. punch_01.wav … punch_04.wav are four variants of
## "punch". Folders with a .gdignore (like _originals) and tests/docs/tools are
## skipped.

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
