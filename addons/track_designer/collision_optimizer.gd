@tool
extends RefCounted
## Keep the editable layout as text. Only externalize substantial local triangle soups.
const MIN_VERTICES := 1024


static func candidates(track: TrackLayout) -> Dictionary:
	var groups := {}
	for node: CollisionShape3D in track.find_children("*","CollisionShape3D",true,true):
		var shape := node.shape as ConcavePolygonShape3D
		if node.owner != track or not shape or not shape.is_built_in(): continue
		if not shape.resource_path.is_empty() and not shape.resource_path.begins_with(track.scene_file_path+"::"): continue
		if not groups.has(shape): groups[shape] = []
		groups[shape].append(node)
	for shape: ConcavePolygonShape3D in groups.keys():
		if shape.get_faces().size() < MIN_VERTICES: groups.erase(shape)
	return groups


static func folder_for(track: TrackLayout) -> String:
	return track.scene_file_path.get_basename()+"_collision"


static func prepare(track: TrackLayout) -> TrackEdit.Change:
	if TrackCatalog.id_for(track.scene_file_path).is_empty():
		return TrackEdit.fail("Save the course under res://courses/ first.")
	var groups := candidates(track)
	var change := TrackEdit.Change.new("Optimize scene collision")
	if groups.is_empty(): return change
	var folder := folder_for(track)
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err != OK: return TrackEdit.fail("Cannot create %s (%s)." % [folder,error_string(err)])
	var written: Array[String] = []
	for original: ConcavePolygonShape3D in groups:
		var nodes: Array = groups[original]
		var first := nodes[0] as CollisionShape3D
		var stem := folder.path_join(str(first.get_parent().name).validate_filename())
		var index := 1
		var path := stem+".res"
		while FileAccess.file_exists(path) or ResourceLoader.has_cached(path):
			index += 1
			path = "%s_%d.res" % [stem,index]
		# Never change the original object's path. Undo must restore the inline shape.
		var copy := original.duplicate() as ConcavePolygonShape3D
		err = ResourceSaver.save(copy,path)
		written.append(path)
		var saved := ResourceLoader.load(path,"Shape3D") as ConcavePolygonShape3D if err == OK else null
		if saved == null or saved.get_faces() != original.get_faces() or saved.backface_collision != original.backface_collision:
			for file in written:
				if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
			return TrackEdit.fail("Could not save and verify %s. Scene unchanged." % path)
		for node in nodes: change.set_value(node,"shape",saved)
	return change
