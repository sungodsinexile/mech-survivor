@tool
class_name TrackCatalog
extends RefCounted
## Stable identifier = file basename, not display name. Rename display_name freely.
const ROOT := "res://courses/"
const PREFIX := "custom_"
const STOCK := ["original","speedway","ridgeline","technical","descent"]

static func id_for(path: String) -> String:
	if not path.begins_with(ROOT) or path.get_extension()!="tscn": return ""
	# Path below res://courses/ without the extension. Subfolders are fine; the slash is
	# percent-encoded with everything else, so IDs stay safe as ghost filenames.
	var slug := path.trim_prefix(ROOT).get_basename()
	# Ordinary Godot filenames (including capitals, spaces and hyphens) are
	# valid. Encode the stem for safe filenames in ghost storage.
	for part in slug.split("/"):
		if part.is_empty() or part.begins_with(".") or part.ends_with(".") or part != part.strip_edges(): return ""
		for c in part:
			if c in '<>:"/\\|?*' or c.unicode_at(0)<32: return ""
	return PREFIX+slug.uri_encode()

static func path_for(id: String) -> String:
	if not id.begins_with(PREFIX): return ""
	var path := ROOT+id.trim_prefix(PREFIX).uri_decode()+".tscn"
	return path if id_for(path)==id else ""

## Keep only menu labels, never live layouts, geometry or bulk scene resources.
static var _labels := {}


static func _label(id: String) -> Variant:
	var path := path_for(id)
	if path.is_empty() or not ResourceLoader.exists(path): return null
	var file := FileAccess.open(path,FileAccess.READ)
	var stamp := [FileAccess.get_modified_time(path),file.get_length()] if file else []
	var cached: Dictionary = _labels.get(path,{})
	if cached.get("stamp") == stamp: return cached.title
	var value: Variant = null
	if file != null:
		value = _text_title(file)
	# Packed exports, inherited scenes and unfamiliar text layouts use the engine.
	if value == null:
		var node := layout(id)
		if node == null: return null
		value = node.display_name
		node.free()
	if stamp.is_empty() or stamp[0] < Time.get_unix_time_from_system()-2:
		_labels[path] = {"stamp":stamp,"title":value}
	return value


## Recognize only the ordinary Godot text root with a direct TrackLayout script.
## Avoid parsing embedded triangle arrays or loading models just to populate a menu.
static func _text_title(file: FileAccess) -> Variant:
	var text := file.get_as_text()
	if not text.begins_with("[gd_scene "): return null
	var root := text.find("\n[node ")
	if root < 0: return null
	var end := text.find("\n[",root+1)
	var header := text.substr(root+1,(end-root-1) if end>=0 else -1)
	if not header.get_slice("\n",0).contains('type="Node3D"'): return null
	var script_key := '\nscript = ExtResource("'
	var script_at := header.find(script_key)
	if script_at < 0: return null
	var key := header.substr(script_at+script_key.length()).get_slice('"',0)
	var source := 'path="res://scripts/track/track_layout.gd" id="'+key+'"]'
	var declared := text.find(source)
	if declared < 0 or declared >= root: return null
	var prefix := "\ndisplay_name = "
	var field := header.find(prefix)
	if field < 0: return null
	var line := header.substr(field+prefix.length()).get_slice("\n",0).strip_edges()
	if not line.begins_with('"') or not line.ends_with('"'): return null
	var parsed: Variant = JSON.parse_string(line)
	return parsed if parsed is String else null


static func ids() -> Array[String]:
	var result: Array[String] = []
	for path in paths():
		var id := id_for(path)
		if not id.is_empty() and _label(id) != null: result.append(id)
	result.sort()
	return result

## Every saved scene under res://courses/, subfolders included. Does not open them.
static func paths(folder := ROOT) -> Array[String]:
	var result: Array[String] = []
	# The native filesystem sees newly saved scenes even before Godot's
	# resource index refreshes. Packaged exports still use ResourceLoader,
	# which lists subfolders with a trailing slash.
	var entries := DirAccess.get_files_at(folder)
	for sub in DirAccess.get_directories_at(folder): entries.append(sub+"/")
	for entry in ResourceLoader.list_directory(folder):
		if not entries.has(entry): entries.append(entry)
	for entry in entries:
		if entry.begins_with(".") or entry.begins_with("_editor_probe_"): continue
		if entry.ends_with("/"): result.append_array(paths(folder+entry))
		elif entry.get_extension()=="tscn": result.append(folder+entry)
	return result

static func layout(id: String) -> TrackLayout:
	var path := path_for(id)
	if path.is_empty() or not ResourceLoader.exists(path): return null
	var packed := ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed==null: return null
	var node := packed.instantiate()
	if not node is TrackLayout:
		node.free()
		return null
	return node

static func title(id: String) -> String:
	var value: Variant = _label(id)
	return id if value == null else str(value)

static func menu_title(id: String) -> String:
	# Inherited scenes often retain their parent's display_name. Always
	# identify the actual file so both courses remain distinguishable.
	return "%s — %s" % [title(id),path_for(id).trim_prefix(ROOT).get_basename()]

static func compile(id: String) -> TrackGeometry:
	var node := layout(id)
	if node==null: return null
	var data := compile_layout(id,node)
	node.free()
	return data

## Caller owns the instance and can reuse its scenery for the race.
static func compile_layout(id: String, node: TrackLayout) -> TrackGeometry:
	if node == null: return null
	var data := TrackGeometry.new()
	data.compile(node)
	data.source_id=id
	if not node.transform.is_equal_approx(Transform3D.IDENTITY):
		data.errors.append("Layout root must have identity transform.")
	return data
