@tool
class_name TrackCatalog
extends RefCounted
## Stable identifier = file basename, not display name. Rename display_name freely.
const ROOT := "res://courses/"
const PREFIX := "custom_"
const STOCK := ["original","speedway","ridgeline","technical","descent"]

static func id_for(path: String) -> String:
	if path.get_base_dir()+"/" != ROOT or path.get_extension()!="tscn": return ""
	var slug := path.get_file().get_basename()
	# Ordinary Godot filenames (including capitals, spaces and hyphens) are
	# valid. Encode the stem for safe filenames in ghost storage.
	if slug.is_empty() or slug.begins_with(".") or slug.ends_with(".") or slug != slug.strip_edges(): return ""
	for c in slug:
		if c in '<>:"/\\|?*' or c.unicode_at(0)<32: return ""
	return PREFIX+slug.uri_encode()

static func path_for(id: String) -> String:
	if not id.begins_with(PREFIX): return ""
	var path := ROOT+id.trim_prefix(PREFIX).uri_decode()+".tscn"
	return path if id_for(path)==id else ""

static func ids() -> Array[String]:
	var result: Array[String] = []
	# The native filesystem sees newly saved scenes even before Godot's
	# resource index refreshes. Packaged exports still use ResourceLoader.
	var files := DirAccess.get_files_at(ROOT)
	for f in ResourceLoader.list_directory(ROOT):
		if not files.has(f): files.append(f)
	for f in files:
		if f.begins_with("_editor_probe_"): continue
		var id := id_for(ROOT+f)
		if not id.is_empty():
			var root := layout(id)
			if root != null:
				result.append(id)
				root.free()
	result.sort()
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
	return "%s — %s" % [title(id),path_for(id).get_file().get_basename()]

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
