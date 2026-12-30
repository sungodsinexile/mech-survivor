class_name FreeformCatalog
extends RefCounted
const ROOT := "res://layouts/"
const PREFIX := "freeform_"

static func id_for(path: String) -> String:
	if not path.begins_with(ROOT) or path.get_extension()!="tscn": return ""
	var stem := path.trim_prefix(ROOT).get_basename()
	if stem.contains("/") or stem.contains("..") or stem.is_empty(): return ""
	return PREFIX+stem.uri_encode()

static func path_for(id: String) -> String:
	if not id.begins_with(PREFIX): return ""
	var p := ROOT+id.trim_prefix(PREFIX).uri_decode()+".tscn"
	return p if id_for(p)==id else ""

static func layout(id: String) -> FreeformLayout:
	var path := path_for(id)
	if path.is_empty() or not ResourceLoader.exists(path): return null
	var p := ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if p == null: return null
	var node := p.instantiate()
	if node is FreeformLayout: return node
	node.free()
	return null

static func ids() -> Array[String]:
	var out: Array[String] = []
	var files := DirAccess.get_files_at(ROOT)
	for f in ResourceLoader.list_directory(ROOT):
		if not files.has(f): files.append(f)
	for file in files:
		var id := id_for(ROOT+file)
		if id.is_empty(): continue
		var l := layout(id)
		if l != null:
			out.append(id)
			l.free()
	out.sort()
	return out

static func title(id: String) -> String:
	var l := layout(id)
	if l == null: return id
	var name_ := l.display_name
	l.free()
	return name_

static func revision(id: String) -> String:
	var l := layout(id)
	if l == null: return ""
	var file_hash := FileAccess.get_sha256(path_for(id))
	if l.world != null: file_hash += FileAccess.get_sha256(l.world.resource_path)
	l.free()
	return file_hash.sha256_text().substr(0,20)
