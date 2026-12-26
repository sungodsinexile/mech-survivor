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

static func ids() -> Array[String]:
	var result: Array[String] = []
	for path in paths():
		var id := id_for(path)
		if not id.is_empty():
			var root := layout(id)
			if root != null:
				result.append(id)
				root.free()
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
	var node := layout(id)
	if node==null: return id
	var value := node.display_name
	node.free()
	return value

static func menu_title(id: String) -> String:
	# Inherited scenes often retain their parent's display_name. Always
	# identify the actual file so both courses remain distinguishable.
	return "%s — %s" % [title(id),path_for(id).trim_prefix(ROOT).get_basename()]

static func compile(id: String) -> TrackGeometry:
	var node := layout(id)
	if node==null: return null
	var data := TrackGeometry.new()
	data.compile(node)
	data.source_id=id
	if not node.transform.is_equal_approx(Transform3D.IDENTITY):
		data.errors.append("Layout root must have identity transform.")
	node.free()
	return data
