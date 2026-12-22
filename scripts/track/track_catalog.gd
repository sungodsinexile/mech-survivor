@tool
class_name TrackCatalog
extends RefCounted
## Stable identifier = file basename, not display name. Rename display_name freely.
const ROOT := "res://courses/"
const PREFIX := "custom_"
const STOCK := ["original","speedway","ridgeline","technical"]

static func id_for(path: String) -> String:
	if path.get_base_dir()+"/" != ROOT or path.get_extension()!="tscn": return ""
	var slug := path.get_file().get_basename()
	if slug.is_empty() or slug.length()>64: return ""
	for c in slug:
		if not c in "abcdefghijklmnopqrstuvwxyz0123456789_": return ""
	return PREFIX+slug

static func path_for(id: String) -> String:
	if not id.begins_with(PREFIX): return ""
	var path := ROOT+id.trim_prefix(PREFIX)+".tscn"
	return path if id_for(path)==id else ""

static func ids() -> Array[String]:
	var result: Array[String] = []
	for f in ResourceLoader.list_directory(ROOT):
		if f.begins_with("_editor_probe_"): continue
		var id := id_for(ROOT+f)
		if not id.is_empty(): result.append(id)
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

static func compile(id: String) -> TrackGeometry:
	var node := layout(id)
	if node==null: return null
	var data := TrackGeometry.new()
	data.compile(node)
	if not node.transform.is_equal_approx(Transform3D.IDENTITY):
		data.errors.append("Layout root must have identity transform.")
	node.free()
	return data
