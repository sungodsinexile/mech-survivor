@tool
extends RefCounted
## Drives the Track Lab dock inside the real editor. Runs only for a disposable copy named
## courses/_editor_probe_*.tscn, opened with the --track-editor-probe user argument. See
## docs/TRACK_DESIGNER.md for the command.

var failed := 0


func check(name: String, ok: bool, detail := "") -> void:
	if not ok: failed += 1
	print(("PASS " if ok else "FAIL ") + name + ("  " + detail if detail != "" else ""))


func run(plugin: EditorPlugin, root: TrackLayout) -> void:
	var dock = plugin.dock
	var tree := plugin.get_tree()
	plugin._show_dock()
	check("toolbar button opens the dock", plugin.toolbar_button.pressed.is_connected(plugin._show_dock) and dock.track == root)
	var history := plugin.get_undo_redo().get_history_undo_redo(plugin.get_undo_redo().get_object_history_id(root))

	# An old V1 course: tools explain themselves, upgrading is undoable.
	var points := TrackEdit.points_of(root)
	var before := root.geometry.fingerprint
	dock.add_piece(0)
	check("old tracks ask to be upgraded first", dock.notice.visible and root.geometry.fingerprint == before)
	var old_height := points[8].position.y
	points[8].position.y = 105.0
	root.refresh()
	var steep: Array = root.geometry.warnings.filter(func(w: String) -> bool: return w.begins_with("Steep "))
	await dock.show_nodes(root.geometry.diagnostic_nodes.get(steep[0], []))
	await tree.process_frame
	check("a warning selects the points it is about", EditorInterface.get_selection().get_selected_nodes().size() == 2 and dock.selected_points.size() == 2)
	check("warnings use point numbers", dock._plain(steep[0], root.geometry).contains("point ") and not dock._plain(steep[0], root.geometry).contains("Road0"), dock._plain(steep[0], root.geometry))
	points[8].position.y = old_height
	root.refresh()
	dock.upgrade_track()
	check("upgrade to V2", root.geometry_version == 2 and root.geometry.errors.is_empty())
	history.undo()
	check("upgrade undo", root.geometry_version == 1)
	history.redo()
	root.refresh()

	# Selected point fields, including several at once.
	before = root.geometry.fingerprint
	dock.pick(points[1])
	dock.pick(points[2], true)
	await tree.process_frame
	check("dock follows the selection", Array(dock.selected_points) == [points[1], points[2]])
	dock._set_property(dock.selected_points, "road_width", 52.0, "Change road width")
	check("one edit changes every selected point", points[1].road_width == 52.0 and points[2].road_width == 52.0)
	history.undo()
	root.refresh()
	check("width undo", root.geometry.fingerprint == before)

	# Exact arc with a radius.
	dock.pick(points[1])
	await tree.process_frame
	dock.commit(TrackEdit.set_arc(root, points[1], 140.0, 60.0, false))
	check("exact arc radius", absf(TrackEdit.arc_radius(points[1], points[2]) - 140.0) < 0.1)
	history.undo()
	root.refresh()
	check("arc undo", root.geometry.fingerprint == before)

	# Dragging on the map.
	dock._on_map_point_moved(points[3], points[3].position, points[3].position + Vector3(10, 0, 0))
	var moved := root.geometry.fingerprint
	history.undo()
	root.refresh()
	check("map drag and undo", moved != before and root.geometry.fingerprint == before)

	# Adding, splitting and deleting.
	var count := root.geometry.blockers.size()
	dock.commit(TrackEdit.place_item(root, TrackEdit.Item.SLALOM, 700.0, 5.0, 4.0))
	check("place a slalom", root.geometry.blockers.size() == count + 3 and root.geometry.errors.is_empty(), str(root.geometry.errors))
	history.undo()
	root.refresh()
	check("place undo", root.geometry.blockers.size() == count)
	history.redo()
	root.refresh()
	check("place redo", root.geometry.blockers.size() == count + 3)
	history.undo()
	root.refresh()
	dock.pick(points[4])
	dock.pick(points[6], true)
	await tree.process_frame
	dock.delete_selected()
	check("delete two points", TrackEdit.points_of(root).size() == points.size() - 2)
	history.undo()
	root.refresh()
	check("delete undo restores order", TrackEdit.points_of(root) == points and root.geometry.fingerprint == before)

	# Circuit to A to B, extend, and back to a circuit.
	dock.commit(TrackEdit.set_type(root, TrackEdit.TrackType.A_TO_B))
	await tree.process_frame
	check("switch to A to B", root.geometry.finish_s > 0.0 and root.geometry.solo_errors.is_empty() and dock._open_road_tools.visible, str(root.geometry.solo_errors))
	EditorInterface.get_selection().clear()
	await tree.process_frame
	var length := root.geometry.length
	for piece in 3: dock.add_piece(piece)
	await tree.process_frame
	check("pieces extend from the newest point", root.geometry.length > length + 300.0 and Array(dock.selected_points) == [TrackEdit.points_of(root)[-1]])
	for i in 4: history.undo()
	root.refresh()
	check("undo back to the original circuit", root.geometry.fingerprint == before and root.closed_circuit)

	# Saving keeps only the source.
	dock.commit(TrackEdit.place_item(root, TrackEdit.Item.CYLINDER, 700.0, 5.0, 4.0))
	var error := EditorInterface.save_scene()
	var contents := FileAccess.get_file_as_string(root.scene_file_path)
	check("save excludes the preview", error == OK and not contents.contains("_GeneratedPreview") and contents.contains("Cylinder"))

	# Creating: refuses bad names, never overwrites, copies the open track.
	dock.new_name.text = "autocross_lab"
	dock.create_track()
	check("existing tracks are never overwritten", dock.notice.text.contains("already exists"), dock.notice.text)
	dock.new_name.text = "bad?name"
	dock.create_track()
	check("bad names are explained", dock.notice.text.contains("name"))
	var copy := "res://courses/_editor_probe_folder/copy.tscn"
	dock.new_name.text = "_editor_probe_folder/copy"
	dock.new_type.select(dock.COPY_OPEN_TRACK)
	dock.create_track()
	var copied := (ResourceLoader.load(copy, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate() as TrackLayout
	var copied_geometry := TrackGeometry.new()
	copied_geometry.compile(copied)
	check("copy keeps the road under a new name", copied_geometry.fingerprint == TrackCatalog.compile(TrackCatalog.id_for(root.scene_file_path)).fingerprint and copied.display_name == "Copy", copied.display_name)
	copied.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy.get_base_dir()))
	print("=== TRACK EDITOR DONE: %d failures ===" % failed)
	tree.quit(failed)
